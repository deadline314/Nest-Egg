"""Extend a stage background's floor downward by mirroring its bottom rows (ST-70).

Cutscene shots keep the actors' feet above the dialogue box, so wide shots can look past the bottom edge of the
background art and show the empty gradient under it (it reads as an uneven letterbox). The extension is the bottom
strip of the same picture flipped upside down, so it joins the floor without a seam; stages place it right under the
background (ch2_stages.floor_extension).

Some pictures end in a flat band under the floor (the nursing ward has a plain grey strip below its glossy floor), and
mirroring that band reads as the edge of a stage. For those, --continue-from=<row> rebuilds everything from that source
row down: the last strip of real floor above it is mirrored (so the join matches the last painted row) and stretched
downward, its reflections soften toward the camera and it darkens gradually; the stage lays it over the band (ch2_stages.floor_extension(scene, start_row=row)).

Usage: python tools/assets/build_stage_floor_extension.py abandoned_factory
       python tools/assets/build_stage_floor_extension.py nursing_ward --continue-from=704
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter, ImageOps

import texture_import

ROOT = Path(__file__).resolve().parents[2]
ROWS = 200   # source pixels; at the stage scale of 0.5 that is 100 stage pixels of extra floor
SAMPLE = 36  # rows of real floor right above --continue-from that get stretched downward
DARKEST = 0.62   # brightness at the bottom of a continued floor (falls off toward the camera like the lamp light)
SOFTEN = 22      # blur radius the reflections reach at the bottom of a continued floor


def continued_floor(image: Image.Image, start: int) -> Image.Image:
    """Floor from source row `start` to ROWS below the picture: the SAMPLE rows above it, mirrored and stretched down;
    the reflections blur toward the camera and the floor darkens."""
    if not SAMPLE <= start < image.height:
        raise ValueError(f"--continue-from={start} must be between {SAMPLE} and {image.height - 1}")
    height = image.height - start + ROWS
    sample = ImageOps.flip(image.crop((0, start - SAMPLE, image.width, start)))
    strip = sample.resize((image.width, height), Image.Resampling.BICUBIC)
    sharp = np.asarray(strip, dtype=np.float32)
    soft = np.asarray(strip.filter(ImageFilter.GaussianBlur(SOFTEN)), dtype=np.float32)
    mix = np.linspace(0.0, 1.0, height, dtype=np.float32)[:, None, None] ** 0.6
    fall = np.linspace(1.0, DARKEST, height, dtype=np.float32)[:, None, None]
    floor = (sharp * (1.0 - mix) + soft * mix) * fall
    return Image.fromarray(np.clip(floor, 0, 255).astype(np.uint8))


def main(scene: str, start: int | None = None) -> int:
    source = ROOT / f"art/environment/scenes/{scene}.webp"
    if not source.exists():
        print(f"missing background {source.relative_to(ROOT).as_posix()}", file=sys.stderr)
        return 1
    image = Image.open(source).convert("RGB")
    if start is None:
        strip = ImageOps.flip(image.crop((0, image.height - ROWS, image.width, image.height)))
    else:
        strip = continued_floor(image, start)
    target = source.with_name(f"{scene}_floor_ext.png")
    strip.save(target)
    print(f"wrote {target.relative_to(ROOT).as_posix()} ({strip.width}x{strip.height})")
    return 0


if __name__ == "__main__":
    args = [arg for arg in sys.argv[1:] if not arg.startswith("--continue-from=")]
    starts = [int(arg.split("=", 1)[1]) for arg in sys.argv[1:] if arg.startswith("--continue-from=")]
    if len(args) != 1 or len(starts) > 1:
        print(__doc__, file=sys.stderr)
        sys.exit(2)
    sys.exit(texture_import.finish_pipeline(main(args[0], starts[0] if starts else None)))
