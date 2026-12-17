"""Derive the refused state of the factory restoration terminal (ST-70, CH4-3).

The generated terminal (scene_props.json: abandoned_factory__rail_terminal) has a pale cyan screen and a ring of cyan
lights around its palm plate. When it refuses to restore Egret, the same unit shows them red. Only the lit areas change:
the glow map marks them (grown by one pixel for the soft edge), so cyan-tinted metal highlights elsewhere stay as they
are. The normal map is copied unchanged.

Usage: python tools/assets/build_rail_terminal_denied.py
"""
from __future__ import annotations

import colorsys
import shutil
import sys
from pathlib import Path

from PIL import Image

import texture_import

ROOT = Path(__file__).resolve().parents[2]
DIR = ROOT / "art/environment/scene_props/abandoned_factory"
SOURCE = "abandoned_factory__rail_terminal"
TARGET = SOURCE + "_denied"
DENIED_HUE = 356 / 360


def lit_mask(glow: Image.Image) -> set[tuple[int, int]]:
    """Pixels the glow map lights up, grown by one pixel so the screen's soft edge turns too."""
    pixels = glow.convert("RGBA").load()
    lit = {(x, y) for y in range(glow.height) for x in range(glow.width) if pixels[x, y][3] > 0 and max(pixels[x, y][:3]) > 12}
    return {(x + dx, y + dy) for x, y in lit for dx in (-1, 0, 1) for dy in (-1, 0, 1)}


def redden(image: Image.Image, mask: set[tuple[int, int]], min_val: float) -> tuple[Image.Image, int]:
    """Turn the lit pixels inside the mask red, keeping their brightness and alpha; returns the image and how many changed."""
    out = image.convert("RGBA")
    pixels = out.load()
    changed = 0
    for x, y in mask:
        if not (0 <= x < out.width and 0 <= y < out.height):
            continue
        r, g, b, a = pixels[x, y]
        h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
        if a == 0 or v < min_val:
            continue
        nr, ng, nb = colorsys.hsv_to_rgb(DENIED_HUE, max(s, 0.6), v)
        pixels[x, y] = (round(nr * 255), round(ng * 255), round(nb * 255), a)
        changed += 1
    return out, changed


def main() -> int:
    colour = DIR / f"{SOURCE}.png"
    glow = DIR / f"{SOURCE}_glow.png"
    normal = DIR / f"{SOURCE}_n.png"
    for path in (colour, glow, normal):
        if not path.exists():
            print(f"missing {path.relative_to(ROOT).as_posix()} (generate {SOURCE} with qwen_props.py first)", file=sys.stderr)
            return 1
    glow_image = Image.open(glow)
    mask = lit_mask(glow_image)
    red, count = redden(Image.open(colour), mask, 0.35)
    red_glow, glow_count = redden(glow_image, mask, 0.02)
    if count < 20:
        print(f"{glow.name}: only {count} lit pixels found; regenerate the glow map", file=sys.stderr)
        return 1
    red.save(DIR / f"{TARGET}.png")
    red_glow.save(DIR / f"{TARGET}_glow.png")
    shutil.copyfile(normal, DIR / f"{TARGET}_n.png")
    print(f"{TARGET}: {count} colour pixels and {glow_count} glow pixels turned red")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
