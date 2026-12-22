"""Draw the close-up of the factory's original ledger for CH4-3 (ST-70): the closed cover and the open page.

Same frame as Rin's notebook insert (1280x720, the book seen from above on a dark desk). No words, so nothing to
translate: the cover carries the batch number 17; the page is a typed table of batch row, recipient code, anchor code
and wear. One row, the one Rin reads aloud, has its anchor code blacked out with marker and reads 91%.

Usage: python tools/assets/build_ch4_ledger_insert.py
"""
from __future__ import annotations

import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

import texture_import

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "art/environment/scene_props/ch4_ledger"
FONT = ROOT / "assets_src/fonts/IBMPlexMono-Medium.ttf"
W, H = 1280, 720
DESK = (42, 28, 18)
PAPER = (230, 220, 192)
RULE = (178, 166, 138)
INK = (38, 36, 44)
CLOTH = (30, 44, 38)

# (batch row, recipient, anchor, wear %); None anchor = blacked out
ROWS_LEFT = [("17-01", "R-2231", "A-1904", 38), ("17-02", "R-2240", "A-1131", 44), ("17-03", "R-2244", "A-2207", 29),
             ("17-04", "R-2252", "A-0876", 51), ("17-05", "R-2260", "A-1904", 63), ("17-06", "R-2263", "A-3012", 35),
             ("17-07", "R-2271", "A-0451", 47), ("17-08", "R-2279", "A-2207", 56)]
ROWS_RIGHT = [("17-09", "R-2282", "A-1720", 41), ("17-10", "R-2288", "A-0876", 33), ("17-11", "R-2291", "A-3390", 58),
              ("17-12", "R-2295", "A-1131", 49), ("17-13", "R-0417", None, 91), ("17-14", "R-2302", "A-2915", 37),
              ("17-15", "R-2306", "A-0451", 52)]
RIN_ROW = 4   # index in ROWS_RIGHT


def _desk() -> Image.Image:
    image = Image.new("RGB", (W, H), DESK)
    draw = ImageDraw.Draw(image)
    rng = random.Random(17)
    for _ in range(260):   # wood grain
        y = rng.randrange(H)
        shade = rng.randint(-8, 8)
        draw.line([(0, y), (W, y + rng.randint(-6, 6))], fill=tuple(max(0, c + shade) for c in DESK), width=rng.randint(1, 3))
    return image


def _shadow(image: Image.Image, box: tuple[int, int, int, int]) -> None:
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).rectangle((box[0] + 10, box[1] + 14, box[2] + 10, box[3] + 14), fill=150)
    image.paste((10, 6, 4), mask=mask.filter(ImageFilter.GaussianBlur(14)))


def cover() -> Image.Image:
    image = _desk()
    box = (330, 70, 950, 650)
    _shadow(image, box)
    draw = ImageDraw.Draw(image)
    draw.rectangle(box, fill=CLOTH)
    draw.rectangle((box[0], box[1], box[0] + 46, box[3]), fill=(22, 32, 28))          # spine
    rng = random.Random(3)
    for _ in range(900):   # worn cloth speckle
        x, y = rng.randrange(box[0], box[2]), rng.randrange(box[1], box[3])
        draw.point((x, y), fill=(44, 60, 52))
    for tip, a, b in (((box[2], box[1]), (box[2] - 34, box[1]), (box[2], box[1] + 34)),
                      ((box[2], box[3]), (box[2] - 34, box[3]), (box[2], box[3] - 34))):
        draw.polygon((tip, a, b), fill=(66, 70, 60))                                    # rubbed corners
    label = (530, 220, 790, 380)
    draw.rectangle(label, fill=PAPER, outline=(150, 138, 110), width=3)
    big = ImageFont.truetype(str(FONT), 96)
    small = ImageFont.truetype(str(FONT), 26)
    draw.text(((label[0] + label[2]) / 2, 290), "17", font=big, fill=INK, anchor="mm")
    draw.line((label[0] + 30, 340, label[2] - 30, 340), fill=RULE, width=2)
    draw.text(((label[0] + label[2]) / 2, 360), "17 / 01-15", font=small, fill=(90, 84, 80), anchor="mm")
    ring = Image.new("L", (W, H), 0)   # dried coffee ring
    ImageDraw.Draw(ring).ellipse((760, 470, 900, 610), outline=60, width=7)
    image.paste((70, 52, 36), mask=ring.filter(ImageFilter.GaussianBlur(2)))
    return image


def _page_rows(draw: ImageDraw.ImageDraw, left: int, rows, font) -> list[tuple[int, int]]:
    top, step = 120, 62
    columns = (left + 30, left + 150, left + 290, left + 440)
    draw.line((left + 20, top - 24, left + 520, top - 24), fill=INK, width=3)
    for x in (left + 135, left + 275, left + 425):
        draw.line((x, top - 40, x, top + step * len(rows) + 10), fill=RULE, width=2)
    places = []
    for index, (batch, recipient, anchor, wear) in enumerate(rows):
        y = top + index * step
        draw.line((left + 20, y + 36, left + 520, y + 36), fill=RULE, width=2)
        draw.text((columns[0], y), batch, font=font, fill=INK)
        draw.text((columns[1], y), recipient, font=font, fill=INK)
        draw.text((columns[2], y), anchor or "A-0000", font=font, fill=INK)
        draw.text((columns[3], y), f"{wear}%", font=font, fill=INK)
        places.append((columns[2], y))
    return places


def page() -> Image.Image:
    image = _desk()
    box = (60, 40, 1220, 680)
    _shadow(image, box)
    draw = ImageDraw.Draw(image)
    draw.rectangle(box, fill=(26, 26, 30))
    draw.rectangle((74, 52, 634, 668), fill=PAPER)
    draw.rectangle((646, 52, 1206, 668), fill=PAPER)
    draw.line((640, 52, 640, 668), fill=(120, 108, 84), width=4)
    font = ImageFont.truetype(str(FONT), 30)
    _page_rows(draw, 74, ROWS_LEFT, font)
    places = _page_rows(draw, 646, ROWS_RIGHT, font)
    # 塗黑：麥克筆來回塗了幾道，邊緣不齊
    x, y = places[RIN_ROW]
    rng = random.Random(91)
    for stroke in range(7):
        y0 = y - 4 + stroke * 6
        draw.line((x - 12 + rng.randint(-4, 4), y0, x + 128 + rng.randint(-6, 6), y0 + rng.randint(-3, 3)), fill=(14, 13, 16), width=9)
    # gutter shade
    shade = Image.new("L", (W, H), 0)
    ImageDraw.Draw(shade).rectangle((600, 52, 680, 668), fill=90)
    image.paste((120, 104, 78), mask=shade.filter(ImageFilter.GaussianBlur(22)))
    return image


def main() -> int:
    if not FONT.exists():
        print(f"missing font {FONT.relative_to(ROOT).as_posix()}", file=sys.stderr)
        return 1
    OUT.mkdir(parents=True, exist_ok=True)
    cover().save(OUT / "ch4_ledger__cover.png")
    page().save(OUT / "ch4_ledger__page.png")
    print(f"wrote {OUT.relative_to(ROOT).as_posix()}/ch4_ledger__cover.png and ch4_ledger__page.png")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
