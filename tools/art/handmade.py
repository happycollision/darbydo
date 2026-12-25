# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy>=1.26", "pillow>=10"]
# ///
"""Hand-authored small sprites -> public/assets/sprites/ui.png + ui.json (Phaser JSON Hash).

Usage (from the repository root):
    uv run tools/art/handmade.py

Sprites are ASCII grids, one character per pixel, coloured with PAL.
Shapes that must be exactly symmetric or round (button discs, arrows, the
blast icon) are generated into the same character grids by small helpers,
then outlined and shaded with the same palette.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
OUT_PNG = ROOT / "public" / "assets" / "sprites" / "ui.png"
OUT_JSON = ROOT / "public" / "assets" / "sprites" / "ui.json"
PREVIEW = ROOT / ".amp" / "in" / "orb-backup" / "preview" / "ui.png"

# SNES-like palette (built around Sweetie-16; outline is #1a1c2c)
PAL = {
    ".": None,
    "k": "#1a1c2c",  # outline navy
    "w": "#ffffff",  # white
    "W": "#f4f4f4",
    "g": "#94b0c2",  # light grey-blue (shade on white)
    "S": "#566c86",  # slate
    "s": "#333c57",  # dark slate
    "d": "#262b44",  # deeper slate
    "Y": "#fff3b0",  # pale yellow
    "y": "#ffcd75",  # yellow
    "o": "#ef7d57",  # orange
    "p": "#f77e8a",  # pink (red highlight)
    "R": "#e43b44",  # red
    "r": "#a22633",  # dark red
    "m": "#5d275d",  # maroon
    "c": "#73eff7",  # cyan
    "b": "#41a6f6",  # blue
    "B": "#3b5dc9",  # dark blue
    "n": "#29366f",  # navy
    "l": "#a7f070",  # lime
    "G": "#38b764",  # green
    "t": "#257179",  # dark teal-green
    "C": "#2cb8d8",  # darker cyan (laser tail)
    "O": "#c4522f",  # dark orange (shade on orange)
    "h": "#f2b46c",  # tan (highlight on wood / nut)
    "a": "#c8783a",  # nut brown
    "A": "#8a4a26",  # dark brown (nut shade, cap)
    "e": "#55301f",  # deep brown (cap texture, stem)
}

# darker shade of each colour, used for pressed buttons
DARKER = {"w": "g", "W": "g", "g": "S", "S": "s", "s": "d", "d": "k", "Y": "y", "y": "o",
          "o": "r", "p": "R", "R": "r", "r": "m", "m": "k", "c": "b", "b": "B", "B": "n",
          "n": "k", "l": "G", "G": "t", "t": "d", "k": "k", ".": ".",
          "C": "b", "O": "r", "h": "a", "a": "A", "A": "e", "e": "k"}


def hex_rgb(h: str) -> tuple[int, int, int]:
    return tuple(int(h[i : i + 2], 16) for i in (1, 3, 5))


# ---------------------------------------------------------------- grid helpers


def grid(text: str) -> list[list[str]]:
    rows = [r.strip() for r in text.split("\n") if r.strip()]
    w = len(rows[0])
    for r in rows:
        assert len(r) == w, f"ragged ASCII sprite row {r!r} (expected width {w})"
        assert all(ch in PAL for ch in r), f"unknown palette key in {r!r}"
    return [list(r) for r in rows]


def blank(w: int, h: int) -> list[list[str]]:
    return [["."] * w for _ in range(h)]


def mask_to_grid(mask: np.ndarray, ch: str) -> list[list[str]]:
    return [[ch if v else "." for v in row] for row in mask]


def outline(g: list[list[str]], key: str = "k", diag: bool = True, pad: int = 1) -> list[list[str]]:
    """Surround filled pixels with an outline (8-neighbour by default)."""
    h, w = len(g), len(g[0])
    out = blank(w + 2 * pad, h + 2 * pad)
    for y in range(h):
        for x in range(w):
            out[y + pad][x + pad] = g[y][x]
    H, W = len(out), len(out[0])
    filled = [[out[y][x] != "." for x in range(W)] for y in range(H)]
    nb = [(-1, 0), (1, 0), (0, -1), (0, 1)] + ([(-1, -1), (-1, 1), (1, -1), (1, 1)] if diag else [])
    for y in range(H):
        for x in range(W):
            if filled[y][x]:
                continue
            if any(0 <= y + dy < H and 0 <= x + dx < W and filled[y + dy][x + dx] for dy, dx in nb):
                out[y][x] = key
    return out


def shade_bottom(g: list[list[str]], src: str, dst: str) -> list[list[str]]:
    """Recolour src pixels whose lower neighbour is not src (a 1px bottom shade)."""
    h, w = len(g), len(g[0])
    out = [row[:] for row in g]
    for y in range(h):
        for x in range(w):
            if g[y][x] == src and (y + 1 >= h or g[y + 1][x] != src):
                out[y][x] = dst
    return out


def stamp(dst: list[list[str]], src: list[list[str]], ox: int, oy: int) -> None:
    for y, row in enumerate(src):
        for x, ch in enumerate(row):
            if ch != "." and 0 <= oy + y < len(dst) and 0 <= ox + x < len(dst[0]):
                dst[oy + y][ox + x] = ch


def flip_h(g):
    return [row[::-1] for row in g]


def rot_ccw(g):  # rotate 90 degrees counter-clockwise (right arrow -> up arrow)
    h, w = len(g), len(g[0])
    return [[g[y][w - 1 - x] for y in range(h)] for x in range(w)]


def rot_cw(g):  # rotate 90 degrees clockwise (top -> right)
    h, w = len(g), len(g[0])
    return [[g[h - 1 - y][x] for y in range(h)] for x in range(w)]


def darker(g):
    return [[DARKER[c] for c in row] for row in g]


# ---------------------------------------------------------------- shapes


def arrow_mask(length: int, half_h: int, shaft_half: int, head_len: int) -> np.ndarray:
    """Right-pointing arrow, exactly symmetric about its middle row."""
    h = 2 * half_h + 1
    m = np.zeros((h, length), bool)
    for y in range(h):
        d = abs(y - half_h)
        if d <= shaft_half:
            m[y, : length - head_len] = True
        # head: full height at its base, narrowing one row per column
        m[y, length - head_len : length - head_len + max(0, head_len - d)] = True
    return m


def burst_mask(size: int, r_out: float, r_in: float, points: int, rot: float = 0.0) -> np.ndarray:
    c = (size - 1) / 2
    m = np.zeros((size, size), bool)
    for y in range(size):
        for x in range(size):
            dx, dy = x - c, y - c
            r = math.hypot(dx, dy)
            a = math.atan2(dy, dx) - rot
            t = (a * points / (2 * math.pi)) % 1.0  # 0 at a point, 0.5 between
            lim = r_in + (r_out - r_in) * abs(1 - 2 * t) ** 1.6
            m[y, x] = r <= lim
    return m


def icon(mask: np.ndarray, fill: str = "w", shade: str = "g", line: str = "k") -> list[list[str]]:
    g = mask_to_grid(mask, fill)
    g = shade_bottom(g, fill, shade)
    return outline(g, line)


def disc(size: int, cy: float, r: float) -> np.ndarray:
    c = (size - 1) / 2
    yy, xx = np.mgrid[0:size, 0:size]
    return (xx - c) ** 2 + (yy - cy) ** 2 <= r * r


def button(size: int, colors: tuple[str, str, str, str], ico: list[list[str]], down: bool) -> list[list[str]]:
    """Round 3D button. colors = (highlight, light, base, dark). The face sits on a
    dark rim 2px lower; the pressed face moves 1px down and is darker."""
    hi, lt, base, dk = colors
    r = size / 2 - 1.0
    face_cy = r - 0.5 + (1 if down else 0)
    rim_cy = r + 1.5
    c = (size - 1) / 2
    g = blank(size, size)
    rim = disc(size, rim_cy, r)
    face = disc(size, face_cy, r)
    yy, xx = np.mgrid[0:size, 0:size]
    for y in range(size):
        for x in range(size):
            if rim[y, x]:
                g[y][x] = "k"
    for y in range(size):
        for x in range(size):
            if not face[y, x]:
                continue
            dx, dy = (x - c) / r, (y - face_cy) / r
            dist = math.hypot(dx, dy)
            if dist > (r - 1.0) / r:  # 1px outline ring
                g[y][x] = "k"
                continue
            light = -0.6 * dx - 0.8 * dy  # light from top-left
            ch = base
            if dist > (r - 3.0) / r and light < -0.25:
                ch = dk  # bevel shadow (bottom-right edge)
            elif dist > (r - 3.0) / r and light > 0.35:
                ch = lt  # bevel light (top-left edge)
            g[y][x] = ch
    # specular highlight: a small arc at the upper left
    for y in range(size):
        for x in range(size):
            if not face[y, x] or g[y][x] == "k":
                continue
            dx, dy = (x - c) / r, (y - face_cy) / r
            if 0.55 < math.hypot(dx + 0.05, dy + 0.05) < 0.72 and dx < -0.1 and dy < -0.25 and dx + dy < -0.75:
                g[y][x] = hi
    # rim shading so the base reads as a darker side, not a second outline
    for y in range(size):
        for x in range(size):
            if rim[y, x] and not face[y, x]:
                dx, dy = (x - c) / r, (y - rim_cy) / r
                if math.hypot(dx, dy) <= (r - 1.0) / r:
                    g[y][x] = DARKER[dk]
    if down:
        g = [[DARKER[ch] if ch not in "k." else ch for ch in row] for row in g]
    ih, iw = len(ico), len(ico[0])
    ox = (size - iw) // 2
    oy = int(round(face_cy - (ih - 1) / 2))
    stamp(g, darker(ico) if down else ico, ox, oy)
    return g


# ---------------------------------------------------------------- sprites


def sprites() -> dict[str, list[list[str]]]:
    S: dict[str, list[list[str]]] = {}

    # thrown acorn: cap on top with a tiny stem, nut pointing down; tumbles clockwise.
    # Frames 1-3 are frame 0 rotated 90/180/270 degrees, re-shaded by hand so the
    # light stays top-left; the assert keeps their silhouettes an exact rotation.
    acorns = [grid(t) for t in ("""
        ...e...
        .aeAeA.
        AeAeAeA
        eeeeeee
        .hhaaA.
        .haaaA.
        ..aAA..
    """, """
        ...ea..
        .hheAe.
        haaeeA.
        aaaeAee
        aaAeeA.
        .AAeAe.
        ...eA..
    """, """
        ..haa..
        .hhaaA.
        .haaAA.
        eeeeeee
        aeAeAeA
        .AeAeA.
        ...e...
    """, """
        ..ae...
        .eAehh.
        .Aeehaa
        eeAeaaA
        .eAeaAA
        .AeeAA.
        ..Ae...
    """)]
    shape = [[ch != "." for ch in row] for row in acorns[0]]
    for i, a in enumerate(acorns):
        assert [[ch != "." for ch in row] for row in a] == shape, f"acorn_{i} is not a rotation of acorn_0"
        shape = rot_cw(shape)
        S[f"acorn_{i}"] = outline(a)  # 9x9

    # laser bolt flying right: white-hot core, cyan body, darker tail tapering left
    S["laser"] = grid("""
        ......kkkkkkk.
        ..kkkkCcccccck
        kCCCCccwwwwwwk
        ..kkkkCcccccck
        ......kkkkkkk.
    """)
    S["bullet_enemy_0"] = grid("""
        ..kkkk..
        .kooook.
        koYyoork
        koyyoork
        kooooork
        koooorrk
        .krrrrk.
        ..kkkk..
    """)
    S["bullet_enemy_1"] = grid("""
        ..kkkk..
        .kryyrk.
        kryYwyok
        kyYwwYok
        kywwYyok
        kryYyork
        .kroork.
        ..kkkk..
    """)

    # muzzle flash: gun is on the left edge, flash fans out to the right
    S["muzzle_0"] = grid("""
        ............
        ............
        ............
        .....oy.....
        ...oyYYyo...
        ..oyYwwYyyo.
        ..oyYwwYyyo.
        ...oyYYyo...
        .....oy.....
        ............
        ............
        ............
    """)
    S["muzzle_1"] = grid("""
        ............
        ......o.....
        .....oy..o..
        ...oyYyooy..
        ..oyYwwYyyo.
        .oyYwwwwYYyo
        .oyYwwwwYYyo
        ..oyYwwYyyo.
        ...oyYyooy..
        .....oy..o..
        ......o.....
        ............
    """)

    # hit spark: small flash -> full 8-ray burst -> fragments flying apart
    S["spark_0"] = grid("""
        ............
        ............
        ............
        .....yy.....
        .....YY.....
        ...yYwwYy...
        ...yYwwYy...
        .....YY.....
        .....yy.....
        ............
        ............
        ............
    """)
    S["spark_1"] = grid("""
        .....oo.....
        .o...yy...o.
        ..o..YY..o..
        ...yoYYoy...
        ....YwwY....
        oyYYwwwwYYyo
        oyYYwwwwYYyo
        ....YwwY....
        ...yoYYoy...
        ..o..YY..o..
        .o...yy...o.
        .....oo.....
    """)
    S["spark_2"] = grid("""
        .....yy.....
        .....oo.....
        .y........y.
        ..o......o..
        ............
        yo........oy
        yo........oy
        ............
        ..o......o..
        .y........y.
        .....oo.....
        .....yy.....
    """)

    # four-point twinkle
    S["star_0"] = grid("""
        .........
        .........
        .........
        ....y....
        ...yYy...
        ....y....
        .........
        .........
        .........
    """)
    S["star_1"] = grid("""
        .........
        .........
        ....y....
        ....Y....
        ..yYwYy..
        ....Y....
        ....y....
        .........
        .........
    """)
    S["star_2"] = grid("""
        ....y....
        ....Y....
        ....Y....
        ...YwY...
        yYYwwwYYy
        ...YwY...
        ....Y....
        ....Y....
        ....y....
    """)
    S["star_3"] = grid("""
        .........
        ....y....
        .y..Y..y.
        ...YwY...
        .yYwwwYy.
        ...YwY...
        .y..Y..y.
        ....y....
        .........
    """)

    S["heart_full"] = grid("""
        ..kkk...kkk..
        .kpRRk.kRRrk.
        kpwpRRkRRRrrk
        kpwRRRRRRRrrk
        kpRRRRRRRRrrk
        kRRRRRRRRrrrk
        .kRRRRRRRrrk.
        ..kRRRRRrrk..
        ...kRRRrrk...
        ....kRrrk....
        .....krk.....
        ......k......
    """)
    S["heart_empty"] = grid("""
        ..kkk...kkk..
        .kSssk.kssdk.
        kSgSsskssssdk
        kSSssssssssdk
        kSsssssssssdk
        kssssssssdddk
        .ksssssssddk.
        ..kssssssdk..
        ...ksssddk...
        ....ksddk....
        .....kdk.....
        ......k......
    """)

    # letter slots: 22x24, bevel (light top-left, dark bottom-right), dark inset interior
    def slot(edge_hi: str, edge_lo: str) -> list[list[str]]:
        w, h = 22, 24
        g = blank(w, h)
        for y in range(h):
            for x in range(w):
                corner = (x in (0, w - 1)) and (y in (0, h - 1))
                if corner:
                    continue
                if x in (0, w - 1) or y in (0, h - 1):
                    g[y][x] = "k"
                elif x == 1 or y == 1:
                    g[y][x] = edge_hi
                elif x == w - 2 or y == h - 2:
                    g[y][x] = edge_lo
                elif x == 2 or y == 2:
                    g[y][x] = "k"  # inner shadow line: the interior looks sunk in
                else:
                    g[y][x] = "d"
        g[1][w - 2] = edge_lo
        g[h - 2][1] = edge_lo
        g[3][3] = "s"  # tiny glint so the inset reads as glassy
        return g

    S["slot"] = slot("g", "S")
    S["slot_next"] = slot("Y", "y")

    # big touch buttons
    arrow = icon(arrow_mask(18, 8, 3, 9))  # 20x19 outlined
    slate = ("S", "S", "s", "d")
    S["btn_right"] = button(44, slate, arrow, False)
    S["btn_right_down"] = button(44, slate, arrow, True)
    S["btn_left"] = button(44, slate, flip_h(arrow), False)
    S["btn_left_down"] = button(44, slate, flip_h(arrow), True)
    up = icon(np.array(rot_ccw(mask_to_grid(arrow_mask(18, 8, 3, 9), "w"))) == "w")
    red = ("p", "p", "R", "r")
    S["btn_jump"] = button(44, red, up, False)
    S["btn_jump_down"] = button(44, red, up, True)
    blast = mask_to_grid(burst_mask(20, 9.6, 4.2, 8, rot=-math.pi / 2), "y")
    core = burst_mask(20, 5.0, 2.6, 8, rot=-math.pi / 2)
    for y in range(20):
        for x in range(20):
            if core[y, x]:
                blast[y][x] = "Y"
    c = disc(20, 9.5, 1.6)
    for y in range(20):
        for x in range(20):
            if c[y, x]:
                blast[y][x] = "w"
    blast = outline(shade_bottom(blast, "y", "o"))
    green = ("l", "l", "G", "t")
    S["btn_shoot"] = button(44, green, blast, False)
    S["btn_shoot_down"] = button(44, green, blast, True)

    # small round buttons (22x22)
    n = 10
    yy, xx = np.mgrid[0:n, 0:n]
    cxy = (n - 1) / 2
    xmask = (np.abs(xx - yy) <= 1) | (np.abs(xx + yy - (n - 1)) <= 1)
    xmask[[0, 0, n - 1, n - 1], [0, n - 1, 0, n - 1]] = False
    pause = np.zeros((n, n), bool)
    pause[1:9, 1:4] = True
    pause[1:9, 6:9] = True
    play = np.zeros((n, n), bool)
    for y in range(n):
        d = abs(y - cxy)
        play[y, 2 : 2 + max(0, int(round(7 - 1.6 * d)))] = True
    def xmask_of(text: str) -> np.ndarray:
        return np.array(grid(text.replace("X", "w"))) == "w"

    # clockwise circular arrow: ring open on the right, arrow head pointing down into the gap
    reset = xmask_of("""
        ...wwwww....
        ..wwwwwww...
        .www...www..
        .ww.....ww..
        ww.....wwwww
        ww......www.
        ww.......w..
        ww..........
        .ww.......ww
        .www....www.
        ..wwwwwwww..
        ...wwwwww...
    """)
    # crosshair / target (shuffle = move the enemies somewhere else)
    target = xmask_of("""
        .....ww.....
        ...wwwwww...
        ..ww.ww.ww..
        .ww......ww.
        .w........w.
        www..ww..www
        www..ww..www
        .w........w.
        .ww......ww.
        ..ww.ww.ww..
        ...wwwwww...
        .....ww.....
    """)
    smalls = {
        "btn_exit": (("p", "p", "R", "r"), xmask),
        "btn_reset": (slate, reset),
        "btn_pause": (slate, pause),
        "btn_play": (slate, play),
        "btn_shuffle": (slate, target),
    }
    for name, (cols, m) in smalls.items():
        ico = icon(m)
        S[name] = button(22, cols, ico, False)
        S[name + "_down"] = button(22, cols, ico, True)

    big_arrow = mask_to_grid(arrow_mask(14, 6, 2, 7), "y")
    big_arrow = shade_bottom(big_arrow, "y", "o")
    for x in range(len(big_arrow[0])):  # highlight along the top edge of every column
        for y in range(len(big_arrow)):
            if big_arrow[y][x] == "y":
                big_arrow[y][x] = "Y"
                break
    S["arrow_right"] = outline(big_arrow)  # 16x15
    S["arrow_right"].append(["."] * 16)  # pad to 16x16

    # side view, facing left, the way the birds fly: head and a tiny beak on the left, tail on the right
    S["bird_0"] = grid("""
        .......SS...
        ......SSs...
        .....SSs....
        .ss..ss...s.
        yssssssssss.
        .sssssssss..
        ......ss....
        ............
    """)
    S["bird_1"] = grid("""
        ............
        ............
        ............
        .ss.......s.
        yssssssssss.
        .sssssssss..
        ....SSss....
        ....SSs.....
    """)

    S["hp_tick"] = grid("""
        YYYYYY
        yyyyyy
    """)
    S["hp_tick_empty"] = grid("""
        SSSSSS
        dddddd
    """)
    S["hp_cap"] = grid("""
        .kkkkkk.
        kgSSSSsk
        kSssssdk
        .kkkkkk.
    """)

    # 12x12 weapon icons for the HUD (10x10 drawings + navy outline)
    S["icon_acorn"] = outline(grid("""
        .....e....
        ...AeAA...
        .AaAeAeAA.
        AeAeAeAeAe
        eeeeeeeeee
        .hhaaaaaA.
        .haaaaaaA.
        ..haaaaA..
        ...aaaAA..
        ....aA....
    """))
    S["icon_slingshot"] = outline(grid("""
        ha......ha
        hrRRRRRRrA
        ha......hA
        .ha....hA.
        ..ha..hA..
        ...haaA...
        ....hA....
        ....hA....
        ....hA....
        ....AA....
    """))
    S["icon_blaster"] = outline(grid("""
        .oo.......
        yyyyyy..Yy
        ooooooyyYy
        ooooooooYy
        OOOOOOOOYy
        .bbB.O..Yy
        .bbB......
        bbB.......
        bbB.......
        BB........
    """))
    S["px"] = grid("w")
    return S


# ---------------------------------------------------------------- packing


def to_image(g: list[list[str]]) -> Image.Image:
    h, w = len(g), len(g[0])
    a = np.zeros((h, w, 4), np.uint8)
    for y in range(h):
        for x in range(w):
            col = PAL[g[y][x]]
            if col:
                a[y, x, :3] = hex_rgb(col)
                a[y, x, 3] = 255
    return Image.fromarray(a, "RGBA")


def pack(images: dict[str, Image.Image], width: int = 256, pad: int = 1):
    order = sorted(images, key=lambda n: (-images[n].height, -images[n].width, n))
    x = y = pad
    shelf = 0
    pos = {}
    for n in order:
        im = images[n]
        if x + im.width + pad > width:
            x, y = pad, y + shelf + pad
            shelf = 0
        pos[n] = (x, y)
        x += im.width + pad
        shelf = max(shelf, im.height)
    height = y + shelf + pad
    sheet = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    for n, (px, py) in pos.items():
        sheet.paste(images[n], (px, py))
    return sheet, pos


def preview(images: dict[str, Image.Image], path: Path, s: int = 6) -> None:
    """Flow layout, 6x nearest on a checkerboard, each frame labelled."""
    width, gap, label = 1500, 14, 14
    rows, row, x = [], [], 0
    for n, im in images.items():
        w = max(im.width * s, 96)
        if x + w > width and row:
            rows.append(row)
            row, x = [], 0
        row.append(n)
        x += w + gap
    rows.append(row)
    heights = [max(images[n].height for n in r) * s + label + gap for r in rows]
    out = Image.new("RGB", (width, sum(heights) + gap), (40, 40, 48))
    d = ImageDraw.Draw(out)
    oy = gap
    for r, rh in zip(rows, heights):
        ox = gap
        for n in r:
            im = images[n]
            w, h = im.width * s, im.height * s
            t = 12
            for yy in range(0, h, t):
                for xx in range(0, w, t):
                    c = (200, 200, 210) if (xx // t + yy // t) % 2 else (150, 150, 165)
                    d.rectangle([ox + xx, oy + yy, ox + min(xx + t, w) - 1, oy + min(yy + t, h) - 1], fill=c)
            big = im.resize((w, h), Image.NEAREST)
            out.paste(big, (ox, oy), big)
            d.text((ox, oy + h + 2), f"{n} {im.width}x{im.height}", fill=(255, 255, 255))
            ox += max(w, 96) + gap
        oy += rh
    path.parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


def main() -> None:
    images = {n: to_image(g) for n, g in sprites().items()}
    sheet, pos = pack(images)
    OUT_PNG.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(OUT_PNG)
    frames = {}
    for n in images:
        x, y = pos[n]
        w, h = images[n].size
        frames[n] = {
            "frame": {"x": x, "y": y, "w": w, "h": h},
            "rotated": False,
            "trimmed": False,
            "spriteSourceSize": {"x": 0, "y": 0, "w": w, "h": h},
            "sourceSize": {"w": w, "h": h},
        }
    meta = {"app": "tools/art/handmade.py", "version": "1.0", "image": OUT_PNG.name, "format": "RGBA8888",
            "size": {"w": sheet.width, "h": sheet.height}, "scale": "1"}
    OUT_JSON.write_text(json.dumps({"frames": frames, "meta": meta}, indent=1) + "\n")
    preview(images, PREVIEW)
    print(f"ui atlas {sheet.width}x{sheet.height}, {len(frames)} frames -> {OUT_PNG.relative_to(ROOT)}")
    for n, im in images.items():
        print(f"  {n:16s} {im.width}x{im.height}")


if __name__ == "__main__":
    main()
