"""Extend a stage background's floor downward by mirroring its bottom rows (ST-70).

Cutscene shots keep the actors' feet above the dialogue box, so wide shots can look past the bottom edge of the
background art and show the empty gradient under it (it reads as an uneven letterbox). The extension is the bottom
strip of the same picture flipped upside down, so it joins the floor without a seam; stages place it right under the
background (ch2_stages.floor_extension).

Usage: python tools/assets/build_stage_floor_extension.py abandoned_factory
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageOps

import texture_import

ROOT = Path(__file__).resolve().parents[2]
ROWS = 200   # source pixels; at the stage scale of 0.5 that is 100 stage pixels of extra floor


def main(scene: str) -> int:
    source = ROOT / f"art/environment/scenes/{scene}.webp"
    if not source.exists():
        print(f"missing background {source.relative_to(ROOT).as_posix()}", file=sys.stderr)
        return 1
    image = Image.open(source).convert("RGB")
    strip = ImageOps.flip(image.crop((0, image.height - ROWS, image.width, image.height)))
    target = source.with_name(f"{scene}_floor_ext.png")
    strip.save(target)
    print(f"wrote {target.relative_to(ROOT).as_posix()} ({strip.width}x{strip.height})")
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        sys.exit(2)
    sys.exit(texture_import.finish_pipeline(main(sys.argv[1])))
