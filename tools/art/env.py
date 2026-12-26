# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy>=1.26", "pillow>=10"]
# ///
"""Build game-ready environment art from the CC0 ansimuz packs in art/vendor/.

Usage (from anywhere):
    uv run tools/art/env.py

Only READS from art/vendor/ (PNG files). Writes:
    apple/assets/env/<theme>/{ground,platform,bg0..bgN,decor}.png + decor.json
    apple/assets/sprites/poof.png, apple/assets/sprites/boom.png
    apple/Game/Data/themes.json

Rules followed: art is never resampled (crop, paste, mirror only); layers are
240 px tall and extended with their own top/bottom rows; every strip that is
meant to repeat horizontally is checked for its wrap seam.
"""
from __future__ import annotations

import json
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps

REPO = Path(__file__).resolve().parents[2]
VENDOR = REPO / "art" / "vendor"
ENV_OUT = REPO / "apple" / "assets" / "env"
SPRITES_OUT = REPO / "apple" / "assets" / "sprites"
THEMES_JSON = REPO / "apple" / "Game" / "Data" / "themes.json"

LAYER_H = 240
FILL_H = 48  # ground below the walkable surface

SL = "sunny-land/Sunny-land-assets-files/PNG"
SF = "sunnyland-forest/Sunny-land-forest-files/PNG"
SW = "sunnyland-woods/Sunny-land-woods-files/ENVIRONMENT"
FOI = "forest-of-illusion/Forest of Illusion Files/Layers"
TF = "tall-forest/Tall Forest Files/Layers"
TREES = "sunnyland-trees/Sunnyland Trees Expansion Files/Sprites/Sliced Trees"
EXPL = "explosions/explosions-pack/spritesheets"


def load(rel: str) -> Image.Image:
    return Image.open(VENDOR / rel).convert("RGBA")


def tile(img: Image.Image, col: int, row: int) -> Image.Image:
    return img.crop((col * 16, row * 16, col * 16 + 16, row * 16 + 16))


def hexcolor(px) -> str:
    return "#%02x%02x%02x" % tuple(px[:3])


def wrap_seam(img: Image.Image, rows: slice | None = None) -> tuple[float, float]:
    """(wrap seam diff, mean internal neighbour-column diff) over opaque-ish rows."""
    a = np.asarray(img).astype(int)
    if rows is not None:
        a = a[rows]
    seam = np.abs(a[:, -1] - a[:, 0]).mean()
    internal = np.abs(a[:, 1:] - a[:, :-1]).mean()
    return float(seam), float(internal)


def save(img: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, optimize=True)


# --------------------------------------------------------------------------- layers

def place_layer(src: Image.Image, dy: int) -> Image.Image:
    """Put src at vertical offset dy in a 240 px tall canvas. Rows above the art
    repeat the art's top row, rows below repeat its bottom row (no scaling)."""
    a = np.asarray(src)
    h = a.shape[0]
    rows = [a[min(max(y - dy, 0), h - 1)] for y in range(LAYER_H)]
    return Image.fromarray(np.stack(rows), "RGBA")


# --------------------------------------------------------------------------- ground

def overhang_of(img: Image.Image, surface: int) -> int:
    alpha = np.asarray(img)[:surface, :, 3]
    used = np.where(alpha.max(axis=1) > 0)[0]
    return int(surface - used[0]) if len(used) else 0


def crop_overhang(strip: Image.Image, surface: int) -> tuple[Image.Image, int]:
    """strip has its walkable surface at y=surface; drop unused rows above."""
    oh = overhang_of(strip, surface)
    out = strip.crop((0, surface - oh, strip.width, surface + FILL_H))
    return out, oh


def paste_wrapped(dst: Image.Image, src: Image.Image, x: int, y: int) -> None:
    dst.alpha_composite(src, (x, y))
    if x + src.width > dst.width:
        dst.alpha_composite(src, (x - dst.width, y))


def ground_hills() -> tuple[Image.Image, int]:
    ts = load(f"{SL}/environment/layers/tileset.png")
    top, plain = tile(ts, 3, 1), tile(ts, 3, 3)
    pebbles = [tile(ts, 5, 7), tile(ts, 7, 7)]
    tufts = [tile(ts, 1, 7), tile(ts, 3, 7)]
    n = 24
    strip = Image.new("RGBA", (n * 16, 16 + FILL_H), (0, 0, 0, 0))
    rnd = random.Random(7)
    for i in range(n):
        strip.alpha_composite(top, (i * 16, 16))
        for r in (1, 2):
            t = plain
            if rnd.random() < (0.3 if r == 1 else 0.22):
                t = rnd.choice(pebbles)
            strip.alpha_composite(t, (i * 16, 16 + r * 16))
    # grass tufts above the surface (they sit in the bottom of their tile)
    for x in (8, 72, 120, 196, 260, 300, 348):
        t = rnd.choice(tufts)
        paste_wrapped(strip, t, x, 0)
    return crop_overhang(strip, 16)


def ground_forest() -> tuple[Image.Image, int]:
    ts = load(f"{SF}/environment/layers/tileset.png")
    tops = {8: tile(ts, 8, 3), 9: tile(ts, 9, 3)}
    below = {8: tile(ts, 8, 4), 9: tile(ts, 9, 4)}  # (8,4) continues (8,3)'s root
    plain, swirl = tile(ts, 9, 5), tile(ts, 9, 6)
    plants = [tile(ts, 8, 2), tile(ts, 9, 2)]
    n = 24
    strip = Image.new("RGBA", (n * 16, 16 + FILL_H), (0, 0, 0, 0))
    rnd = random.Random(11)
    for i in range(n):
        k = rnd.choice((8, 9))
        strip.alpha_composite(tops[k], (i * 16, 16))
        strip.alpha_composite(below[k], (i * 16, 32))
        strip.alpha_composite(swirl if i in (3, 11, 19) else plain, (i * 16, 48))
    for x, p in ((40, 0), (136, 1), (232, 0), (312, 1)):
        paste_wrapped(strip, plants[p], x, 0)
    return crop_overhang(strip, 16)


FOI_COLS = {"A0": 16, "A1": 32, "A2": 48, "A3": 64, "B0": 96, "B1": 112, "B2": 128, "B3": 144}
FOI_SURFACE = 18  # first fully opaque row of both ground blocks in tiles.png


def ground_jungle() -> tuple[Image.Image, int]:
    ts = load(f"{FOI}/tiles.png")
    # 16 px columns of the two 64x64 blocks, ordered so every join is a natural or
    # low-error one (A0/A1 have no good left neighbour, so they are not used).
    seq = ("B0 B1 B2 B3 A2 A3 B0 B1 B2 B3 B0 B2 B3 A2 A3 "
           "B0 B1 B2 B3 B0 B2 B3 A2 A3").split()
    strip = Image.new("RGBA", (len(seq) * 16, FOI_SURFACE + FILL_H), (0, 0, 0, 0))
    for i, c in enumerate(seq):
        x = FOI_COLS[c]
        strip.alpha_composite(ts.crop((x, 0, x + 16, FOI_SURFACE + FILL_H)), (i * 16, 0))
    return crop_overhang(strip, FOI_SURFACE)


# --------------------------------------------------------------------------- platforms

def platform_from_tiles(left, mid, right) -> Image.Image:
    out = Image.new("RGBA", (48, left.height), (0, 0, 0, 0))
    for i, t in enumerate((left, mid, right)):
        out.alpha_composite(t, (i * 16, 0))
    return out


def first_opaque_row(img: Image.Image) -> int:
    a = np.asarray(img)[:, :, 3]
    return int(np.where(a.max(axis=1) > 0)[0][0])


def surface_row(img: Image.Image) -> int:
    """First row that is opaque across the middle piece (the walkable line)."""
    a = np.asarray(img)[:, 16:32, 3]
    return int(np.where(a.min(axis=1) == 255)[0][0])


def platform_hills() -> Image.Image:
    ts = load(f"{SL}/environment/layers/tileset.png")
    return platform_from_tiles(tile(ts, 15, 14), tile(ts, 17, 14), tile(ts, 19, 14))


def platform_forest() -> Image.Image:
    ts = load(f"{SF}/environment/layers/tileset.png")
    return platform_from_tiles(tile(ts, 7, 3), tile(ts, 9, 3), tile(ts, 10, 3))


def carve_cap(piece: np.ndarray, surface: int, outline, left: bool) -> np.ndarray:
    """Round the outer edge of a 16 px cap into a floating-island silhouette and
    outline it with one dark pixel. piece is HxWx4 uint8 (modified copy)."""
    p = piece.copy()
    h, w, _ = p.shape
    for i in range(w):  # i = distance from the outer edge
        col = i if left else w - 1 - i
        bottom = min(h, surface + 9 + int(i * 1.6))  # underside tapers outwards
        top_cut = surface + (2 if i == 0 else 1 if i == 1 else 0)
        if i < 2:
            p[:top_cut, col, 3] = 0  # no blades on the rounded corner
        p[bottom:, col, 3] = 0
    # one pixel dark outline along the carved underside / outer edge
    a = p[:, :, 3] > 0
    # pad: outside the outer edge and below is transparent, the inner side opaque
    pad = np.zeros((h + 2, w + 2), dtype=bool)
    pad[1:-1, 1:-1] = a
    pad[1:-1, -1 if left else 0] = True
    pad[0, :] = True
    edge = a & ~(pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:])
    edge[:surface + 3] = False  # keep the grass top colours
    p[edge, :3] = outline
    return p


def platform_jungle() -> tuple[Image.Image, int]:
    ts = load(f"{FOI}/tiles.png")
    a = np.asarray(ts)
    top = 11  # first row with grass blades
    h = 32
    # pick the 16 px window (with 16 px of block art on both sides) that repeats best
    best = None
    for b0 in (16, 96):
        for x in range(b0 + 16, b0 + 64 - 32 + 1):
            w = a[FOI_SURFACE:top + h, x:x + 16, :3].astype(int)
            s = np.abs(w[:, -1] - w[:, 0]).mean()
            if best is None or s < best[0]:
                best = (s, x)
    x = best[1]
    band = a[top:top + h].copy()
    surface = int(np.where(band[:, x:x + 16, 3].min(axis=1) == 255)[0][0])
    outline = np.array([0x22, 0x22, 0x22], dtype=np.uint8)
    left = carve_cap(band[:, x - 16:x], surface, outline, left=True)
    mid = band[:, x:x + 16].copy()
    right = carve_cap(band[:, x + 16:x + 32], surface, outline, left=False)
    mid[-1, :, :3] = outline  # same 1 px underside line as the carved caps
    out = np.concatenate([left, mid, right], axis=1)
    return Image.fromarray(out, "RGBA"), x


# --------------------------------------------------------------------------- decor

def trimmed(img: Image.Image) -> Image.Image:
    return img.crop(img.getbbox())


def build_atlas(frames: dict[str, Image.Image], image_name: str, max_w: int = 512):
    """Shelf packer, 1 px padding around and between frames. Phaser JSON Hash."""
    order = sorted(frames, key=lambda k: (-frames[k].height, k))
    x = y = 1
    shelf_h = 0
    pos = {}
    for k in order:
        f = frames[k]
        if x + f.width + 1 > max_w:
            x, y = 1, y + shelf_h + 1
            shelf_h = 0
        pos[k] = (x, y)
        x += f.width + 1
        shelf_h = max(shelf_h, f.height)
    w = max(pos[k][0] + frames[k].width for k in frames) + 1
    h = y + shelf_h + 1
    sheet = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    data = {"frames": {}, "meta": {"app": "tools/art/env.py", "image": image_name,
                                   "format": "RGBA8888", "size": {"w": w, "h": h}, "scale": "1"}}
    for k in sorted(frames):
        f = frames[k]
        fx, fy = pos[k]
        sheet.alpha_composite(f, (fx, fy))
        data["frames"][k] = {
            "frame": {"x": fx, "y": fy, "w": f.width, "h": f.height},
            "rotated": False, "trimmed": False,
            "spriteSourceSize": {"x": 0, "y": 0, "w": f.width, "h": f.height},
            "sourceSize": {"w": f.width, "h": f.height},
        }
    return sheet, data


DECOR = {
    "hills": {
        "big": {"tree": f"{SL}/environment/props/tree.png",
                "tree2": f"{TREES}/tree.png",
                "pine": f"{TREES}/pine.png",
                "house": f"{SL}/environment/props/house.png"},
        "small": {"bush": f"{SL}/environment/props/bush.png",
                  "rock": f"{SL}/environment/props/rock.png",
                  "sign": f"{SL}/environment/props/sign.png",
                  "shrooms": f"{SL}/environment/props/shrooms.png"},
        "extra": {},
    },
    "forest": {
        "big": {"tree": f"{SF}/environment/props/tree.png",
                "house": f"{SF}/environment/props/house.png"},
        "small": {"rock": f"{SF}/environment/props/rock.png",
                  "plant": f"{SF}/environment/props/plant.png",
                  "mushroom-red": f"{SF}/environment/props/mushroom-red.png",
                  "mushroom-brown": f"{SF}/environment/props/mushroom-brown.png"},
        # hangs from above (no ground contact): in the atlas, not in big/small
        "extra": {"vine": f"{SF}/environment/props/vine.png"},
    },
    "jungle": {
        "big": {"palm": f"{TREES}/palm.png"},
        "small": {"plant": f"{TF}/Props/Plant.png",
                  "moss-1": f"{TF}/Props/moss-1.png",
                  "moss-2": f"{TF}/Props/moss-2.png",
                  "rock": f"{TF}/Props/Rock.png"},
        "extra": {},
    },
}


# --------------------------------------------------------------------------- themes

LAYERS = {
    # (source, dy, factor): far to near; bg0 must be opaque
    "hills": [(f"{SW}/bg-clouds.png", 32, 0.05),
              (f"{SW}/bg-mountains.png", 8, 0.2),
              (f"{SW}/bg-trees.png", 0, 0.4)],
    "forest": [(f"{SF}/environment/layers/background.png", 40, 0.1),
               (f"{SF}/environment/layers/middleground.png", 40, 0.35)],
    "jungle": [(f"{FOI}/back.png", -32, 0.1),
               (f"{FOI}/middle.png", -24, 0.35)],
}

GROUND = {"hills": ground_hills, "forest": ground_forest, "jungle": ground_jungle}


def build_theme(name: str, report: list[str]) -> dict:
    out = ENV_OUT / name
    ground, overhang = GROUND[name]()
    save(ground, out / "ground.png")
    s, i = wrap_seam(ground, slice(overhang, None))
    report.append(f"{name}/ground.png {ground.width}x{ground.height} overhang={overhang} wrap seam {s:.1f} (internal {i:.1f})")

    if name == "jungle":
        plat, x = platform_jungle()
        note = f" (middle = tiles.png x={x})"
    else:
        plat = platform_hills() if name == "hills" else platform_forest()
        note = ""
    save(plat, out / "platform.png")
    sy = surface_row(plat)
    mid = plat.crop((16, sy, 32, plat.height))
    s, i = wrap_seam(mid)
    report.append(f"{name}/platform.png {plat.width}x{plat.height} surfaceY={sy} middle self-seam {s:.1f} (internal {i:.1f}){note}")

    layers = []
    for n, (src, dy, factor) in enumerate(LAYERS[name]):
        img = place_layer(load(src), dy)
        if n == 0:
            assert np.asarray(img)[:, :, 3].min() == 255, f"{name} bg0 must be opaque"
            sky = hexcolor(np.asarray(img)[0, 0])
        save(img, out / f"bg{n}.png")
        s, i = wrap_seam(img)
        report.append(f"{name}/bg{n}.png {img.width}x{img.height} dy={dy} factor={factor} wrap seam {s:.1f} (internal {i:.1f}) <- {src.split('/')[-1]}")
        layers.append({"file": f"bg{n}.png", "w": img.width, "factor": factor})

    d = DECOR[name]
    frames = {k: trimmed(load(p)) for group in ("big", "small", "extra") for k, p in d[group].items()}
    sheet, atlas = build_atlas(frames, "decor.png")
    save(sheet, out / "decor.png")
    (out / "decor.json").write_text(json.dumps(atlas, indent=2) + "\n")
    report.append(f"{name}/decor.png {sheet.width}x{sheet.height}: " +
                  ", ".join(f"{k} {f.width}x{f.height}" for k, f in frames.items()))

    return {
        "ground": {"w": ground.width, "h": ground.height, "overhang": overhang},
        "platform": {"pieceW": 16, "h": plat.height, "surfaceY": sy},
        "layers": layers,
        "decor": {"big": list(d["big"]), "small": list(d["small"])},
        "skyColor": sky,
    }


def build_fx(report: list[str]) -> None:
    frames = [load(f"{SL}/sprites/enemy-death/enemy-death-{i}.png") for i in range(1, 7)]
    fw, fh = frames[0].size
    assert all(f.size == (fw, fh) for f in frames)
    poof = Image.new("RGBA", (fw * len(frames), fh), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        poof.alpha_composite(f, (i * fw, 0))
    save(poof, SPRITES_OUT / "poof.png")
    report.append(f"sprites/poof.png {poof.width}x{poof.height}: {len(frames)} frames of {fw}x{fh}")

    boom = load(f"{EXPL}/explosion-3.png")
    bw, bh = 128, boom.height
    assert boom.width % bw == 0
    save(boom, SPRITES_OUT / "boom.png")
    report.append(f"sprites/boom.png {boom.width}x{boom.height}: {boom.width // bw} frames of {bw}x{bh}")


def main() -> None:
    report: list[str] = []
    themes = {name: build_theme(name, report) for name in ("hills", "forest", "jungle")}
    build_fx(report)
    THEMES_JSON.parent.mkdir(parents=True, exist_ok=True)
    THEMES_JSON.write_text(json.dumps(themes, indent=2) + "\n")
    print("\n".join(report))
    print(f"wrote {THEMES_JSON.relative_to(REPO)}")


if __name__ == "__main__":
    main()
