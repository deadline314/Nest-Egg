"""Cut the weapon and hazard parts out of the generated sheets (NE-580): art/weapons/enemy_gear/enemy_gear.png + .json.

    python art_src/weapons/enemy_gear/build.py

The sheets are painted on white. White connected to the border is background; parts with "holes" (chain links, the hook eye)
also lose white patches inside them of at least that many pixels; smaller ones, and all in the other parts, are highlights. Every part is scaled so that grip to tip has the length written in sheet.json, at PIXELS_PER_UNIT.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

HERE = Path(__file__).parent
ROOT = HERE.parents[2]
OUT = ROOT / "art/weapons/enemy_gear"
PIXELS_PER_UNIT = 6.0
WHITE = 226
PAD = 3
WIDTH = 384


def cut_out(image: Image.Image, holes: int) -> np.ndarray:
    rgb = np.asarray(image.convert("RGB")).astype(np.float32)
    labels, count = ndimage.label(rgb.min(axis=2) >= WHITE)
    sizes = ndimage.sum_labels(np.ones(labels.shape), labels, np.arange(count + 1))
    border = np.unique(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]))
    paper = sizes >= holes if holes else np.isin(np.arange(count + 1), border)
    solid = ~(paper[labels] & (labels > 0))
    solid = ndimage.binary_erosion(solid, iterations=1, border_value=1)
    nearest = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    rgb = rgb[nearest[0], nearest[1]]  # the edge keeps the colour of the part, not of the white paper
    return np.dstack([rgb, solid * 255.0])


def shrink(pixels: np.ndarray, size: tuple[int, int]) -> Image.Image:
    alpha = pixels[..., 3:] / 255.0
    layers = [Image.fromarray((pixels[..., i] * alpha[..., 0]).astype(np.float32)).resize(size, Image.LANCZOS) for i in range(3)]
    small = np.clip(np.asarray(Image.fromarray(alpha[..., 0].astype(np.float32)).resize(size, Image.LANCZOS)), 0, 1)
    rgb = np.dstack([np.asarray(layer) for layer in layers]) / np.maximum(small[..., None], 1e-3)
    return Image.fromarray(np.dstack([np.clip(rgb, 0, 255), small * 255]).round().astype(np.uint8), "RGBA")


def name_board() -> Image.Image:
    """The job list the cleanup captain holds: a scuffed slab with rubber corners. The rows are only strokes, never writing."""
    s = 4
    art = Image.new("RGBA", (96 * s, 72 * s))
    pen = ImageDraw.Draw(art)
    box = lambda x0, y0, x1, y1: (x0 * s, y0 * s, x1 * s, y1 * s)
    pen.rounded_rectangle(box(3, 4, 93, 68), 9 * s, fill=(46, 48, 52, 255), outline=(20, 20, 23, 255), width=2 * s)
    for x, y in ((2, 3), (76, 3), (2, 53), (76, 53)):
        pen.rounded_rectangle(box(x, y, x + 18, y + 16), 7 * s, fill=(30, 30, 34, 255))
    pen.line([(8 * s, 6 * s), (88 * s, 6 * s)], fill=(104, 106, 110, 255), width=s)
    pen.rounded_rectangle(box(11, 12, 85, 60), 4 * s, fill=(150, 112, 62, 255), outline=(16, 15, 15, 255), width=2 * s)
    for i, wide in enumerate((46, 58, 40, 54)):
        y = 20 + i * 10
        pen.rounded_rectangle(box(18, y, 22, y + 4), s, fill=(66, 42, 20, 255))
        pen.rounded_rectangle(box(27, y, 27 + wide - 8, y + 4), 2 * s, fill=(66, 42, 20, 255))
    pen.line([(62 * s, 13 * s), (83 * s, 34 * s)], fill=(186, 148, 92, 255), width=s)
    pen.line([(9 * s, 63 * s), (30 * s, 66 * s)], fill=(88, 90, 94, 255), width=s)
    return art.resize((96, 72), Image.LANCZOS)


def main() -> None:
    spec = json.loads((HERE / "sheet.json").read_text(encoding="utf-8"))
    sheets = {name: Image.open(HERE / name) for name in spec["sheets"]}
    parts, table, x, y, row = [], {}, PAD, PAD, 0
    drawn = {"name_board": (name_board(), [48.0, 66.0], 11)}
    for name, piece in spec["pieces"].items():
        left, top, right, bottom = piece["box"]
        scale = piece["length"] * PIXELS_PER_UNIT / math.dist(piece["grip"], piece["tip"])
        size = (max(1, round((right - left) * scale)), max(1, round((bottom - top) * scale)))
        art = shrink(cut_out(sheets[piece["sheet"]].crop(piece["box"]), int(piece.get("holes", 0))), size)
        if x + size[0] + PAD > WIDTH:
            x, y, row = PAD, y + row + PAD, 0
        parts.append((art, (x, y)))
        table[name] = {"region": [x, y, *size], "grip": [round((piece["grip"][0] - left) * scale, 2), round((piece["grip"][1] - top) * scale, 2)],
                       "length": piece["length"]}
        x, row = x + size[0] + PAD, max(row, size[1])
    for name, (art, grip, length) in drawn.items():
        if x + art.width + PAD > WIDTH:
            x, y, row = PAD, y + row + PAD, 0
        parts.append((art, (x, y)))
        table[name] = {"region": [x, y, *art.size], "grip": grip, "length": length}
        x, row = x + art.width + PAD, max(row, art.height)
    atlas = Image.new("RGBA", (WIDTH, y + row + PAD))
    for art, at in parts:
        atlas.paste(art, at)
    OUT.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT / "enemy_gear.png")
    data = {"texture": "enemy_gear.png", "pixels_per_unit": PIXELS_PER_UNIT, "pieces": table}
    (OUT / "enemy_gear.json").write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")
    print(atlas.size, table)


if __name__ == "__main__":
    main()
