# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy>=1.26", "pillow>=10"]
# ///
"""Apple TV app icon and Top Shelf images -> the tvOS brand assets catalog.

Usage (from the repository root):
    uv run tools/art/tvos.py

Only READS existing game art (true 1:1 pixel art):
    apple/assets/sprites/logo.png, trilby.png, darby.png, marvin.png
    apple/assets/env/hills/bg0..bg2.png, ground.png, apple/Game/Data/themes.json
Writes (replacing it completely):
    apple/tvOS/Assets.xcassets/App Icon & Top Shelf Image.brandassets/
and flattened previews to .amp/in/orb-backup/preview/tvos-*.png.

Every image is one scene laid out in game pixels, rendered at that low
resolution, scaled up by a whole factor with nearest-neighbour and cropped to
the target size. Nothing is drawn by hand and nothing is resampled.

The layered icons have three layers: back (hills sky, mountains, trees and
ground, opaque), middle (the three kids standing on the ground in their win
pose) and front (the logo). The Top Shelf images flatten the same layers with
the kids running.

The catalog layout and every Contents.json key follow what Xcode writes for a
new tvOS app (checked against Xcode-made catalogs, see the final report): the
1x-only App Store icon layers list their image without a "scale" key, exactly
as Xcode does.
"""
from __future__ import annotations

import json
import shutil
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SPRITES = ROOT / "apple" / "assets" / "sprites"
HILLS = ROOT / "apple" / "assets" / "env" / "hills"
THEMES_JSON = ROOT / "apple" / "Game" / "Data" / "themes.json"
CATALOG = ROOT / "apple" / "tvOS" / "Assets.xcassets"
BRAND = CATALOG / "App Icon & Top Shelf Image.brandassets"
PREVIEW_DIR = ROOT / ".amp" / "in" / "orb-backup" / "preview"

INFO = {"author": "xcode", "version": 1}

# Game constants mirrored from apple/Game/Config.swift (WORLD_H, CELL.hero, HERO_FRAME).
WORLD_H = 240
CELL = 64
FRAME_WIN = 9
FRAME_RUN = (1, 2, 3, 4)
HEROES = ("trilby", "darby", "marvin")  # left to right, youngest first

# ---- layout, in game pixels ------------------------------------------------
# A design is laid out on a DESIGN_W x DESIGN_H box; the canvas of each output
# is that box centred, grown to the output's aspect, so wider or taller outputs
# just show more of the hills. Rows are measured from the top of the box.
SURFACE = 109          # box row the ground surface (and the kids' feet) sits on
LOGO_TOP = 6           # box row of the logo's top edge
ICON_KID_GAP = 4       # empty columns between neighbouring kids (icon)
SHELF_KID_GAP = 14     # wider on the Top Shelf, so the run reads as a chase

ICON_BOX = (200, 120)  # 400x240 at 2x, 800x480 at 4x, 1280x768 at 6x
SHELF_BOX = (320, 120)  # 1920x720 at 6x (the wide image's visible 1920 px too)

# (scale, size in px, factor): factor is the whole-number pixel scale.
ICON_SIZES = (("1x", (400, 240), 2), ("2x", (800, 480), 4))
APPSTORE_SIZE = ((1280, 768), 6)
SHELF_SIZES = (("1x", (1920, 720), 6), ("2x", (3840, 1440), 12))
WIDE_SIZES = (("1x", (2320, 720), 6), ("2x", (4640, 1440), 12))

# Top Shelf: the kids run right, eldest leading, each in a different run frame
# so they are not in lockstep.
SHELF_RUN = {"trilby": FRAME_RUN[1], "darby": FRAME_RUN[3], "marvin": FRAME_RUN[0]}


def load(path: Path) -> Image.Image:
    return Image.open(path).convert("RGBA")


def trim(img: Image.Image) -> Image.Image:
    box = img.getbbox()
    assert box, "empty sprite"
    return img.crop(box)


def hero_frame(name: str, frame: int) -> tuple[Image.Image, int]:
    """Frame cropped to its art, plus how many rows of the cell lie below it
    (0: feet on the bottom row, which is the ground line)."""
    sheet = load(SPRITES / f"{name}.png")
    cell = sheet.crop((frame * CELL, 0, frame * CELL + CELL, CELL))
    box = cell.getbbox()
    assert box
    return cell.crop(box), CELL - box[3]


# ---- scene ----------------------------------------------------------------

def theme() -> dict:
    return json.loads(THEMES_JSON.read_text())["hills"]


def tile_x(src: Image.Image, width: int, x0: int) -> Image.Image:
    """src repeated horizontally to `width`, starting at source column x0."""
    out = Image.new("RGBA", (width, src.height))
    x = -(x0 % src.width)
    while x < width:
        out.alpha_composite(src, (max(x, 0), 0), (max(-x, 0), 0))
        x += src.width
    return out


def back_scene(cw: int, ch: int, surface: int) -> Image.Image:
    """Opaque hills backdrop, cw x ch game pixels, ground surface on row `surface`."""
    t = theme()
    g = t["ground"]
    ground_top = WORLD_H - g["h"]               # same placement as Level.ts
    world_surface = ground_top + g["overhang"]
    y0 = world_surface - surface                # world row shown on canvas row 0
    assert 0 <= y0 and y0 + ch <= WORLD_H, "canvas leaves the 240 px world"
    world = Image.new("RGBA", (cw, WORLD_H), t["skyColor"])
    for i, layer in enumerate(t["layers"]):
        img = load(HILLS / layer["file"])
        # offset each layer differently so the tiling seams never line up
        world.alpha_composite(tile_x(img, cw, i * 53))
    ground = load(HILLS / "ground.png")
    world.alpha_composite(tile_x(ground, cw, 40), (0, ground_top))
    out = world.crop((0, y0, cw, y0 + ch))
    assert np.asarray(out)[:, :, 3].min() == 255
    return out


def kids_layer(cw: int, ch: int, ox: int, oy: int, box_w: int, frames: dict, gap: int) -> Image.Image:
    """The three kids side by side, centred in the box, feet on SURFACE."""
    sprites = [hero_frame(n, frames[n]) for n in HEROES]
    total = sum(s.width for s, _ in sprites) + gap * (len(sprites) - 1)
    x = ox + (box_w - total) // 2
    out = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    for img, below in sprites:
        out.alpha_composite(img, (x, oy + SURFACE - img.height - below))
        x += img.width + gap
    return out


def logo_layer(cw: int, ch: int, ox: int, oy: int, box_w: int) -> Image.Image:
    logo = trim(load(SPRITES / "logo.png"))
    out = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    out.alpha_composite(logo, (ox + (box_w - logo.width) // 2, oy + LOGO_TOP))
    return out


def layers(size: tuple[int, int], k: int, box: tuple[int, int], frames: dict, gap: int) -> dict[str, Image.Image]:
    """back/middle/front at `size` px: built at game resolution, scaled by k."""
    w, h = size
    bw, bh = box
    cw, ch = -(-w // k), -(-h // k)            # canvas in game px, rounded up
    assert cw >= bw and ch >= bh
    ox, oy = (cw - bw) // 2, (ch - bh) // 2    # box offset inside the canvas
    small = {
        "back": back_scene(cw, ch, oy + SURFACE),
        "middle": kids_layer(cw, ch, ox, oy, bw, frames, gap),
        "front": logo_layer(cw, ch, ox, oy, bw),
    }
    # the logo must sit above the kids with a clear gap
    kid_top = small["middle"].getbbox()[1]
    logo_bottom = small["front"].getbbox()[3]
    assert kid_top > logo_bottom, (kid_top, logo_bottom)
    out = {}
    for name, img in small.items():
        big = img.resize((cw * k, ch * k), Image.NEAREST)
        cx, cy = (big.width - w) // 2, (big.height - h) // 2
        out[name] = big.crop((cx, cy, cx + w, cy + h))
    return out


def flatten(ls: dict[str, Image.Image]) -> Image.Image:
    img = ls["back"].copy()
    img.alpha_composite(ls["middle"])
    img.alpha_composite(ls["front"])
    return img.convert("RGB")


# ---- catalog --------------------------------------------------------------

def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    # Xcode's own formatting: 2-space indent, sorted keys, "key" : value
    text = json.dumps(data, indent=2, sort_keys=True, separators=(",", " : "))
    path.write_text(text + "\n")


def save_png(img: Image.Image, path: Path, opaque: bool) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if opaque:
        assert img.mode == "RGB" or np.asarray(img)[:, :, 3].min() == 255, path
        img = img.convert("RGB")
    img.save(path, optimize=True)


ICON_FRAMES = {n: FRAME_WIN for n in HEROES}
LAYER_NAMES = (("Front", "front"), ("Middle", "middle"), ("Back", "back"))  # front to back


def write_imagestack(name: str, variants: list[tuple[str | None, dict[str, Image.Image]]]) -> None:
    """variants: (scale or None for the 1x-only App Store icon, layers)."""
    stack = BRAND / f"{name}.imagestack"
    write_json(stack / "Contents.json", {
        "info": INFO,
        "layers": [{"filename": f"{folder}.imagestacklayer"} for folder, _ in LAYER_NAMES],
    })
    for folder, key in LAYER_NAMES:
        layer_dir = stack / f"{folder}.imagestacklayer"
        write_json(layer_dir / "Contents.json", {"info": INFO})
        images = []
        for scale, ls in variants:
            fname = f"{key}.png" if scale in (None, "1x") else f"{key}@{scale}.png"
            save_png(ls[key], layer_dir / "Content.imageset" / fname, opaque=key == "back")
            entry = {"filename": fname, "idiom": "tv"}
            if scale is not None:
                entry["scale"] = scale
            images.append(entry)
        write_json(layer_dir / "Content.imageset" / "Contents.json", {"images": images, "info": INFO})


def write_imageset(name: str, stem: str, variants: list[tuple[str, Image.Image]]) -> None:
    folder = BRAND / f"{name}.imageset"
    images = []
    for scale, img in variants:
        fname = f"{stem}.png" if scale == "1x" else f"{stem}@{scale}.png"
        save_png(img, folder / fname, opaque=True)
        images.append({"filename": fname, "idiom": "tv", "scale": scale})
    write_json(folder / "Contents.json", {"images": images, "info": INFO})


# ---- previews -------------------------------------------------------------

def checker(size: tuple[int, int], sq: int = 8) -> Image.Image:
    w, h = size
    yy, xx = np.mgrid[0:h, 0:w]
    a = np.where(((xx // sq) + (yy // sq)) % 2 == 0, 200, 150).astype(np.uint8)
    return Image.fromarray(np.stack([a, a, a, np.full_like(a, 255)], -1), "RGBA")


def exploded(ls: dict[str, Image.Image]) -> Image.Image:
    """Back, middle and front side by side (layers over a checkerboard), then flat."""
    w, h = ls["back"].size
    pad = 8
    sheet = Image.new("RGB", (4 * w + 5 * pad, h + 2 * pad), (26, 28, 44))
    for i, key in enumerate(("back", "middle", "front")):
        tile = checker((w, h))
        tile.alpha_composite(ls[key])
        sheet.paste(tile.convert("RGB"), (pad + i * (w + pad), pad))
    sheet.paste(flatten(ls), (pad + 3 * (w + pad), pad))
    return sheet


def main() -> None:
    if BRAND.exists():
        shutil.rmtree(BRAND)

    icon = [(scale, layers(size, k, ICON_BOX, ICON_FRAMES, ICON_KID_GAP)) for scale, size, k in ICON_SIZES]
    appstore = layers(*APPSTORE_SIZE, ICON_BOX, ICON_FRAMES, ICON_KID_GAP)
    shelf = [(s, flatten(layers(size, k, SHELF_BOX, SHELF_RUN, SHELF_KID_GAP))) for s, size, k in SHELF_SIZES]
    wide = [(s, flatten(layers(size, k, SHELF_BOX, SHELF_RUN, SHELF_KID_GAP))) for s, size, k in WIDE_SIZES]

    write_json(BRAND / "Contents.json", {
        "assets": [
            {"filename": "App Icon - App Store.imagestack", "idiom": "tv",
             "role": "primary-app-icon", "size": "1280x768"},
            {"filename": "App Icon.imagestack", "idiom": "tv",
             "role": "primary-app-icon", "size": "400x240"},
            {"filename": "Top Shelf Image Wide.imageset", "idiom": "tv",
             "role": "top-shelf-image-wide", "size": "2320x720"},
            {"filename": "Top Shelf Image.imageset", "idiom": "tv",
             "role": "top-shelf-image", "size": "1920x720"},
        ],
        "info": INFO,
    })
    write_imagestack("App Icon", icon)
    write_imagestack("App Icon - App Store", [(None, appstore)])
    write_imageset("Top Shelf Image", "top-shelf", shelf)
    write_imageset("Top Shelf Image Wide", "top-shelf-wide", wide)

    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    flatten(icon[0][1]).save(PREVIEW_DIR / "tvos-icon.png")
    flatten(icon[1][1]).save(PREVIEW_DIR / "tvos-icon@2x.png")
    flatten(appstore).save(PREVIEW_DIR / "tvos-icon-appstore.png")
    exploded(icon[0][1]).save(PREVIEW_DIR / "tvos-icon-layers.png")
    shelf[0][1].save(PREVIEW_DIR / "tvos-topshelf.png")
    wide[0][1].save(PREVIEW_DIR / "tvos-topshelf-wide.png")
    print(f"wrote {BRAND.relative_to(ROOT)}")
    print(f"previews in {PREVIEW_DIR.relative_to(ROOT)}/tvos-*.png")


if __name__ == "__main__":
    main()
