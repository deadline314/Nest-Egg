"""Draw the papers Rin finds at home in chapters five and six (ST-78, ST-79).

Close-ups (1280x720, same paper, wood and lamp as the other inserts) carry no words: Old K's lines and the print of the
notice are written by the game on top (stage layer "writing"), so they follow the chosen language.
  ch6_home__notebook     Old K's cheap lined notebook lying open under the counter lamp
  ch6_home__notice       the inspection notice: folded in three, one corner wet from the doorstep
Things in the level (about eight pixels to a world pixel), also without words:
  pawnshop_front__open_notebook   the same notebook on the counter, seen almost edge-on
  pawnshop_front__door_notice     the folded notice pushed in under the front door
  basement_door__seal_strips      two paper seals across the gap of the basement door

Usage: python tools/assets/build_ch6_home_papers.py
"""
from __future__ import annotations

import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

import texture_import
from insert_paper import H, W, drop_shadow, lamp, wood, worn

ROOT = Path(__file__).resolve().parents[2]
PROPS = ROOT / "art/environment/scene_props"
WOOD = (46, 30, 20)
LINED = (222, 206, 164)       # 便宜的橫線簿，用久了發黃
RULE = (150, 158, 160)
COVER = (44, 52, 46)
PRINT = (226, 224, 214)       # 公司的白紙
INK = (44, 48, 56)
BAND = (58, 92, 106)          # 天穹公文的灰藍
LAMP = dict(center=(420, -100), color=(255, 218, 164), ambient=(108, 92, 82), reach=1350, floor=150)
BOOK = (150, 40, 1130, 690)
SPINE = 640
NOTICE = (330, 104, 950, 616)   # 上下各留一段給電影黑邊


def notebook() -> Image.Image:
    sheet = Image.new("RGB", (W, H), LINED)
    draw = ImageDraw.Draw(sheet)
    for y in range(120, BOOK[3] - 20, 62):
        draw.line((BOOK[0] + 26, y, SPINE - 24, y), fill=RULE, width=2)
        draw.line((SPINE + 24, y, BOOK[2] - 26, y), fill=RULE, width=2)
    sheet = worn(sheet, BOOK, 21, inset=20)
    # 書溝：兩頁往中間彎下去
    gutter = Image.new("L", (W, H), 0)
    ImageDraw.Draw(gutter).rectangle((SPINE - 16, BOOK[1], SPINE + 16, BOOK[3]), fill=170)
    sheet = Image.composite(Image.new("RGB", (W, H), (92, 76, 54)), sheet, gutter.filter(ImageFilter.GaussianBlur(16)))
    ImageDraw.Draw(sheet).line((SPINE, BOOK[1], SPINE, BOOK[3]), fill=(70, 56, 40), width=3)
    desk = wood(WOOD, 14)
    cover = Image.new("L", (W, H), 0)
    ImageDraw.Draw(cover).rounded_rectangle((BOOK[0] - 14, BOOK[1] - 10, BOOK[2] + 14, BOOK[3] + 14), 10, fill=255)
    shape = Image.new("L", (W, H), 0)
    ImageDraw.Draw(shape).rounded_rectangle(BOOK, 6, fill=255)
    cover, shape, sheet = (im.rotate(-1.4, resample=Image.BICUBIC) for im in (cover, shape, sheet))
    drop_shadow(desk, cover)
    desk.paste(COVER, (0, 0), cover)
    desk.paste(sheet, (0, 0), shape)
    return lamp(desk, **LAMP)


def notice() -> Image.Image:
    sheet = Image.new("RGB", (W, H), PRINT)
    draw = ImageDraw.Draw(sheet)
    x0, y0, x1, y1 = NOTICE
    draw.rectangle((x0, y0, x1, y0 + 16), fill=BAND)
    draw.line((x0 + 50, y0 + 88, x1 - 50, y0 + 88), fill=INK, width=3)
    draw.line((x0 + 50, y1 - 62, x1 - 50, y1 - 62), fill=(150, 152, 150), width=2)
    sheet = worn(sheet, NOTICE, 33)
    # 折成三折塞進門縫：每道折痕一邊亮、一邊暗
    folds = Image.new("L", (W, H), 0)
    pen = ImageDraw.Draw(folds)
    for i in (1, 2):
        y = y0 + (y1 - y0) * i // 3
        pen.line((x0, y + 5, x1, y + 5), fill=90, width=10)
        ImageDraw.Draw(sheet).line((x0, y, x1, y), fill=(244, 242, 234), width=3)
    sheet = Image.composite(Image.new("RGB", (W, H), (150, 144, 130)), sheet, folds.filter(ImageFilter.GaussianBlur(5)))
    # 門口的積水沾濕了一角
    wet = Image.new("L", (W, H), 0)
    ImageDraw.Draw(wet).polygon(((x0, y1 - 150), (x0 + 60, y1 - 118), (x0 + 128, y1 - 52), (x0 + 170, y1), (x0, y1)), fill=110)
    sheet = Image.composite(Image.new("RGB", (W, H), (128, 122, 108)), sheet, wet.filter(ImageFilter.GaussianBlur(7)))
    shape = Image.new("L", (W, H), 0)
    ImageDraw.Draw(shape).rectangle(NOTICE, fill=255)
    sheet, shape = (im.rotate(1.2, resample=Image.BICUBIC) for im in (sheet, shape))
    floor = wood((40, 34, 30), 41)
    drop_shadow(floor, shape)
    floor.paste(sheet, (0, 0), shape)
    return lamp(floor, **LAMP)


def _down(image: Image.Image, size: tuple[int, int]) -> Image.Image:
    return image.resize(size, Image.LANCZOS)


def open_notebook() -> Image.Image:
    """櫃面上攤開的筆記本：幾乎從側面看，兩頁微微拱起，中間一條書溝；紙上只有很淡的線。"""
    image = Image.new("RGBA", (448, 176), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw.polygon(((8, 160), (64, 40), (384, 40), (440, 160)), fill=(38, 46, 40, 255))
    left = ((24, 146), (76, 30), (150, 18), (222, 40), (222, 156), (120, 134))
    right = ((226, 156), (226, 40), (298, 18), (372, 30), (424, 146), (328, 134))
    draw.polygon(left, fill=(206, 188, 146, 255))
    draw.polygon(right, fill=(226, 208, 162, 255))
    for i in range(5):
        y = 52 + i * 18
        slant = 11 * i
        draw.line((92 - slant, y, 206, y + 10), fill=(140, 132, 112, 255), width=4)
        if i < 2:   # 右頁只寫了開頭
            draw.line((244, y + 10, 356 + slant, y), fill=(112, 110, 112, 255), width=4)
    draw.line((224, 38, 224, 158), fill=(84, 68, 48, 255), width=6)
    return _down(image, (112, 44))


def door_notice() -> Image.Image:
    """從門縫塞進來、折成三折的白紙：下折貼地，上折彈起來，從旁邊看得到裡面。"""
    image = Image.new("RGBA", (384, 192), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw.polygon(((12, 186), (52, 140), (344, 140), (372, 186)), fill=(168, 166, 156, 255))      # 貼地的下折
    draw.polygon(((52, 140), (344, 140), (366, 176), (24, 176)), fill=(206, 204, 192, 255))
    draw.polygon(((52, 140), (84, 34), (352, 22), (344, 140)), fill=(234, 232, 222, 255))        # 彈起來的上折
    draw.line((84, 40, 350, 28), fill=(58, 92, 106, 255), width=14)
    draw.line((52, 140, 344, 140), fill=(150, 146, 134, 255), width=5)
    for y, right in ((76, 300), (102, 318)):
        draw.line((92 - (y - 34) * 3 // 10, y, right, y - 5), fill=(176, 172, 160, 255), width=6)
    return _down(image, (96, 48))


def seal_strips() -> Image.Image:
    """兩條封條交叉貼在門縫上：米白紙、灰藍邊線，撕過的紙頭；沒有字。"""
    size = (1008, 560)
    image = Image.new("RGBA", size, (0, 0, 0, 0))
    rng = random.Random(79)
    for angle, offset in ((-14, (0, -46)), (11, (0, 52))):
        strip = Image.new("RGBA", size, (0, 0, 0, 0))
        draw = ImageDraw.Draw(strip)
        top, bottom, left, right = 226, 334, 40, 968
        teeth = 9
        edge = [(left + rng.randint(0, 22), top + (bottom - top) * i // teeth) for i in range(teeth + 1)]
        edge += [(right - rng.randint(0, 22), bottom - (bottom - top) * i // teeth) for i in range(teeth + 1)]
        draw.polygon(edge, fill=(214, 206, 184, 255))
        for y in (top + 14, bottom - 14):
            draw.line((left + 26, y, right - 26, y), fill=(70, 98, 110, 255), width=9)
        draw.ellipse((468, 244, 540, 316), outline=(150, 62, 54, 255), width=9)   # 騎縫的圓印，只有圈
        draw.line((486, 280, 522, 280), fill=(150, 62, 54, 255), width=8)
        strip = strip.rotate(angle, resample=Image.BICUBIC, translate=offset)
        shade = Image.new("RGBA", size, (10, 12, 18, 0))
        shade.putalpha(strip.getchannel("A").filter(ImageFilter.GaussianBlur(8)).point(lambda v: v * 120 // 255))
        image.alpha_composite(shade.transform(size, Image.AFFINE, (1, 0, -6, 0, 1, -10)))
        image.alpha_composite(strip)
    return _down(image, (252, 140))


def main() -> int:
    out = PROPS / "ch6_home"
    out.mkdir(parents=True, exist_ok=True)
    notebook().save(out / "ch6_home__notebook.png")
    notice().save(out / "ch6_home__notice.png")
    for path, image in (("pawnshop_front/pawnshop_front__open_notebook", open_notebook()),
                        ("pawnshop_front/pawnshop_front__door_notice", door_notice()),
                        ("basement_door/basement_door__seal_strips", seal_strips())):
        image.save(PROPS / f"{path}.png")
        Image.new("RGB", image.size, (128, 128, 255)).save(PROPS / f"{path}_n.png")   # 平的紙面
    print("wrote the chapter six papers")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
