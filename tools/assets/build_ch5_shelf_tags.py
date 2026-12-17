"""Draw the hanging shelf tags Rin turns over in the chapter five opening (ST-71 CH5-1).

Old K's tags are paper tags tied to the shelf edge with string. Three faces, all wordless so there is nothing to
translate: the back (plain paper, how they hang), a written front (printed grid lines with his handwriting across
them) and a blank front (the printed grid only, the handwriting gone: the chapter's "blank label").

Usage: python tools/assets/build_ch5_shelf_tags.py
"""
from __future__ import annotations

import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

import texture_import

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "art/environment/scene_props/ch5_shop"
W, H = 64, 112            # texture; the tag hangs from the top middle (string loop), pivot (32, 0)
TAG = (8, 30, 56, 108)    # paper body
HOLE = (32, 38)
PAPER = (222, 212, 186, 255)
BACK = (200, 189, 162, 255)
STRING = (150, 128, 96, 255)
GRID = (150, 140, 118, 255)
INK = (40, 36, 44, 255)
GRID_ROWS = (56, 70, 84, 98)


def _tag(face: tuple[int, int, int, int]) -> Image.Image:
    image = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw.line([(32, 0), (26, 20), (HOLE[0], HOLE[1])], fill=STRING, width=2)
    draw.line([(32, 0), (38, 20), (HOLE[0], HOLE[1])], fill=STRING, width=2)
    x0, y0, x1, y1 = TAG
    draw.polygon([(x0 + 10, y0), (x1 - 10, y0), (x1, y0 + 10), (x1, y1), (x0, y1), (x0, y0 + 10)], fill=face)
    draw.ellipse([HOLE[0] - 4, HOLE[1] - 4, HOLE[0] + 4, HOLE[1] + 4], fill=(0, 0, 0, 0), outline=STRING, width=2)
    return image


def _grid(image: Image.Image) -> None:
    draw = ImageDraw.Draw(image)
    for y in GRID_ROWS:
        draw.line([(TAG[0] + 6, y), (TAG[2] - 6, y)], fill=GRID, width=1)


def _handwriting(image: Image.Image, seed: int) -> None:
    """Scribbled strokes sitting on the grid rows: reads as handwriting at game size, no real characters."""
    draw = ImageDraw.Draw(image)
    rng = random.Random(seed)
    for row in GRID_ROWS[:3]:
        x = TAG[0] + 8
        end = TAG[2] - rng.randint(8, 18)
        while x < end:
            w = rng.randint(4, 8)
            top = row - rng.randint(6, 10)
            points = [(x, row - 1), (x + w * 0.3, top), (x + w * 0.6, row - 2), (x + w, top + rng.randint(0, 4))]
            draw.line(points, fill=INK, width=2, joint="curve")
            x += w + rng.randint(1, 3)


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    back = _tag(BACK)
    written = _tag(PAPER)
    _grid(written)
    _handwriting(written, 417)
    blank = _tag(PAPER)
    _grid(blank)
    for name, image in (("back", back), ("written", written), ("blank", blank)):
        image = image.filter(ImageFilter.SMOOTH)
        target = OUT / f"ch5_shop__tag_{name}.png"
        image.save(target)
        print(f"wrote {target.relative_to(ROOT).as_posix()}")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
