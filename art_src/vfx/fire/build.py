"""Build the fire atlas (NE-601) from the hand-drawn flame sheet in this folder.

    python art_src/vfx/fire/build.py

The sheet is flat cel painting: crimson, orange, amber, yellow and cream nested inside each other. The atlas stores how hot every pixel is
(0 outside, 1 in the core) instead of its colour. The shader cuts that height map at a hard threshold for every tone, so an edge stays sharp
at any size and a flame can burn away from the tips inwards while it flies. Prompt and seed are kept in sheet.json.
Cells 0-8 are the nine flames, 9-11 are the first row again with a narrow root for the stream at the nozzle. 12-14 are single tongues,
thick at the root and thin at the tip, for fire that sticks to something: a flying flame turned on its side reads as a feather. 15-17 are
round clumps for smoke. These six are drawn here, in the same tones.
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = Path(__file__).parent
OUT = HERE.parents[2] / "art/vfx/fire"
CELL = (192, 128)
TONES = 5
OUTSIDE = 12.0  # pixels over which the map falls to zero outside a flame


def tones(image: Image.Image) -> np.ndarray:
    """0 outside, 1 crimson ... 5 cream. The green channel rises with every tone; the drawn ink lines between them are closed."""
    data = np.asarray(image.convert("RGBA")).astype(np.float32) / 255
    solid = (data[..., 3] > 0.5) & (data[..., :3].max(axis=2) > 0.35)
    green, blue = data[..., 1], data[..., 2]
    level = solid.astype(int)
    for tone, limit in ((2, 0.38), (3, 0.6), (4, 0.78), (5, 0.88)):
        level[solid & (green > limit) & ((blue > 0.45) if tone == 5 else True)] = tone
    level = ndimage.median_filter(level, 7)
    shape = ndimage.binary_closing(level > 0, iterations=3)
    out = shape.astype(int)
    for tone in range(2, TONES + 1):
        out[ndimage.binary_opening(ndimage.binary_closing(level >= tone, iterations=4), iterations=2) & shape] = tone
    return out


def heat(level: np.ndarray) -> np.ndarray:
    """A continuous slope through the flat tones: the contour of every tone stays exactly where it was painted."""
    out = np.zeros(level.shape, np.float32)
    for tone in range(1, TONES + 1):
        from_edge = ndimage.distance_transform_edt(level >= tone)
        if tone < TONES and (level > tone).any():
            slope = from_edge / (from_edge + ndimage.distance_transform_edt(level <= tone))
        else:
            slope = np.clip(from_edge / 14.0, 0, 1)
        out[level == tone] = (tone + slope)[level == tone]
    away = ndimage.distance_transform_edt(level == 0)
    out[level == 0] = 1 - np.clip(away / OUTSIDE, 0, 1)[level == 0]
    return out / (TONES + 1)


def narrow_root(cell: np.ndarray) -> np.ndarray:
    """Squeeze the round left end to a fifth of its height so that the flame starts at a nozzle."""
    height, width = cell.shape
    out = np.zeros_like(cell)
    rows = np.arange(height)
    middle = (height - 1) / 2
    for x in range(width):
        t = min(1.0, x / (width * 0.62))
        out[:, x] = np.interp(middle + (rows - middle) / (0.2 + 0.8 * t * t * (3 - 2 * t)), rows, cell[:, x], 0, 0)
    return out


LICK_ROOT = (12, 88)  # where a tongue grows from, in cell pixels; the game reads it from the table


def blobs(points: list[tuple[float, float, float, float]]) -> np.ndarray:
    """A height map from circles (x, y, radius, heat): the crimson contour runs along the outside of all of them."""
    y, x = np.mgrid[0:CELL[1] - 4, 0:CELL[0] - 4].astype(np.float32)
    out = np.zeros_like(x)
    for cx, cy, radius, hot in points:
        inside = 1 - np.hypot(x - cx, y - cy) / radius
        out = np.maximum(out, np.where(inside > 0, 1 / (TONES + 1) + inside * hot, (1 + inside * radius / OUTSIDE) / (TONES + 1)))
    return np.clip(out, 0, 1)


def tongue(seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    bend, phase, fork = rng.uniform(44, 62), rng.uniform(0, 6.28), rng.uniform(0.3, 0.5)

    def centre(t: float) -> tuple[float, float]:
        return LICK_ROOT[0] + 168 * t, LICK_ROOT[1] - bend * t ** 1.7 + 7 * t * np.sin(phase + 5.5 * t)

    points = []
    for t in np.linspace(0, 1, 90):
        radius = 27 * (1 - t) ** 0.75 * min(1, 0.45 + 3.2 * t) * (1 + 0.13 * np.sin(phase * 2 + 13 * t)) + 1.2
        points.append((*centre(t), radius, 0.85 * (1 - 0.75 * t)))
    x, y = centre(fork)
    for t in np.linspace(0, 1, 40):  # one small side tongue on the outside of the bend
        points.append((x + 62 * t, y + 16 + 10 * t - 26 * t * t, 13 * (1 - t) ** 0.8 + 1, 0.4 * (1 - t)))
    return blobs(points)


def clump(seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    points = [(94, 62, 34, 0.8)]
    for angle in np.arange(6) * 1.05 + rng.uniform(0, 1):
        reach = rng.uniform(20, 32)
        points.append((94 + 1.5 * reach * np.cos(angle), 62 + 0.8 * reach * np.sin(angle), rng.uniform(17, 28), rng.uniform(0.4, 0.8)))
    return blobs(points)


def main() -> None:
    sheet = json.loads((HERE / "sheet.json").read_text(encoding="utf-8"))
    whole = heat(tones(Image.open(HERE / sheet["image"])))
    flames = []
    for top, bottom in sheet["rows"]:
        for left, right in sheet["columns"]:
            part = whole[top:bottom, left:right]
            inside = np.argwhere(part > 0.98 / (TONES + 1))
            (t, l), (b, r) = inside.min(0), inside.max(0)
            flames.append(np.pad(part[max(0, t - 14):b + 14, max(0, l - 14):r + 14], 2))
    flames += [narrow_root(cell) for cell in flames[:3]]
    drawn = [tongue(seed) for seed in (3, 8, 21)] + [clump(seed) for seed in (1, 2, 5)]
    flames += drawn
    atlas = np.zeros((CELL[1] * 6, CELL[0] * 3), np.uint8)
    cells = []
    for i, cell in enumerate(flames):
        scale = min((CELL[0] - 4) / cell.shape[1], (CELL[1] - 4) / cell.shape[0])
        size = (int(cell.shape[1] * scale), int(cell.shape[0] * scale))
        small = np.asarray(Image.fromarray((cell * 255).astype(np.float32), "F").resize(size, Image.LANCZOS))
        x, y = i % 3 * CELL[0] + 2, i // 3 * CELL[1] + 2
        atlas[y:y + size[1], x:x + size[0]] = np.clip(small, 0, 255)
        cells.append([x, y, *size])
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(atlas).save(OUT / "fire_atlas.png")
    (OUT / "fire_atlas.json").write_text(json.dumps({"cells": cells, "lick_root": [round(v / size, 3) for v, size in zip(LICK_ROOT, (CELL[0] - 4, CELL[1] - 4))]}), encoding="utf-8", newline="\n")
    assert len(cells) == 18 and atlas.max() > 240 and atlas[0].max() == 0
    print(f"{len(cells)} flames -> {OUT / 'fire_atlas.png'} {atlas.shape[::-1]}")


if __name__ == "__main__":
    main()
