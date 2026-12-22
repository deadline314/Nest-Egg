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
from PIL import Image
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


def main() -> None:
    spec = json.loads((HERE / "sheet.json").read_text(encoding="utf-8"))
    sheets = {name: Image.open(HERE / name) for name in spec["sheets"]}
    parts, table, x, y, row = [], {}, PAD, PAD, 0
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
