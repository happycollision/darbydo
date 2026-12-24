# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy>=1.26", "pillow>=10"]
# ///
"""Convert image-model "pixel art" sheets into true 1:1 pixel-art spritesheets.

Usage (from the repository root):
    uv run tools/art/build.py            # build every entry in art/manifest.json
    uv run tools/art/build.py darby      # build only the named entries

Pipeline per manifest entry:
 1. Split the raw sheet into blocks (row bands x column runs of opaque pixels).
 2. Estimate one art-pixel pitch for the whole sheet (or use "scale").
 3. For every block, place grid lines on the strongest colour edges with a
    dynamic program that keeps line spacing near the pitch. Image-model art
    has no perfectly regular grid, so this follows the local drift while
    keeping one pitch for the whole sheet.
 4. Build ONE palette (maxColors, k-means in Lab) for the whole sheet, then
    give every grid cell the palette colour that wins a centre-weighted vote
    of its source pixels. Alpha is the vote between opaque/transparent.
 5. Clean up: remove isolated specks, fill pinholes, fix lone off-colour pixels.
 6. Group blocks into frames, align each frame in its cell, write the sheet,
    art/out/metrics.json and a 6x review preview.

Manifest keys: name, src, out, kind ("row" + frames | "grid" + cols, rows |
"single"), cell [w, h], align ("bottom" | "center"), airborne [indices],
anchor ("bbox" | "head" | "feet" | "color" + anchorColor "#rrggbb"),
maxColors, scale (force pitch in source px), targetHeight (report only),
sharedGrid (one grid for all frames so redrawn copies line up exactly),
unifyBelow N (copy frame 0 over differences smaller than N px, for redrawn
copies), anchorFill (paint the anchor-colour rectangle flat), touchups (hand pixel
fixes: [{"frames": [i..], "rect": [x, y, w, h], "color": "#rrggbb"}] in cell
coordinates; re-check them whenever the source or scale changes; a
{"at": [x, y], "grid": [...], "colors": {...}} form draws small pixel grids;
{"rect": [...], "replace": {"#a": "#b"}} swaps colours inside a rectangle),
pinColors [hex] (palette entries k-means may not merge away), recolor
[{from, to, region: "all" | "connected", near}] (see recolor()),
upscale [w, h] + opaque (integer nearest upscale to an exact size, RGB out),
rowFrames [n per row] (grid rows with different pose counts), take [indices]
(keep these source poses, reading order), paletteFrom "name" + extraColors N
(reuse a built sheet's palette and recolor rules; only N new colours allowed;
foldToBase [hex] names extras that are body colours, folded onto the base).
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
MANIFEST = ROOT / "art" / "manifest.json"
METRICS = ROOT / "art" / "out" / "metrics.json"
PREVIEW_DIR = ROOT / ".amp" / "in" / "orb-backup" / "preview"


# cell vote: Gaussian centre weighting, variance in cell-size units
VOTE_SPREAD = 0.08


class BuildError(Exception):
    pass


# ---------------------------------------------------------------- colour


def srgb_to_lab(rgb: np.ndarray) -> np.ndarray:
    c = rgb.astype(np.float64) / 255.0
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
    xyz = c @ m.T / np.array([0.95047, 1.0, 1.08883])
    f = np.where(xyz > 216 / 24389, np.cbrt(xyz), (24389 / 27 * xyz + 16) / 116)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


def hex_rgb(h: str) -> tuple[int, int, int]:
    h = h.lstrip("#")
    return tuple(int(h[i : i + 2], 16) for i in (0, 2, 4))


def nearest_index(palette: np.ndarray, hexcol: str) -> int:
    return int(np.argmin(((srgb_to_lab(palette) - srgb_to_lab(np.array(hex_rgb(hexcol)))) ** 2).sum(-1)))


def kmeans(x: np.ndarray, k: int, weights: np.ndarray | None = None, seeds: int = 8, iters: int = 60) -> np.ndarray:
    """Weighted k-means++ (several restarts, best inertia). Returns centres."""
    w = np.ones(len(x)) if weights is None else weights
    best, best_c = None, None
    for seed in range(seeds):
        rng = np.random.default_rng(seed)
        c = [x[rng.choice(len(x), p=w / w.sum())]]
        for _ in range(1, k):
            d = np.min(((x[:, None] - np.array(c)[None]) ** 2).sum(-1), 1) * w
            if d.sum() == 0:
                break
            c.append(x[rng.choice(len(x), p=d / d.sum())])
        c = np.array(c)
        for _ in range(iters):
            lab = np.argmin(((x[:, None] - c[None]) ** 2).sum(-1), 1)
            new = np.array([np.average(x[lab == j], axis=0, weights=w[lab == j]) if (lab == j).any() else c[j]
                            for j in range(len(c))])
            if np.allclose(new, c):
                break
            c = new
        inertia = (np.min(((x[:, None] - c[None]) ** 2).sum(-1), 1) * w).sum()
        if best is None or inertia < best:
            best, best_c = inertia, c
    return best_c


# ---------------------------------------------------------------- geometry


def runs_of(mask: np.ndarray) -> list[tuple[int, int]]:
    """Inclusive (start, end) runs of True values."""
    out, s = [], None
    for i, v in enumerate(mask):
        if v and s is None:
            s = i
        elif not v and s is not None:
            out.append((s, i - 1))
            s = None
    if s is not None:
        out.append((s, len(mask) - 1))
    return out


def grid_lines(profile: np.ndarray, pitch: float, lam: float = 4.0) -> list[int]:
    """Choose cut positions on a 1-D edge profile (index i = boundary before pixel i).

    Maximises sum(edge strength at cuts - mean strength)
              - lam * scale * ((spacing - pitch) / pitch)^2
    with spacing restricted to [0.7, 1.3] * pitch. Subtracting the mean makes a
    cut in a flat area cost something, so the DP does not drift towards
    smaller spacings just to collect more weak edges; this is what lets
    refine_pitch() find a stable fixed point.
    """
    n = len(profile) - 1
    smin, smax = max(2, int(np.floor(pitch * 0.7))), int(np.ceil(pitch * 1.3))
    pos = profile[profile > 0]
    scale = np.percentile(pos, 90) if len(pos) else 1.0
    profile = profile - profile.mean()
    pen = {s: lam * scale * ((s - pitch) / pitch) ** 2 for s in range(smin, smax + 1)}
    best = np.full(n + 1, -np.inf)
    prev = np.full(n + 1, -1)
    best[: min(smax, n + 1)] = profile[: min(smax, n + 1)]
    for i in range(1, n + 1):
        for s in range(smin, smax + 1):
            j = i - s
            if j < 0:
                break
            v = best[j] + profile[i] - pen[s]
            if v > best[i]:
                best[i], prev[i] = v, j
    end = int(np.argmax(best[max(0, n - smax + 1):])) + max(0, n - smax + 1)
    lines = [end]
    while prev[lines[-1]] >= 0:
        lines.append(int(prev[lines[-1]]))
    return lines[::-1]


def edge_profiles(px: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """px: premultiplied RGBA float block. Returns x and y cut-strength profiles."""
    dx = np.abs(np.diff(px, axis=1)).sum(-1)  # (h, w-1): boundary before column i+1
    dy = np.abs(np.diff(px, axis=0)).sum(-1)
    # keep only local maxima so a blurred edge votes for one position
    def peaks(d):
        m = np.zeros_like(d)
        c = d[:, 1:-1]
        m[:, 1:-1] = c * ((c >= d[:, :-2]) & (c > d[:, 2:]))
        return m
    px_prof = np.concatenate([[0], peaks(dx).sum(0), [0]])
    py_prof = np.concatenate([[0], peaks(dy.T).sum(0), [0]])
    return px_prof, py_prof


def estimate_pitch(rgba: np.ndarray) -> float:
    """Rough pitch from the spacings between consecutive strong edges.

    A 3x3 median filter first removes the image model's fine noise. The
    spacing histogram is then scored against cos(2*pi*s/p): a true pitch p
    is supported at p, 2p, 3p... and NOT at p/2, 3p/2..., which rejects the
    sub-harmonics that a plain histogram mode picks on noisy sheets.
    """
    med = Image.fromarray(rgba, "RGBA").filter(ImageFilter.MedianFilter(3))
    px = np.asarray(med).astype(np.float64)
    px[..., :3] *= px[..., 3:4] / 255.0
    M = 128
    hist = np.zeros(M)
    for arr in (px, px.transpose(1, 0, 2)):
        d = np.abs(np.diff(arr, axis=1)).sum(-1)
        c = d[:, 1:-1]
        thr = np.percentile(c[c > 0], 90) if (c > 0).any() else 1
        pk = (c >= d[:, :-2]) & (c > d[:, 2:]) & (c > thr * 0.8)
        for row in pk:
            xs = np.flatnonzero(row)
            if len(xs) > 1:
                sp = np.diff(xs)
                hist += np.bincount(sp[sp < M], minlength=M)[:M]
    hist[:3] = 0  # blur ringing
    s = np.arange(M)
    ps = np.arange(3.0, 32.0, 0.1)
    score = [(hist * np.cos(2 * np.pi * s / p)).sum() for p in ps]
    return float(ps[int(np.argmax(score))])


def refine_pitch(profiles: list[np.ndarray], start: float) -> float:
    """Fixed point of pitch -> mean spacing chosen by grid_lines(pitch).

    The edge-spacing histogram gives a rough start; the DP then pulls the
    pitch towards the spacing the edges actually support.
    """
    # long profiles dominate; sample the longest ones to bound runtime
    profiles = sorted(profiles, key=len, reverse=True)[:24]
    p = start
    for _ in range(12):
        spans = lines = 0
        for prof in profiles:
            l = grid_lines(prof, p)
            spans += l[-1] - l[0]
            lines += len(l) - 1
        new = spans / max(1, lines)
        if abs(new - p) < 0.02:
            p = new
            break
        p = 0.5 * (p + new)
    return float(p)


# ---------------------------------------------------------------- snapping


class Block:
    """One opaque island of the raw sheet (a band row x a column run)."""

    def __init__(self, x0, y0, x1, y1):
        self.x0, self.y0, self.x1, self.y1 = x0, y0, x1, y1  # source, exclusive end
        self.cx: list[int] = []
        self.cy: list[int] = []
        self.native: np.ndarray | None = None  # (h, w) palette index, -1 transparent
        self.pad = 0  # border added around native by close_outline()
        self.grid_origin = (0, 0)  # first line index in a shared grid


def find_blocks(alpha: np.ndarray, kind: str) -> list[list[Block]]:
    """Return bands (list of blocks, left to right) of the raw sheet."""
    solid = alpha >= 128
    h, w = solid.shape
    if kind == "grid":
        bands = runs_of(solid.any(1))
    else:
        bands = [(0, h - 1)]
    out = []
    for (y0, y1) in bands:
        cols = runs_of(solid[y0 : y1 + 1].any(0))
        row = []
        for (x0, x1) in cols:
            ys = np.flatnonzero(solid[y0 : y1 + 1, x0 : x1 + 1].any(1))
            row.append(Block(x0, y0 + ys[0], x1 + 1, y0 + ys[-1] + 1))
        out.append(row)
    return out


def shared_grid(profs: list, pitch: float) -> None:
    """One grid for all blocks: frames that are redrawn copies of the same object
    (door closed/open, robot states) snap to identical pixels where the source
    agrees. Each block's offset to the largest block is found by correlating
    its edge profiles (x prior: centres line up; y prior: same rows)."""
    ref = max(profs, key=lambda p: len(p[3]) * len(p[4]))
    _, RX0, RY0, rpx, rpy = ref
    sm = np.array([1.0, 2.0, 1.0])

    def offset(p: np.ndarray, q: np.ndarray, prior: int, reach: int) -> int:
        a, b = np.convolve(p, sm, "same"), np.convolve(q, sm, "same")
        best, best_d = -1.0, prior
        for d in range(prior - reach, prior + reach + 1):
            # block index i <-> ref index i + d
            lo, hi = max(0, -d), min(len(a), len(b) - d)
            if hi - lo < len(a) // 2:
                continue
            v = float((a[lo:hi] * b[lo + d : hi + d]).sum())
            if v > best:
                best, best_d = v, d
        return best_d

    reach = int(np.ceil(pitch * 2))
    shifts = []
    for b, X0, Y0, prx, pry in profs:
        prior_x = int(round(len(rpx) / 2 - len(prx) / 2))  # centres line up
        dx = offset(prx, rpx, prior_x, reach)  # block index i <-> ref index i + dx
        dy = offset(pry, rpy, Y0 - RY0, reach)
        shifts.append((X0 + 0 - (RX0 + dx), Y0 - (RY0 + dy)))  # absolute block - absolute ref
    # sum all profiles in ref coordinates over the union range
    def union(axis: int):
        lo = min(int((p[1] if axis == 0 else p[2]) - s[axis]) for p, s in zip(profs, shifts))
        hi = max(int((p[1] if axis == 0 else p[2]) - s[axis]) + len(p[3 + axis]) for p, s in zip(profs, shifts))
        acc = np.zeros(hi - lo)
        for p, s in zip(profs, shifts):
            start = int((p[1] if axis == 0 else p[2]) - s[axis]) - lo
            acc[start : start + len(p[3 + axis])] += p[3 + axis]
        return lo, acc
    lox, accx = union(0)
    loy, accy = union(1)
    lx = [lox + i for i in grid_lines(accx, pitch)]
    ly = [loy + i for i in grid_lines(accy, pitch)]
    def clip(lines: list[int], lo: int, hi: int) -> list[int]:
        first = max([i for i, v in enumerate(lines) if v <= lo], default=0)
        last = min([i for i, v in enumerate(lines) if v >= hi], default=len(lines) - 1)
        return lines[first : last + 1]

    for (b, *_), (sx, sy) in zip(profs, shifts):
        b.cx = clip([v + sx for v in lx], b.x0, b.x1)
        b.cy = clip([v + sy for v in ly], b.y0, b.y1)
        # index of the block's first line in the shared grid, so frames can be
        # placed on one common canvas and line up exactly
        b.grid_origin = (lx.index(b.cx[0] - sx), ly.index(b.cy[0] - sy))


def snap_sheet(rgba: np.ndarray, entry: dict) -> tuple[list[list[Block]], np.ndarray, float]:
    alpha = rgba[..., 3]
    pm = rgba.astype(np.float64)
    pm[..., :3] *= pm[..., 3:4] / 255.0
    bands = find_blocks(alpha, entry["kind"])
    if not any(bands):
        raise BuildError("source has no opaque pixels")
    H, W = alpha.shape
    pad = 2
    profs = []
    for band in bands:
        for b in band:
            X0, Y0 = max(0, b.x0 - pad), max(0, b.y0 - pad)
            X1, Y1 = min(W, b.x1 + pad), min(H, b.y1 + pad)
            prx, pry = edge_profiles(pm[Y0:Y1, X0:X1])
            profs.append((b, X0, Y0, prx, pry))
    if entry.get("scale"):
        pitch = float(entry["scale"])
    else:
        pitch = refine_pitch([p for _, _, _, px, py in profs for p in (px, py)], estimate_pitch(rgba))

    if entry.get("sharedGrid"):
        shared_grid(profs, pitch)
    else:
        # grid lines per block (one pitch for the sheet, local phase/drift per block)
        for b, X0, Y0, prx, pry in profs:
            b.cx = [X0 + i for i in grid_lines(prx, pitch)]
            b.cy = [Y0 + i for i in grid_lines(pry, pitch)]

    # sheet-wide palette from per-cell medians
    # Only cells whose centre is (nearly) one flat colour vote for the palette,
    # so blurred in-between colours at edges do not become palette entries.
    samples = []
    for band in bands:
        for b in band:
            for (ya, yb) in zip(b.cy, b.cy[1:]):
                for (xa, xb) in zip(b.cx, b.cx[1:]):
                    my, mx = (yb - ya) // 4, (xb - xa) // 4
                    if min(ya, xa) < 0 or yb > rgba.shape[0] or xb > rgba.shape[1]:
                        continue
                    cell = rgba[ya + my : yb - my, xa + mx : xb - mx].reshape(-1, 4)
                    op = cell[cell[:, 3] >= 128]
                    if len(op) < len(cell) or len(op) == 0:
                        continue
                    if srgb_to_lab(op[:, :3]).std(0).max() < 6:
                        samples.append(np.median(op[:, :3], 0))
    samples = np.array(samples)
    if len(samples) == 0:
        raise BuildError("no flat-colour cells found to build a palette")
    # De-duplicate so the huge number of outline cells does not eat the palette;
    # weight by sqrt(count) so rare accents (eye glint, blush) still get a colour.
    q = (samples // 6).astype(int)
    _, first, counts = np.unique(q, axis=0, return_index=True, return_counts=True)
    uniq = samples[first]
    wts = np.sqrt(counts)
    lab = srgb_to_lab(uniq)
    k = int(entry.get("maxColors", 16))
    slab = srgb_to_lab(samples)

    def make_palette(kk: int) -> np.ndarray:
        centres = kmeans(lab, min(kk, len(uniq)), weights=wts)
        # palette colour = median RGB of the member samples (a real source colour)
        assign = np.argmin(((slab[:, None] - centres[None]) ** 2).sum(-1), 1)
        pal = [np.median(samples[assign == j], 0) for j in range(len(centres)) if (assign == j).any()]
        pal = np.round(np.array(pal)).astype(np.uint8)
        # merge near-identical entries (dE < 10), keeping the more populated one
        while len(pal) > 1:
            pl = srgb_to_lab(pal)
            d = np.sqrt(((pl[:, None] - pl[None]) ** 2).sum(-1)) + np.eye(len(pal)) * 1e9
            i, j = np.unravel_index(np.argmin(d), d.shape)
            if d[i, j] >= 10:
                break
            own = np.argmin(((slab[:, None] - pl[None]) ** 2).sum(-1), 1)
            pal = np.delete(pal, j if (own == i).sum() >= (own == j).sum() else i, 0)
        return pal

    # pinned colours (e.g. a black shirt next to a navy outline) are kept as
    # their own entries even when k-means would merge them with a neighbour
    pins = np.array([hex_rgb(h) for h in entry.get("pinColors", [])], np.uint8).reshape(-1, 3)
    k -= len(pins)
    # merged entries free palette slots; spend them on more clusters
    kk, palette = k, make_palette(k)
    while len(palette) < k and kk < k + 8 and kk < len(uniq):
        kk += k - len(palette)
        cand = make_palette(kk)
        if len(cand) > k:
            break
        palette = cand
    palette = np.concatenate([palette, pins]).astype(np.uint8)
    if entry.get("_baseSourcePalette"):
        # paletteFrom: reuse the base sheet's palette exactly; only colours the
        # base cannot represent (dE > 12, e.g. a weapon) get extraColors new slots
        base = np.array([hex_rgb(h) for h in entry["_baseSourcePalette"]], np.uint8)
        base_lab = srgb_to_lab(base)
        far = np.sqrt(((lab[:, None] - base_lab[None]) ** 2).sum(-1)).min(1) > 12
        extra = np.zeros((0, 3), np.uint8)
        n_extra = int(entry.get("extraColors", 6))
        if far.any() and n_extra:
            c = kmeans(lab[far], min(n_extra, int(far.sum())), weights=wts[far])
            asg = np.argmin(((slab[:, None] - c[None]) ** 2).sum(-1), 1)
            sfar = np.sqrt(((slab[:, None] - base_lab[None]) ** 2).sum(-1)).min(1) > 12
            extra = np.array([np.median(samples[(asg == j) & sfar], 0) for j in range(len(c))
                              if ((asg == j) & sfar).any()]).round().astype(np.uint8).reshape(-1, 3)
        palette = np.concatenate([base, extra]).astype(np.uint8)
        entry["_extraColors"] = ["#%02x%02x%02x" % tuple(v) for v in extra]
    entry["_sourcePalette"] = ["#%02x%02x%02x" % tuple(v) for v in palette]
    pal_lab = srgb_to_lab(palette)

    # vote per cell
    for band in bands:
        for b in band:
            nh, nw = len(b.cy) - 1, len(b.cx) - 1
            nat = np.full((nh, nw), -1, int)
            for j, (ya, yb) in enumerate(zip(b.cy, b.cy[1:])):
                for i, (xa, xb) in enumerate(zip(b.cx, b.cx[1:])):
                    cell = rgba[max(0, ya) : max(0, yb), max(0, xa) : max(0, xb)]
                    ch, cw = cell.shape[:2]
                    if ch == 0 or cw == 0:
                        continue
                    gy = np.exp(-(((np.arange(ch) + 0.5) / ch - 0.5) ** 2) / VOTE_SPREAD)
                    gx = np.exp(-(((np.arange(cw) + 0.5) / cw - 0.5) ** 2) / VOTE_SPREAD)
                    wgt = (gy[:, None] * gx[None]).ravel()
                    c = cell.reshape(-1, 4)
                    op = c[:, 3] >= 128
                    if wgt[op].sum() <= wgt[~op].sum():
                        continue
                    idx = np.argmin(((srgb_to_lab(c[op, :3])[:, None] - pal_lab[None]) ** 2).sum(-1), 1)
                    votes = np.bincount(idx, weights=wgt[op], minlength=len(palette))
                    nat[j, i] = int(np.argmax(votes))
            b.native = cleanup(nat, palette)
    close_outline([b for band in bands for b in band], pal_lab)
    return bands, palette, pitch


def silhouette(nat: np.ndarray) -> np.ndarray:
    op = nat >= 0
    P = np.pad(op, 1)
    return op & ~(P[:-2, 1:-1] & P[2:, 1:-1] & P[1:-1, :-2] & P[1:-1, 2:])


def close_outline(blocks: list[Block], pal_lab: np.ndarray) -> None:
    """If the art is outlined (>= 85% of silhouette pixels dark), give every
    light silhouette pixel an outline pixel on its open sides."""
    dark = pal_lab[:, 0] < 25
    border = np.concatenate([b.native[silhouette(b.native)] for b in blocks])
    if len(border) == 0 or dark[border].mean() < 0.85:
        return
    outline = np.bincount(border[dark[border]]).argmax()
    for b in blocks:
        nat = np.pad(b.native, 1, constant_values=-1)
        light = silhouette(nat) & (nat >= 0) & ~dark[np.maximum(nat, 0)]
        for y, x in zip(*np.nonzero(light)):
            for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                if nat[y + dy, x + dx] < 0:
                    nat[y + dy, x + dx] = outline
        b.native = nat
        b.pad = 1


def cleanup(nat: np.ndarray, palette: np.ndarray) -> np.ndarray:
    nat = nat.copy()
    h, w = nat.shape
    P = np.pad(nat, 1, constant_values=-1)
    for _ in range(2):
        P[1:-1, 1:-1] = nat
        n4 = np.stack([P[:-2, 1:-1], P[2:, 1:-1], P[1:-1, :-2], P[1:-1, 2:]])
        op = nat >= 0
        nop = (n4 >= 0).sum(0)
        # isolated opaque specks
        nat[op & (nop == 0)] = -1
        # single transparent pinholes fully enclosed -> majority neighbour colour
        holes = (~op) & (nop == 4)
        for y, x in zip(*np.nonzero(holes)):
            nat[y, x] = np.bincount(n4[:, y, x]).argmax()
        # opaque pixel hanging on by one diagonal-free edge with a lone colour: drop
        P[1:-1, 1:-1] = nat
        n4 = np.stack([P[:-2, 1:-1], P[2:, 1:-1], P[1:-1, :-2], P[1:-1, 2:]])
        n8 = np.concatenate([n4, np.stack([P[:-2, :-2], P[:-2, 2:], P[2:, :-2], P[2:, 2:]])])
        op = nat >= 0
        nop8 = (n8 >= 0).sum(0)
        nat[op & (nop8 <= 1)] = -1
    # lone off-colour pixels: colour shared with no 8-neighbour while 3+ 4-neighbours agree on a
    # SIMILAR colour (a blur remnant). Strong contrasts (eye glints) are kept.
    lab = srgb_to_lab(palette)
    P[1:-1, 1:-1] = nat
    n4 = np.stack([P[:-2, 1:-1], P[2:, 1:-1], P[1:-1, :-2], P[1:-1, 2:]])
    n8 = np.concatenate([n4, np.stack([P[:-2, :-2], P[:-2, 2:], P[2:, :-2], P[2:, 2:]])])
    out = nat.copy()
    for y, x in zip(*np.nonzero(nat >= 0)):
        v = nat[y, x]
        if (n8[:, y, x] == v).any():
            continue
        nb = n4[:, y, x]
        vals, cnt = np.unique(nb, return_counts=True)
        m = vals[cnt.argmax()]
        if cnt.max() >= 3 and m >= 0 and np.linalg.norm(lab[v] - lab[m]) < 25:
            out[y, x] = m
    return out


# ---------------------------------------------------------------- frames


def compose(blocks: list[Block], pitch: float, shared: bool = False) -> np.ndarray:
    """Place several snapped blocks of one frame together (native pixels).

    With a shared grid the blocks are placed by grid index on a common canvas
    and NOT trimmed; build() trims all frames by their union box instead.
    """
    ox = min(b.cx[0] for b in blocks)
    oy = min(b.cy[0] for b in blocks)
    place = []
    for b in blocks:
        if shared:
            # close_outline() may have padded the native image by 1 on each side
            px, py = b.grid_origin[0] - b.pad + 1, b.grid_origin[1] - b.pad + 1
        else:
            px, py = int(round((b.cx[0] - ox) / pitch)), int(round((b.cy[0] - oy) / pitch))
        place.append((px, py, b.native))
    w = max(px + n.shape[1] for px, py, n in place)
    h = max(py + n.shape[0] for px, py, n in place)
    out = np.full((h, w), -1, int)
    for px, py, n in place:
        region = out[py : py + n.shape[0], px : px + n.shape[1]]
        region[n >= 0] = n[n >= 0]
    return out if shared else trim(out)


def trim(nat: np.ndarray) -> np.ndarray:
    ys, xs = np.nonzero(nat >= 0)
    if len(ys) == 0:
        raise BuildError("frame became empty after snapping")
    return nat[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]


def trim_union(frames: list[np.ndarray]) -> list[np.ndarray]:
    """Crop same-canvas frames by the union of their opaque boxes (keeps them aligned)."""
    h = max(f.shape[0] for f in frames)
    w = max(f.shape[1] for f in frames)
    padded = []
    for f in frames:
        g = np.full((h, w), -1, int)
        g[: f.shape[0], : f.shape[1]] = f
        padded.append(g)
    any_op = np.any([g >= 0 for g in padded], axis=0)
    ys, xs = np.nonzero(any_op)
    return [g[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1] for g in padded]


def group_row(band: list[Block], frames: int, pitch: float, label: str, shared: bool = False) -> list[np.ndarray]:
    if frames == 1:
        return [compose(band, pitch, shared)]
    if len(band) < frames:
        runs = ", ".join(f"x{b.x0}-{b.x1 - 1} (w{b.x1 - b.x0})" for b in band)
        raise BuildError(
            f"{label}: need {frames} frames but found only {len(band)} column runs "
            f"separated by empty columns: {runs}"
        )
    gaps = [(band[i + 1].x0 - band[i].x1, i) for i in range(len(band) - 1)]
    cut_after = sorted(i for _, i in sorted(gaps, reverse=True)[: frames - 1])
    groups, start = [], 0
    for i in cut_after:
        groups.append(band[start : i + 1])
        start = i + 1
    groups.append(band[start:])
    return [compose(g, pitch, shared) for g in groups]


def feet_centroid_x(nat: np.ndarray) -> float:
    """Centroid x of the opaque pixels in the bottom 35% (stance), ignores reaching arms."""
    h = nat.shape[0]
    ys, xs = np.nonzero(nat[h - max(1, int(round(h * 0.35))) :] >= 0)
    return xs.mean() + 0.5


def head_centroid_x(nat: np.ndarray, band: int) -> float:
    """Centroid x of the head. The frame is opened with a square about 0.4 of
    `band` wide so thin limbs (raised fists, an arm stretched forward) drop
    out; then the largest blob in the `band` rows below the top of what is
    left. `band` is
    the same for every frame of a sheet, so a short (sitting) frame is
    measured over the same body part as a standing one."""
    full = nat >= 0
    k = max(3, int(round(band * 0.4)) | 1)
    h, w = full.shape
    p = k // 2
    # opening = erosion then dilation with a k x k square
    P = np.pad(full, p, constant_values=False)
    ero = np.ones_like(full)
    for dy in range(k):
        for dx in range(k):
            ero &= P[dy : dy + h, dx : dx + w]
    P = np.pad(ero, p, constant_values=False)
    opened = np.zeros_like(full)
    for dy in range(k):
        for dx in range(k):
            opened |= P[dy : dy + h, dx : dx + w]
    opened &= full
    rows = np.flatnonzero(opened.any(1))
    if len(rows) == 0:
        ys, xs = np.nonzero(full[: max(1, band)])
        return xs.mean() + 0.5
    # the band starts at the top of the head, not at a fist raised above it
    region = np.zeros_like(opened)
    region[rows[0] : rows[0] + band] = opened[rows[0] : rows[0] + band]
    comps = components(region)
    ys, xs = zip(*max(comps, key=len))
    return float(np.mean(xs)) + 0.5


def components(mask: np.ndarray) -> list[list[tuple[int, int]]]:
    """8-connected True regions as lists of (y, x)."""
    seen = np.zeros_like(mask)
    h, w = mask.shape
    out = []
    for sy, sx in zip(*np.nonzero(mask)):
        if seen[sy, sx]:
            continue
        stack, pts = [(sy, sx)], []
        seen[sy, sx] = True
        while stack:
            y, x = stack.pop()
            pts.append((y, x))
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    ny, nx = y + dy, x + dx
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        stack.append((ny, nx))
        out.append(pts)
    return out


def recolor(frames: list[np.ndarray], palette: np.ndarray, rules: list[dict]) -> tuple[np.ndarray, list[str]]:
    """Replace palette colours after snapping, optionally only in one region.

    Rule keys:
      from   source colours (hex); each picks its nearest palette entry
      to     target colours (hex), lightest first. The source entries are
             sorted by lightness and mapped in order; with more sources than
             targets, targets are interpolated in Lab so no source tone is
             left over.
      region "all" (default), or "connected": per frame, the largest
             8-connected blob of `from` colours plus every other blob of
             them within `near` px (default 2) of it, chained. Hair broken up
             by strand lines stays one region; a separate same-coloured
             shape (a shirt emblem, a sparkle) is left alone.
    New colours are appended to the palette. Edits frames in place."""
    notes = []
    for rule in rules:
        src = sorted({nearest_index(palette, h) for h in rule["from"]}, key=lambda i: -srgb_to_lab(palette[i])[0])
        to_lab = srgb_to_lab(np.array([hex_rgb(h) for h in rule["to"]]))
        n = len(src)
        if n <= len(to_lab):
            tgt_lab = to_lab[:n]
        else:  # interpolate along the target ramp
            t = np.linspace(0, len(to_lab) - 1, n)
            lo = np.floor(t).astype(int)
            hi = np.minimum(lo + 1, len(to_lab) - 1)
            tgt_lab = to_lab[lo] + (to_lab[hi] - to_lab[lo]) * (t - lo)[:, None]
        tgt = np.array([lab_to_srgb(v) for v in tgt_lab], np.uint8)
        base = len(palette)
        palette = np.concatenate([palette, tgt])
        lut = {s_: base + j for j, s_ in enumerate(src)}
        region = rule.get("region", "all")
        near = int(rule.get("near", 2))
        changed = 0
        for f in frames:
            m = np.isin(f, src)
            if region == "connected":
                comps = sorted(components(m), key=len, reverse=True)
                keep = np.zeros_like(m)
                if comps:
                    for y, x in comps[0]:
                        keep[y, x] = True
                    rest = comps[1:]
                    grew = True
                    while grew and rest:
                        grew = False
                        P = np.pad(keep, near)
                        zone = np.zeros_like(keep)
                        for dy in range(2 * near + 1):
                            for dx in range(2 * near + 1):
                                zone |= P[dy : dy + keep.shape[0], dx : dx + keep.shape[1]]
                        for c in list(rest):
                            if any(zone[y, x] for y, x in c):
                                for y, x in c:
                                    keep[y, x] = True
                                rest.remove(c)
                                grew = True
                m &= keep
            elif region != "all":
                raise BuildError(f"unknown recolor region {region!r}")
            for s_, d in lut.items():
                sel = m & (f == s_)
                changed += int(sel.sum())
                f[sel] = d
        pairs = ", ".join("#%02x%02x%02x->#%02x%02x%02x" % (*palette[s_], *palette[d]) for s_, d in lut.items())
        notes.append(f"recolor ({region}): {pairs}; {changed} px")
    return palette, notes


def lab_to_srgb(lab: np.ndarray) -> tuple[int, int, int]:
    L, a, b = lab
    fy = (L + 16) / 116
    fx, fz = fy + a / 500, fy - b / 200
    d = 6 / 29
    xyz = np.array([f ** 3 if f > d else 3 * d * d * (f - 4 / 29) for f in (fx, fy, fz)]) * np.array([0.95047, 1.0, 1.08883])
    m = np.array([[3.2406, -1.5372, -0.4986], [-0.9689, 1.8758, 0.0415], [0.0557, -0.2040, 1.0570]])
    c = m @ xyz
    c = np.where(c <= 0.0031308, 12.92 * c, 1.055 * np.clip(c, 0, None) ** (1 / 2.4) - 0.055)
    return tuple(int(v) for v in np.clip(np.round(c * 255), 0, 255))


def largest_region(mask: np.ndarray) -> tuple[int, int, int, int] | None:
    """Bounding box (x, y, w, h) of the largest 4-connected True region."""
    seen = np.zeros_like(mask)
    best, best_box = 0, None
    h, w = mask.shape
    for sy, sx in zip(*np.nonzero(mask)):
        if seen[sy, sx]:
            continue
        stack, pts = [(sy, sx)], []
        seen[sy, sx] = True
        while stack:
            y, x = stack.pop()
            pts.append((y, x))
            for ny, nx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
                if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    stack.append((ny, nx))
        if len(pts) > best:
            ys, xs = zip(*pts)
            best, best_box = len(pts), (min(xs), min(ys), max(xs) - min(xs) + 1, max(ys) - min(ys) + 1)
    return best_box


def layout(frames: list[np.ndarray], entry: dict, label: str, palette: np.ndarray) -> tuple[list, list]:
    """Offsets (x, y) of each trimmed frame inside its cell, plus per-frame extras."""
    cw, ch = entry["cell"]
    for i, f in enumerate(frames):
        if f.shape[1] > cw or f.shape[0] > ch:
            raise BuildError(
                f"{label}: frame {i} is {f.shape[1]}x{f.shape[0]} native pixels, "
                f"does not fit cell {cw}x{ch}"
            )
    anchor = entry.get("anchor", "bbox")
    extras: list[dict] = [{} for _ in frames]

    if anchor == "color":
        # Align every frame on the largest region of one colour (e.g. a robot's screen),
        # in both axes, so parts that change between frames do not make the body jitter.
        target = np.array(hex_rgb(entry["anchorColor"]))
        idx = int(np.argmin(((srgb_to_lab(palette) - srgb_to_lab(target)) ** 2).sum(-1)))
        boxes = []
        for i, f in enumerate(frames):
            box = largest_region(f == idx)
            if box is None:
                raise BuildError(f"{label}: frame {i} has no pixels of anchorColor {entry['anchorColor']}")
            boxes.append(box)
        # anchor centre doubled to stay integer: 2*x + w
        cxs = [2 * bx + bw for bx, by, bw, bh in boxes]
        cys = [2 * by + bh for bx, by, bw, bh in boxes]
        # place the anchor centre at the same (doubled) cell position everywhere
        left = max((c - 0) for c in cxs)
        right = max(2 * f.shape[1] - c for f, c in zip(frames, cxs))
        top = max(cys)
        bottom = max(2 * f.shape[0] - c for f, c in zip(frames, cys))
        if (left + right) > 2 * cw or (top + bottom) > 2 * ch:
            raise BuildError(
                f"{label}: aligned on anchorColor the frames need "
                f"{(left + right + 1) // 2}x{(top + bottom + 1) // 2} px, cell is {cw}x{ch}"
            )
        ax = left + ((2 * cw - left - right) // 2) // 2 * 2  # keep parity so offsets are integers
        ay = top + ((2 * ch - top - bottom) // 2) // 2 * 2
        out = []
        for i, (f, cx, cy, box) in enumerate(zip(frames, cxs, cys, boxes)):
            x, y = int((ax - cx) // 2), int((ay - cy) // 2)
            out.append((x, y))
            extras[i]["anchorRect"] = {"x": int(x + box[0]), "y": int(y + box[1]), "w": int(box[2]), "h": int(box[3])}
        return out, extras

    align = entry.get("align", "bottom")
    airborne = set(entry.get("airborne", []))
    ys = []
    for i, f in enumerate(frames):
        ys.append((ch - f.shape[0]) // 2 if align == "center" else ch - f.shape[0])
    if align == "bottom" and airborne:
        grounded = [ys[i] for i in range(len(frames)) if i not in airborne]
        if grounded:
            top = int(np.median(grounded))
            for i in airborne:
                if i < len(frames):
                    ys[i] = min(max(0, top), ch - frames[i].shape[0])
    grounded_h = [f.shape[0] for i, f in enumerate(frames) if i not in airborne] or [f.shape[0] for f in frames]
    band = int(round(np.median(grounded_h) * 0.45))
    out = []
    for i, f in enumerate(frames):
        if anchor == "head":
            x = int(round(cw / 2 - head_centroid_x(f, band)))
        elif anchor == "feet":
            x = int(round(cw / 2 - feet_centroid_x(f)))
        else:
            x = (cw - f.shape[1]) // 2
        x = min(max(0, x), cw - f.shape[1])
        out.append((x, ys[i]))
    return out, extras


# ---------------------------------------------------------------- output


def to_rgba(nat: np.ndarray, palette: np.ndarray) -> np.ndarray:
    out = np.zeros(nat.shape + (4,), np.uint8)
    op = nat >= 0
    out[op, :3] = palette[nat[op]]
    out[op, 3] = 255
    return out


def write_preview(img: Image.Image, path: Path, cell: tuple[int, int] | None, s: int = 6) -> None:
    w, h = img.size
    bg = Image.new("RGBA", (w * s, h * s))
    d = ImageDraw.Draw(bg)
    t = 4 * s // 2  # checker square = 2 art pixels... in preview pixels
    for yy in range(0, h * s, t):
        for xx in range(0, w * s, t):
            c = (200, 200, 210, 255) if (xx // t + yy // t) % 2 else (150, 150, 165, 255)
            d.rectangle([xx, yy, xx + t - 1, yy + t - 1], fill=c)
    bg.alpha_composite(img.resize((w * s, h * s), Image.NEAREST))
    if cell:
        d = ImageDraw.Draw(bg)
        for x in range(0, w + 1, cell[0]):
            d.line([(x * s, 0), (x * s, h * s)], fill=(255, 0, 140, 255))
        for y in range(0, h + 1, cell[1]):
            d.line([(0, y * s), (w * s, y * s)], fill=(255, 0, 140, 255))
    path.parent.mkdir(parents=True, exist_ok=True)
    bg.convert("RGB").save(path)


def build(entry: dict) -> dict:
    name = entry["name"]
    src = Image.open(ROOT / entry["src"]).convert("RGBA")
    rgba = np.asarray(src)
    bands, palette, pitch = snap_sheet(rgba, entry)
    # soft-alpha dust can form tiny islands that snap to nothing; drop them
    bands = [[b for b in band if (b.native >= 0).any()] for band in bands]
    bands = [band for band in bands if band]
    kind = entry["kind"]
    shared = bool(entry.get("sharedGrid"))
    if kind == "row":
        frames = group_row([b for band in bands for b in band], int(entry["frames"]), pitch, name, shared)
    elif kind == "grid":
        rows = int(entry["rows"])
        row_frames = entry.get("rowFrames") or [int(entry["cols"])] * rows
        if len(bands) < rows:
            raise BuildError(
                f"{name}: need {rows} rows but found {len(bands)} row runs: "
                + ", ".join(f"y{b[0].y0}-{max(x.y1 for x in b) - 1}" for b in bands)
            )
        if len(bands) > rows:  # merge bands across the smallest gaps
            while len(bands) > rows:
                gaps = [(min(x.y0 for x in bands[i + 1]) - max(x.y1 for x in bands[i]), i) for i in range(len(bands) - 1)]
                _, i = min(gaps)
                merged = sorted(bands[i] + bands[i + 1], key=lambda b: b.x0)
                bands[i : i + 2] = [merged]
        frames = []
        for r, band in enumerate(bands):
            frames += group_row(sorted(band, key=lambda b: b.x0), int(row_frames[r]), pitch, f"{name} row {r}", shared)
    elif kind == "single":
        frames = [compose([b for band in bands for b in band], pitch, shared)]
    else:
        raise BuildError(f"{name}: unknown kind {kind!r}")

    if "take" in entry:
        # keep only these source poses (reading order), in this order
        bad = [i for i in entry["take"] if not 0 <= i < len(frames)]
        if bad:
            raise BuildError(f"{name}: take indices {bad} out of range, source has {len(frames)} poses")
        frames = [frames[i] for i in entry["take"]]

    if shared:
        frames = trim_union(frames)

    palette, recolor_notes = recolor(frames, palette, entry.get("recolor", []))

    if entry.get("_basePalette"):
        # paletteFrom: every colour must be one of the base sheet's final colours
        # or a weapon extra; anything else folds onto the nearest base colour
        # extras that are really body colours fold too: anything within dE 8 of a
        # base colour, and anything listed in foldToBase (matched within dE 10)
        base_lab = srgb_to_lab(np.array([hex_rgb(h) for h in entry["_basePalette"]]))
        fold_lab = [srgb_to_lab(np.array(hex_rgb(h))) for h in entry.get("foldToBase", [])]
        weapon = []
        for h in entry.get("_extraColors", []):
            v = srgb_to_lab(np.array(hex_rgb(h)))
            if np.sqrt(((base_lab - v) ** 2).sum(-1)).min() < 8:
                continue
            if any(np.sqrt(((f - v) ** 2).sum()) < 10 for f in fold_lab):
                continue
            weapon.append(h)
        entry["_extraColors"] = weapon
        allowed_hex = entry["_basePalette"] + weapon
        allowed = [i for i in range(len(palette)) if "#%02x%02x%02x" % tuple(palette[i]) in allowed_hex]
        base_only = [i for i in allowed if "#%02x%02x%02x" % tuple(palette[i]) in entry["_basePalette"]]
        extra_idx = [i for i in allowed if i not in base_only]
        base_only_lab = srgb_to_lab(palette[base_only])
        for f in frames:
            for v in np.unique(f[f >= 0]):
                if v not in allowed:
                    d = ((base_only_lab - srgb_to_lab(palette[v])) ** 2).sum(-1)
                    f[f == v] = base_only[int(np.argmin(d))]
            # weapon colours only on the weapon: small stray blobs of extra
            # colours on the body fold onto the nearest base colour
            comps = components(np.isin(f, extra_idx))
            if comps:
                keep_min = max(6, 0.2 * max(len(c) for c in comps))
                for c in comps:
                    if len(c) < keep_min:
                        for y, x in c:
                            d = ((base_only_lab - srgb_to_lab(palette[f[y, x]])) ** 2).sum(-1)
                            f[y, x] = base_only[int(np.argmin(d))]

    if "cell" in entry:
        cw, ch = entry["cell"]
    elif kind == "single":
        ch, cw = frames[0].shape
    else:
        raise BuildError(f"{name}: kind {kind} needs a cell size")
    entry = {**entry, "cell": [cw, ch]}
    offs, extras = layout(frames, entry, name, palette)

    sheet = np.full((ch, cw * len(frames)), -1, int)
    meta_frames = []
    for i, (f, (x, y)) in enumerate(zip(frames, offs)):
        sheet[y : y + f.shape[0], i * cw + x : i * cw + x + f.shape[1]] = f
        cellv = sheet[:, i * cw : (i + 1) * cw]  # view
        if entry.get("anchorFill") and "anchorRect" in extras[i]:
            # make the anchor region (e.g. a robot screen) one flat colour
            r = extras[i]["anchorRect"]
            cellv[r["y"] : r["y"] + r["h"], r["x"] : r["x"] + r["w"]] = nearest_index(palette, entry["anchorColor"])
        for t in entry.get("touchups", []):
            # hand fixes in cell coordinates, either a flat rectangle
            #   {"frames": [..], "rect": [x, y, w, h], "color": "#rrggbb"}
            # or a small pixel grid ('.' leaves the pixel alone, '_' clears it)
            #   {"frames": [..], "at": [x, y], "grid": ["kk.", ...], "colors": {"k": "#rrggbb"}}
            if i not in t["frames"]:
                continue
            if "rect" in t and "replace" in t:
                # swap colours only inside the rectangle: {"rect": [..], "replace": {"#from": "#to"}}
                tx, ty, tw, th = t["rect"]
                box = cellv[ty : ty + th, tx : tx + tw]
                for a_, b_ in t["replace"].items():
                    box[box == nearest_index(palette, a_)] = nearest_index(palette, b_)
            elif "rect" in t:
                tx, ty, tw, th = t["rect"]
                cellv[ty : ty + th, tx : tx + tw] = nearest_index(palette, t["color"])
            else:
                tx, ty = t["at"]
                for gy, row in enumerate(t["grid"]):
                    for gx, chr_ in enumerate(row):
                        if chr_ == "_":
                            cellv[ty + gy, tx + gx] = -1
                        elif chr_ != ".":
                            cellv[ty + gy, tx + gx] = nearest_index(palette, t["colors"][chr_])
        ys_, xs_ = np.nonzero(cellv >= 0)
        bbox = {"x": int(xs_.min()), "y": int(ys_.min()),
                "w": int(xs_.max() - xs_.min() + 1), "h": int(ys_.max() - ys_.min() + 1)}
        meta_frames.append({"index": i, "bbox": bbox, **extras[i]})
    if entry.get("unifyBelow"):
        # Redrawn copies of one object (door closed/open): differences from frame 0
        # smaller than unifyBelow pixels are source noise, so copy frame 0 there.
        base = sheet[:, :cw]
        for i in range(1, len(frames)):
            cellv = sheet[:, i * cw : (i + 1) * cw]
            for comp in components(cellv != base):
                if len(comp) < int(entry["unifyBelow"]):
                    ys_, xs_ = zip(*comp)
                    cellv[ys_, xs_] = base[ys_, xs_]
            ys_, xs_ = np.nonzero(cellv >= 0)
            meta_frames[i]["bbox"] = {"x": int(xs_.min()), "y": int(ys_.min()),
                                      "w": int(xs_.max() - xs_.min() + 1), "h": int(ys_.max() - ys_.min() + 1)}
    # recolours and pinned colours can push the count over maxColors: fold the
    # least-used colours into their nearest remaining colour until it fits
    cap = int(entry.get("maxColors", 16))
    while True:
        vals, cnt = np.unique(sheet[sheet >= 0], return_counts=True)
        if len(vals) <= cap:
            break
        drop = vals[np.argmin(cnt)]
        keep = vals[vals != drop]
        d = ((srgb_to_lab(palette[keep]) - srgb_to_lab(palette[drop])) ** 2).sum(-1)
        sheet[sheet == drop] = keep[np.argmin(d)]
    used = sorted(set(np.unique(sheet[sheet >= 0]).tolist()))
    img = Image.fromarray(to_rgba(sheet, palette), "RGBA")
    out = ROOT / entry["out"]
    out.parent.mkdir(parents=True, exist_ok=True)
    write_preview(img, PREVIEW_DIR / f"{name}.png", (cw, ch))
    final = img
    notes_upscale = None
    if entry.get("upscale"):
        # e.g. an app icon: integer nearest-neighbour upscale, then centre-crop to size
        # integer factor that needs the least cropping/padding; padding repeats edge pixels
        tw, th = entry["upscale"]
        cands = {int(v) for v in (tw // img.width, -(-tw // img.width), th // img.height, -(-th // img.height))}
        f = min((c for c in cands if c > 0), key=lambda c: abs(img.width * c - tw) + abs(img.height * c - th))
        a = np.asarray(img.resize((img.width * f, img.height * f), Image.NEAREST))
        py, px_ = max(0, th - a.shape[0]), max(0, tw - a.shape[1])
        a = np.pad(a, ((py // 2, py - py // 2), (px_ // 2, px_ - px_ // 2), (0, 0)), mode="edge")
        t, l = (a.shape[0] - th) // 2, (a.shape[1] - tw) // 2
        final = Image.fromarray(np.ascontiguousarray(a[t : t + th, l : l + tw]), "RGBA")
        notes_upscale = f"upscaled {img.width}x{img.height} x{f} = {img.width * f}x{img.height * f}, cropped/padded to {tw}x{th}"
    if entry.get("opaque"):
        if (np.asarray(final)[..., 3] < 255).any():
            raise BuildError(f"{name}: opaque output requested but the snapped image has transparent pixels")
        final = final.convert("RGB")
    final.save(out)

    airborne = set(entry.get("airborne", []))
    grounded_h = [f.shape[0] for i, f in enumerate(frames) if i not in airborne]
    notes = ([notes_upscale] if notes_upscale else []) + recolor_notes
    if entry.get("targetHeight") and max(grounded_h) != entry["targetHeight"]:
        notes.append(f"tallest grounded frame is {max(grounded_h)}px, targetHeight is {entry['targetHeight']}px")
    H, W = rgba.shape[:2]
    metrics = {
        "pitch": round(pitch, 3),
        "nativeSheetSize": [int(round(W / pitch)), int(round(H / pitch))],
        "cell": [cw, ch],
        "frames": meta_frames,
        "palette": ["#%02x%02x%02x" % tuple(palette[i]) for i in used],
        "sourcePalette": entry["_sourcePalette"],
        "extraColors": entry.get("_extraColors", []),
        "colors": len(used),
        "notes": notes,
    }
    print(f"{name}: pitch {pitch:.2f}px, {len(frames)} frames, {len(used)} colours, "
          f"frame sizes {[f'{f.shape[1]}x{f.shape[0]}' for f in frames]} -> {entry['out']}")
    for n in notes:
        print(f"  note: {n}")
    return metrics


def main(argv: list[str]) -> int:
    entries = json.loads(MANIFEST.read_text())
    if argv:
        unknown = set(argv) - {e["name"] for e in entries}
        if unknown:
            print(f"unknown entries: {', '.join(sorted(unknown))}", file=sys.stderr)
            return 2
        entries = [e for e in entries if e["name"] in argv]
    METRICS.parent.mkdir(parents=True, exist_ok=True)
    all_metrics = json.loads(METRICS.read_text()) if METRICS.exists() else {}
    failed = False
    by_name = {e["name"]: e for e in json.loads(MANIFEST.read_text())}
    for e in entries:
        try:
            if e.get("paletteFrom"):
                bn = e["paletteFrom"]
                if bn not in all_metrics or "sourcePalette" not in all_metrics[bn]:
                    raise BuildError(f"{e['name']}: build {bn} first (paletteFrom)")
                e = {"recolor": by_name[bn].get("recolor", []), **e,
                     "_baseSourcePalette": all_metrics[bn]["sourcePalette"],
                     "_basePalette": all_metrics[bn]["palette"]}
            all_metrics[e["name"]] = build(e)
        except BuildError as err:
            print(f"ERROR {err}", file=sys.stderr)
            failed = True
    METRICS.write_text(json.dumps(all_metrics, indent=2) + "\n")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
