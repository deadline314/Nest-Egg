"""Draw the close-up of the three shelf tags for CH5-1 (ST-71): what Rin sees after turning them over.

1280x720, the same three tags as the shelf props (tools/assets/build_ch5_shelf_tags.py), hanging side by side from the
shelf edge by their strings, seen close. The first two carry Old K's blue ballpoint handwriting on the printed grid,
the item names of two tags the level has her match later (懷錶, 雨衣) and a date, in the same hand as his counter note
in chapter four; the third has only the printed grid. No hand in the frame: a defocused silhouette read as a smudge,
and the cut back to her face shows her letting go of the third tag. The
handwriting stays in Chinese like the note (it is his writing; the scene does not read it). Paper and lamp come from
insert_paper.py, lit by the counter lamp to the upper left.

Usage: python tools/assets/build_ch5_tags_insert.py
"""
from __future__ import annotations

import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

import texture_import
from build_ch5_shelf_tags import PAPER as TAG_PAPER
from insert_paper import H, W, drop_shadow, handwrite, lamp, worn

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "art/environment/scene_props/ch5_shop"
FONT = ROOT / "assets_src/fonts/NestEggSansTC-Regular.ttf"
INK = (40, 50, 118)                 # 同第四章便條的藍色原子筆
GRID = (150, 140, 118)
STRING = (150, 128, 96)
SHELF = (34, 22, 14)
RAIL_Y = (40, 100)                  # 架緣（木條）
TAG_W, TAG_H, NOTCH = 250, 400, 40
HOLE_DY = 70
GRID_DY = (170, 240, 310)
# (中心 x, 上緣 y, 轉的角度, 字) ；第三張剛被她翻過來，轉得多一點、也提高一點
TAGS = ((330, 214, -2.2, ("懷錶", "3/12")), (640, 222, 1.6, ("雨衣", "5/04")), (950, 196, -4.0, None))
BLANK_FOCUS = (950, 420)            # 空白的那張，給鏡頭（貼圖像素）
SHOP_LAMP = dict(center=(430, -180), color=(255, 208, 150), ambient=(96, 78, 62), reach=1500, floor=132)


def _shelf() -> Image.Image:
    """貨架裡面：暗的木背板、後面幾樣東西失焦成模糊的暗塊；上面一條架緣木條，上緣受光。"""
    image = Image.new("RGB", (W, H), SHELF)
    draw = ImageDraw.Draw(image)
    rng = random.Random(51)
    for _ in range(14):
        x, y = rng.randrange(-60, W), rng.randrange(120, H)
        w, h = rng.randint(80, 220), rng.randint(120, 300)
        tone = rng.randint(-8, 14)
        draw.rounded_rectangle((x, y, x + w, y + h), radius=30, fill=tuple(max(0, c + tone) for c in SHELF))
    image = image.filter(ImageFilter.GaussianBlur(28))
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, RAIL_Y[0], W, RAIL_Y[1]), fill=(58, 38, 24))
    draw.line((0, RAIL_Y[0] + 2, W, RAIL_Y[0] + 2), fill=(120, 86, 54), width=4)
    draw.rectangle((0, RAIL_Y[1], W, RAIL_Y[1] + 18), fill=(20, 13, 8))   # 架緣下面的陰影
    return image.filter(ImageFilter.GaussianBlur(1.2))


def _outline(cx: int, top: int) -> list[tuple[int, int]]:
    x0, x1, y1 = cx - TAG_W // 2, cx + TAG_W // 2, top + TAG_H
    return [(x0 + NOTCH, top), (x1 - NOTCH, top), (x1, top + NOTCH), (x1, y1), (x0, y1), (x0, top + NOTCH)]


def _tag(cx: int, top: int, words: tuple[str, str] | None, seed: int) -> tuple[Image.Image, Image.Image]:
    """一張標籤的紙面與形狀（整張畫面大小，還沒轉）：印好的格線、他的字（第三張沒有）、紙纖維、穿繩的孔。"""
    sheet = Image.new("RGB", (W, H), TAG_PAPER[:3])
    draw = ImageDraw.Draw(sheet)
    for dy in GRID_DY:
        draw.line((cx - TAG_W // 2 + 24, top + dy, cx + TAG_W // 2 - 24, top + dy), fill=GRID, width=3)
    if words:
        name, date = words
        handwrite(sheet, name, ImageFont.truetype(str(FONT), 72), INK, (cx - 70, top + 124), 72, 0.08, 0.8, seed)
        handwrite(sheet, date, ImageFont.truetype(str(FONT), 52), INK, (cx - 52, top + 200), 52, 0.05, 0.4, seed + 1)
    box = (cx - TAG_W // 2, top, cx + TAG_W // 2, top + TAG_H)
    sheet = worn(sheet, box, seed, inset=18)
    shape = Image.new("L", (W, H), 0)
    ImageDraw.Draw(shape).polygon(_outline(cx, top), fill=255)
    hole = (cx, top + HOLE_DY)
    ImageDraw.Draw(shape).ellipse((hole[0] - 11, hole[1] - 11, hole[0] + 11, hole[1] + 11), fill=0)
    ImageDraw.Draw(sheet).ellipse((hole[0] - 15, hole[1] - 15, hole[0] + 15, hole[1] + 15), outline=(186, 172, 140), width=5)
    return sheet, shape


def build() -> Image.Image:
    image = _shelf()
    holes = []
    for index, (cx, top, tilt, words) in enumerate(TAGS):
        sheet, shape = _tag(cx, top, words, 417 + index * 7)
        hole = (cx, top + HOLE_DY)
        sheet = sheet.rotate(tilt, resample=Image.BICUBIC, center=hole)
        shape = shape.rotate(tilt, resample=Image.BICUBIC, center=hole)
        drop_shadow(image, shape, offset=(16, 24), strength=170, blur=22)
        image.paste(sheet, (0, 0), shape)
        holes.append(hole)
    draw = ImageDraw.Draw(image)
    for cx, cy in holes:   # 細繩從孔穿過，兩股往上綁在架緣
        for side in (-1, 1):
            draw.line([(cx, cy - 8), (cx + side * 10, (cy + RAIL_Y[1]) // 2), (cx + side * 4, RAIL_Y[1] - 6)],
                      fill=STRING, width=4, joint="curve")
    return lamp(image, **SHOP_LAMP)


def main() -> int:
    if not FONT.exists():
        print(f"missing font {FONT.relative_to(ROOT).as_posix()}", file=sys.stderr)
        return 1
    OUT.mkdir(parents=True, exist_ok=True)
    target = OUT / "ch5_shop__tags_close.png"
    build().save(target)
    print(f"wrote {target.relative_to(ROOT).as_posix()}")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
