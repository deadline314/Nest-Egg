"""Draw the close-up of the memory redemption appendix for CH5-2 (ST-71): the page Old K leaves on the basement table.

1280x720, the page seen from above on the dark table under the hanging lamp, like the chapter four ledger close-up.
Paper grain, worn edges and the lamp come from insert_paper.py (the chapter four counter note's treatment), graded
into the basement's warm dark: the lamp hangs to the upper left, so the anchor column sits toward the dim side.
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

from PIL import Image, ImageDraw, ImageFont

import texture_import
from insert_paper import H, W, drop_shadow, lamp, wood, worn

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "art/environment/scene_props/ch5_appendix"
FONT = ROOT / "assets_src/fonts/IBMPlexMono-Medium.ttf"
TABLE = (68, 48, 30)                  # 遊戲的調色會把很暗的綠、藍壓到 0：桌面太暗時燈光的漸層會斷成一道斜線
PAPER = (224, 210, 178)                # 舊的影印紙，偏暖
RULE = (170, 160, 134)
INK = (36, 34, 42)
FAINT = (120, 112, 98)
PAGE = (250, 40, 1030, 700)
COLUMNS = ((300, 620), (660, 980))    # recipient, anchor (x0, x1 on the page)
COLUMN_TOP = 400                       # 欄位放高一點：鏡頭停在錨點欄時，簽名線要在對話框上面、畫面又不推出圖外
ANCHOR_FOCUS = (820, 495)              # the empty anchor column, for the camera (texture pixels)
TILT = -1.2                            # 放在桌上有點歪（度）
BASEMENT_LAMP = dict(center=(400, -160), color=(255, 204, 146), ambient=(112, 88, 66), reach=1650, floor=150)


def lay_on_table(sheet: Image.Image, box: tuple[int, int, int, int], seed: int, tilt: float, light: dict) -> Image.Image:
    """紙面（整張畫面大小，內容已經畫在 box 裡）→ 紙纖維與舊紙邊 → 轉歪一點放到桌上、底下一層影子 → 整張受燈光。"""
    sheet = worn(sheet, box, seed)
    shape = Image.new("L", (W, H), 0)
    ImageDraw.Draw(shape).rectangle(box, fill=255)
    center = ((box[0] + box[2]) / 2, (box[1] + box[3]) / 2)
    sheet = sheet.rotate(tilt, resample=Image.BICUBIC, center=center)
    shape = shape.rotate(tilt, resample=Image.BICUBIC, center=center)
    table = wood(TABLE, seed, (-7, 7))
    drop_shadow(table, shape)
    table.paste(sheet, (0, 0), shape)
    return lamp(table, **light)


def _staple(draw: ImageDraw.ImageDraw, x: int, y: int) -> None:
    """左上角的釘書針（2 / 2 是釘在一起的第二頁）：一道亮邊、一道暗邊。"""
    draw.line((x, y, x + 46, y - 10), fill=(120, 116, 110), width=5)
    draw.line((x, y - 3, x + 46, y - 13), fill=(214, 210, 200), width=2)


def _label(draw: ImageDraw.ImageDraw, at, text: str, font, fill, far: bool, anchor: str = "la") -> None:
    """Small print. From across the room it would blur into broken characters, so there it is a plain stroke."""
    if not far:
        draw.text(at, text, font=font, fill=fill, anchor=anchor)
        return
    x0, y0, x1, y1 = draw.textbbox(at, text, font=font, anchor=anchor)
    draw.line((x0, (y0 + y1) / 2, x1, (y0 + y1) / 2), fill=fill, width=max(6, (y1 - y0) // 3))


def _column(draw: ImageDraw.ImageDraw, x0: int, x1: int, code: str | None, small, mid, far: bool) -> None:
    """One consent column: a ruled box, the printed party code (or a blank field) and an empty signature line."""
    draw.rectangle((x0, COLUMN_TOP, x1, COLUMN_TOP + 190), outline=RULE, width=3)
    draw.line((x0, COLUMN_TOP + 56, x1, COLUMN_TOP + 56), fill=RULE, width=2)
    if code:
        _label(draw, (x0 + 24, COLUMN_TOP + 14), code, mid, INK, far)
    else:
        _label(draw, (x0 + 24, COLUMN_TOP + 14), "A-", mid, INK, far)
        draw.line((x0 + 76, COLUMN_TOP + 44, x0 + 220, COLUMN_TOP + 44), fill=FAINT, width=2)   # the code was never filled in
    draw.line((x0 + 24, COLUMN_TOP + 150, x1 - 24, COLUMN_TOP + 150), fill=INK, width=2)        # signature line, empty
    _label(draw, (x0 + 24, COLUMN_TOP + 158), "x", small, FAINT, far)
    draw.rectangle((x1 - 70, COLUMN_TOP + 74, x1 - 24, COLUMN_TOP + 120), outline=RULE, width=2)    # date box, empty


SHEET_WIDTH = 156


def _printed(far: bool = False) -> Image.Image:
    sheet = Image.new("RGB", (W, H), PAPER)
    draw = ImageDraw.Draw(sheet)
    small = ImageFont.truetype(str(FONT), 22)
    mid = ImageFont.truetype(str(FONT), 34)
    big = ImageFont.truetype(str(FONT), 132)
    # header: form code and a ruled band, like the factory ledger
    _label(draw, (300, 78), "SQ-07 / R", mid, INK, far)
    _label(draw, (980, 84), "2 / 2", small, FAINT, far, anchor="ra")
    draw.line((290, 132, 990, 132), fill=INK, width=3)
    for y in (164, 192, 220):   # the clause lines above, too small to read at this distance
        rng = random.Random(y)
        x = 300
        while x < 960:
            length = rng.randint(28, 110)
            draw.line((x, y, min(x + length, 980), y), fill=(150, 142, 120), width=6)
            x += length + rng.randint(10, 22)
    # the fee
    _label(draw, (640, 298), "480,000", big, INK, far, anchor="mm")   # kept for the close-up: the wide shots must not give it away
    draw.line((330, 374, 950, 374), fill=RULE, width=2)
    _column(draw, *COLUMNS[0], "R-0417", small, mid, far)
    _column(draw, *COLUMNS[1], None, small, mid, far)
    _staple(draw, PAGE[0] + 22, PAGE[1] + 30)
    return sheet


def page() -> Image.Image:
    return lay_on_table(_printed(), PAGE, 480, TILT, BASEMENT_LAMP)


def sheet_on_ledger() -> Image.Image:
    """The same page seen from across the room: clipped over the open ledger on the basement desk."""
    sheet = _printed(far=True).crop(PAGE)
    ImageDraw.Draw(sheet).rectangle((0, 0, sheet.width - 1, sheet.height - 1), outline=INK, width=8)
    return sheet.resize((SHEET_WIDTH, round(sheet.height * SHEET_WIDTH / sheet.width)), Image.LANCZOS)


def main() -> int:
    if not FONT.exists():
        print(f"missing font {FONT.relative_to(ROOT).as_posix()}", file=sys.stderr)
        return 1
    OUT.mkdir(parents=True, exist_ok=True)
    page().save(OUT / "ch5_appendix__page.png")
    sheet = sheet_on_ledger()
    sheet.save(OUT / "ch5_appendix__sheet.png")
    Image.new("RGB", sheet.size, (128, 128, 255)).save(OUT / "ch5_appendix__sheet_n.png")
    print(f"wrote {OUT.relative_to(ROOT).as_posix()}/ch5_appendix__page.png and ch5_appendix__sheet.png")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
