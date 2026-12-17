"""Draw the close-up of the memory redemption appendix for CH5-2 (ST-71): the page Old K leaves on the basement table.

1280x720, the page seen from above on the dark table under the hanging lamp, like the chapter four ledger close-up.
No words, so nothing to translate: a header code, the redemption fee 480,000 in large type, and two consent columns
at the bottom. The left column is the recipient's: printed with Rin's code R-0417 (the same code as her row in the
factory's original ledger) and an empty signature line. The right column is the anchor's: the code is blank and the
signature line is empty, the column the camera ends on while Old K says he has not decided.

Usage: python tools/assets/build_ch5_appendix_insert.py
"""
from __future__ import annotations

import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

import texture_import

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "art/environment/scene_props/ch5_appendix"
FONT = ROOT / "art/fonts/IBMPlexMono-Medium.ttf"
W, H = 1280, 720
TABLE = (46, 34, 22)
PAPER = (226, 218, 194)
RULE = (170, 160, 134)
INK = (36, 34, 42)
FAINT = (120, 112, 98)
PAGE = (250, 40, 1030, 700)
COLUMNS = ((300, 620), (660, 980))    # recipient, anchor (x0, x1 on the page)
COLUMN_TOP = 470
ANCHOR_FOCUS = (820, 560)              # the empty anchor column, for the camera (texture pixels)


def _table() -> Image.Image:
    image = Image.new("RGB", (W, H), TABLE)
    draw = ImageDraw.Draw(image)
    rng = random.Random(480)
    for _ in range(240):   # wood grain
        y = rng.randrange(H)
        shade = rng.randint(-7, 7)
        draw.line([(0, y), (W, y + rng.randint(-5, 5))], fill=tuple(max(0, c + shade) for c in TABLE), width=rng.randint(1, 3))
    return image


def _shadow(image: Image.Image, box: tuple[int, int, int, int]) -> None:
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).rectangle((box[0] + 12, box[1] + 16, box[2] + 12, box[3] + 16), fill=150)
    image.paste((10, 7, 4), mask=mask.filter(ImageFilter.GaussianBlur(14)))


def _column(draw: ImageDraw.ImageDraw, x0: int, x1: int, code: str | None, small, mid) -> None:
    """One consent column: a ruled box, the printed party code (or a blank field) and an empty signature line."""
    draw.rectangle((x0, COLUMN_TOP, x1, COLUMN_TOP + 190), outline=RULE, width=3)
    draw.line((x0, COLUMN_TOP + 56, x1, COLUMN_TOP + 56), fill=RULE, width=2)
    if code:
        draw.text((x0 + 24, COLUMN_TOP + 14), code, font=mid, fill=INK)
    else:
        draw.text((x0 + 24, COLUMN_TOP + 14), "A-", font=mid, fill=INK)
        draw.line((x0 + 76, COLUMN_TOP + 44, x0 + 220, COLUMN_TOP + 44), fill=FAINT, width=2)   # the code was never filled in
    draw.line((x0 + 24, COLUMN_TOP + 150, x1 - 24, COLUMN_TOP + 150), fill=INK, width=2)        # signature line, empty
    draw.text((x0 + 24, COLUMN_TOP + 158), "x", font=small, fill=FAINT)
    draw.rectangle((x1 - 70, COLUMN_TOP + 74, x1 - 24, COLUMN_TOP + 120), outline=RULE, width=2)    # date box, empty


def page() -> Image.Image:
    image = _table()
    _shadow(image, PAGE)
    draw = ImageDraw.Draw(image)
    draw.rectangle(PAGE, fill=PAPER)
    small = ImageFont.truetype(str(FONT), 22)
    mid = ImageFont.truetype(str(FONT), 34)
    big = ImageFont.truetype(str(FONT), 132)
    # header: form code and a ruled band, like the factory ledger
    draw.text((300, 78), "SQ-07 / R", font=mid, fill=INK)
    draw.text((980, 84), "2 / 2", font=small, fill=FAINT, anchor="ra")
    draw.line((290, 132, 990, 132), fill=INK, width=3)
    for y in (172, 204, 236):   # the clause lines above, too small to read at this distance
        rng = random.Random(y)
        x = 300
        while x < 960:
            length = rng.randint(28, 110)
            draw.line((x, y, min(x + length, 980), y), fill=(150, 142, 120), width=6)
            x += length + rng.randint(10, 22)
    # the fee
    draw.text((640, 340), "480,000", font=big, fill=INK, anchor="mm")
    draw.line((330, 420, 950, 420), fill=RULE, width=2)
    _column(draw, *COLUMNS[0], "R-0417", small, mid)
    _column(draw, *COLUMNS[1], None, small, mid)
    # lamp light from the top left, falling off toward the anchor column
    light = Image.new("L", (W, H), 0)
    ImageDraw.Draw(light).ellipse((-200, -260, 900, 640), fill=70)
    image.paste((255, 222, 168), mask=light.filter(ImageFilter.GaussianBlur(120)))
    shade = Image.new("L", (W, H), 0)
    ImageDraw.Draw(shade).rectangle((900, 0, W, H), fill=70)
    image.paste((18, 12, 8), mask=shade.filter(ImageFilter.GaussianBlur(160)))
    return image


def main() -> int:
    if not FONT.exists():
        print(f"missing font {FONT.relative_to(ROOT).as_posix()}", file=sys.stderr)
        return 1
    OUT.mkdir(parents=True, exist_ok=True)
    page().save(OUT / "ch5_appendix__page.png")
    print(f"wrote {OUT.relative_to(ROOT).as_posix()}/ch5_appendix__page.png")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
