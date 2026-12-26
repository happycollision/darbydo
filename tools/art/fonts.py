# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy>=1.26", "pillow>=10"]
# ///
"""Rasterise Press Start 2P into fixed-cell bitmap font sheets for the game's BitmapText.

Usage (from the repository root):
    uv run tools/art/fonts.py

Reads art/fonts-src/PressStart2P-Regular.ttf (downloaded from google/fonts,
ofl/pressstart2p; treated as data only) and writes, 16 glyphs per row, ASCII
32..126 in order starting at space:
    apple/assets/fonts/font8.png    8x8 cells, white glyphs
    apple/assets/fonts/font8o.png   10x10 cells, white glyph + 1px #1a1c2c outline
    apple/assets/fonts/font16o.png  18x18 cells, 2x glyph shaded white -> #c8d0e0
                                     in three bands + 1px #1a1c2c outline
and copies OFL.txt next to them.
"""
from __future__ import annotations

import shutil
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "art" / "fonts-src"
OUT = ROOT / "apple" / "assets" / "fonts"
PREVIEW = ROOT / ".amp" / "in" / "orb-backup" / "preview"
CHARS = "".join(chr(c) for c in range(32, 127))
PER_ROW = 16
OUTLINE = (0x1A, 0x1C, 0x2C, 255)
BANDS = [(0xFF, 0xFF, 0xFF), (0xE4, 0xE8, 0xF0), (0xC8, 0xD0, 0xE0)]  # top, middle, bottom


def glyph_masks() -> list[np.ndarray]:
    font = ImageFont.truetype(str(SRC / "PressStart2P-Regular.ttf"), 8)
    masks = []
    for ch in CHARS:
        im = Image.new("1", (8, 8), 0)
        d = ImageDraw.Draw(im)
        d.fontmode = "1"  # no anti-aliasing
        d.text((0, 0), ch, font=font, fill=1, anchor="la")
        # make sure nothing fell outside the 8x8 cell
        big = Image.new("1", (24, 24), 0)
        bd = ImageDraw.Draw(big)
        bd.fontmode = "1"
        bd.text((8, 8), ch, font=font, fill=1, anchor="la")
        m = np.asarray(big, bool)
        assert m.sum() == np.asarray(im, bool).sum(), f"glyph {ch!r} does not fit 8x8"
        masks.append(np.asarray(im, bool))
    return masks


def grow8(m: np.ndarray) -> np.ndarray:
    p = np.pad(m, 1)
    out = np.zeros_like(m)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            out |= p[1 + dy : 1 + dy + m.shape[0], 1 + dx : 1 + dx + m.shape[1]]
    return out


def sheet(cells: list[np.ndarray]) -> Image.Image:
    ch, cw = cells[0].shape[:2]
    rows = (len(cells) + PER_ROW - 1) // PER_ROW
    out = np.zeros((rows * ch, PER_ROW * cw, 4), np.uint8)
    for i, c in enumerate(cells):
        y, x = (i // PER_ROW) * ch, (i % PER_ROW) * cw
        out[y : y + ch, x : x + cw] = c
    return Image.fromarray(out, "RGBA")


def plain(m: np.ndarray) -> np.ndarray:
    c = np.zeros(m.shape + (4,), np.uint8)
    c[m] = (255, 255, 255, 255)
    return c


def outlined(m: np.ndarray, cell: int, shade: bool) -> np.ndarray:
    g = np.zeros((cell, cell), bool)
    g[1 : 1 + m.shape[0], 1 : 1 + m.shape[1]] = m
    ring = grow8(g) & ~g
    c = np.zeros((cell, cell, 4), np.uint8)
    c[ring] = OUTLINE
    if shade:
        n = m.shape[0]
        for y in range(n):
            band = BANDS[min(len(BANDS) - 1, y * len(BANDS) // n)]
            row = g[1 + y]
            c[1 + y][row] = band + (255,)
    else:
        c[g] = (255, 255, 255, 255)
    return c


def preview(img: Image.Image, cw: int, ch: int, path: Path, s: int = 6) -> None:
    w, h = img.size
    bg = Image.new("RGBA", (w * s, h * s))
    d = ImageDraw.Draw(bg)
    t = 12
    for yy in range(0, h * s, t):
        for xx in range(0, w * s, t):
            col = (120, 160, 220, 255) if (xx // t + yy // t) % 2 else (230, 200, 120, 255)
            d.rectangle([xx, yy, xx + t - 1, yy + t - 1], fill=col)
    big = img.resize((w * s, h * s), Image.NEAREST)
    bg.alpha_composite(big)
    d = ImageDraw.Draw(bg)
    for x in range(0, w + 1, cw):
        d.line([(x * s, 0), (x * s, h * s)], fill=(255, 0, 140, 120))
    for y in range(0, h + 1, ch):
        d.line([(0, y * s), (w * s, y * s)], fill=(255, 0, 140, 120))
    path.parent.mkdir(parents=True, exist_ok=True)
    bg.convert("RGB").save(path)


def main() -> None:
    masks = glyph_masks()
    OUT.mkdir(parents=True, exist_ok=True)
    outputs = {
        "font8": ([plain(m) for m in masks], 8),
        "font8o": ([outlined(m, 10, False) for m in masks], 10),
        "font16o": ([outlined(m.repeat(2, 0).repeat(2, 1), 18, True) for m in masks], 18),
    }
    for name, (cells, size) in outputs.items():
        img = sheet(cells)
        img.save(OUT / f"{name}.png")
        preview(img, size, size, PREVIEW / f"{name}.png")
        print(f"{name}: {img.width}x{img.height}, cell {size}x{size}, {len(cells)} glyphs, {PER_ROW} per row")
    shutil.copyfile(SRC / "OFL.txt", OUT / "OFL.txt")


if __name__ == "__main__":
    main()
