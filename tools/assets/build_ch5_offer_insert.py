"""Draw the close-up of Ye's confidentiality offer for CH5-3 (ST-71): the sheet she lays on the pawnshop counter.

Same table, paper and type as the CH5-2 appendix close-up (tools/assets/build_ch5_appendix_insert.py), so the two
pages read as a pair: the same 480,000 in the same large figures. No words, nothing to translate: a header code, the
figure, and a single column, Rin's (R-0417), with an empty signature line. There is no second party: the money comes
from the company and only she signs.

Usage: python tools/assets/build_ch5_offer_insert.py
"""
from __future__ import annotations

import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

import texture_import
from build_ch5_appendix_insert import FAINT, FONT, H, INK, PAPER, ROOT, RULE, W, _shadow, _table

OUT = ROOT / "art/environment/scene_props/ch5_offer"
PAGE = (330, 60, 950, 690)
COLUMN = (430, 850)
COLUMN_TOP = 476
FIGURE_FOCUS = (640, 330)   # the 480,000, for the camera (texture pixels)


def page() -> Image.Image:
    image = _table()
    _shadow(image, PAGE)
    draw = ImageDraw.Draw(image)
    draw.rectangle(PAGE, fill=PAPER)
    small = ImageFont.truetype(str(FONT), 22)
    mid = ImageFont.truetype(str(FONT), 34)
    big = ImageFont.truetype(str(FONT), 132)
    draw.text((380, 96), "C-09 / R", font=mid, fill=INK)
    draw.text((900, 102), "1 / 1", font=small, fill=FAINT, anchor="ra")
    draw.line((370, 150, 910, 150), fill=INK, width=3)
    for y in (188, 220):   # two short clause lines: much less to read than the appendix
        rng = random.Random(y + 9)
        x = 380
        while x < 880:
            length = rng.randint(28, 110)
            draw.line((x, y, min(x + length, 900), y), fill=(150, 142, 120), width=6)
            x += length + rng.randint(10, 22)
    draw.text(FIGURE_FOCUS, "480,000", font=big, fill=INK, anchor="mm")
    draw.line((400, 410, 880, 410), fill=RULE, width=2)
    x0, x1 = COLUMN
    draw.rectangle((x0, COLUMN_TOP, x1, COLUMN_TOP + 170), outline=RULE, width=3)
    draw.line((x0, COLUMN_TOP + 56, x1, COLUMN_TOP + 56), fill=RULE, width=2)
    draw.text((x0 + 24, COLUMN_TOP + 14), "R-0417", font=mid, fill=INK)
    draw.line((x0 + 24, COLUMN_TOP + 134, x1 - 24, COLUMN_TOP + 134), fill=INK, width=2)   # signature line, empty
    draw.text((x0 + 24, COLUMN_TOP + 140), "x", font=small, fill=FAINT)
    # the counter lamp hangs right above: an even pool of light, falling off to the corners
    light = Image.new("L", (W, H), 0)
    ImageDraw.Draw(light).ellipse((140, -180, 1140, 820), fill=64)
    image.paste((255, 214, 150), mask=light.filter(ImageFilter.GaussianBlur(140)))
    return image


def main() -> int:
    if not FONT.exists():
        print(f"missing font {FONT.relative_to(ROOT).as_posix()}", file=sys.stderr)
        return 1
    OUT.mkdir(parents=True, exist_ok=True)
    page().save(OUT / "ch5_offer__page.png")
    print(f"wrote {OUT.relative_to(ROOT).as_posix()}/ch5_offer__page.png")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
