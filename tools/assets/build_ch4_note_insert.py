"""Draw the close-up of Old K's counter note for CH4-1 (ST-70) and the open waterproof sleeve on the counter.

The note is a worn, lamp-lit yellow note on the counter (folded once, a coin tray pressed a ring into it, one corner lifting) (a small copy of the close-up is the counter prop), seen from above at 1280x720 like
the other inserts. Old K wrote the same question twice in blue ballpoint; the second time the line drifts, the strokes
shake and one character is gone over twice. The first image has only the first line, the second has both, so the
scene can fade from one to the other as Rin reads down. The text stays in Chinese (it is his handwriting); the scene
does not read it aloud, Rin only names whose writing it is.

Usage: python tools/assets/build_ch4_note_insert.py
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

import texture_import
from insert_paper import handwrite, lamp, wood, worn
from qwen_matte import normal_map

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "art/environment/scene_props/ch4_note"
FONT = ROOT / "assets_src/fonts/NestEggSansTC-Regular.ttf"
W, H = 1280, 720
TEXT = "今天下雨，帶傘了嗎？"
INK = (40, 50, 118)           # 藍色原子筆，舊了有點灰
NOTE = (232, 210, 142)        # 便條紙：被店裡的燈照著的舊黃，不是新便利貼的亮黃
NOTE_GLUE = (220, 196, 128)
WOOD = (46, 30, 20)
LAMP = (255, 214, 160)        # 櫃台燈（左上）
TILT = 2.6                    # 便條擺得有點歪（度）


NOTE_BOX = (290, 60, 990, 660)
CURL = 86   # 右下角捲起來的大小


def _sheet() -> tuple[Image.Image, Image.Image]:
    """平放的便條（還沒轉歪）：紙面、黏膠條、紙纖維、邊緣稍暗；回傳畫面與紙的形狀（右下角捲起）。"""
    box = NOTE_BOX
    sheet = Image.new("RGB", (W, H), NOTE)
    ImageDraw.Draw(sheet).rectangle((box[0], box[1], box[2], box[1] + 64), fill=NOTE_GLUE)
    sheet = worn(sheet, box, 11)
    shape = Image.new("L", (W, H), 0)
    ImageDraw.Draw(shape).polygon((box[:2], (box[2], box[1]), (box[2], box[3] - CURL), (box[2] - CURL, box[3]), (box[0], box[3])), fill=255)
    return sheet, shape


def _curl(sheet: Image.Image, shape: Image.Image) -> None:
    """捲起的角：背面朝上，靠折線那邊亮、尖端暗一點，折線一道暗邊；形狀加進紙裡。"""
    box = NOTE_BOX
    fold_a, fold_b, tip = (box[2] - CURL, box[3]), (box[2], box[3] - CURL), (box[2] - CURL + 18, box[3] - CURL + 18)
    back = Image.new("RGB", (W, H), (238, 222, 172))
    shade = Image.new("L", (W, H), 0)
    ImageDraw.Draw(shade).line((fold_a, fold_b), fill=255, width=40)
    back = Image.composite(back, Image.new("RGB", (W, H), (196, 178, 128)), shade.filter(ImageFilter.GaussianBlur(24)))
    corner = Image.new("L", (W, H), 0)
    ImageDraw.Draw(corner).polygon((fold_a, fold_b, tip), fill=255)
    sheet.paste(back, (0, 0), corner)
    shape.paste(255, (0, 0), corner)
    ImageDraw.Draw(sheet).line((fold_a, fold_b), fill=(150, 126, 80), width=2)


def _place(desk: Image.Image, sheet: Image.Image, shape: Image.Image) -> Image.Image:
    """把便條轉歪一點放到桌上，底下一層柔和的影子（捲起的角下面影子比較深、比較遠）。"""
    center = ((NOTE_BOX[0] + NOTE_BOX[2]) / 2, (NOTE_BOX[1] + NOTE_BOX[3]) / 2)
    sheet = sheet.rotate(TILT, resample=Image.BICUBIC, center=center)
    shape = shape.rotate(TILT, resample=Image.BICUBIC, center=center)
    shadow = Image.new("L", (W, H), 0)
    shadow.paste(shape.point(lambda v: v * 150 // 255), (12, 16))
    lift = Image.new("L", (W, H), 0)
    ImageDraw.Draw(lift).ellipse((NOTE_BOX[2] - 120, NOTE_BOX[3] - 110, NOTE_BOX[2] + 30, NOTE_BOX[3] + 40), fill=90)
    shadow = Image.composite(Image.new("L", (W, H), 255), shadow, lift.filter(ImageFilter.GaussianBlur(20)).point(lambda v: v // 3))
    desk.paste((12, 7, 4), mask=shadow.filter(ImageFilter.GaussianBlur(18)))
    desk.paste(sheet, (0, 0), shape)
    return shape


def _wear(image: Image.Image) -> None:
    """寫完字之後才有的痕跡：對摺過一次的折痕、被零錢盤壓出來的圓印。墨水也跟著受影響。"""
    box = NOTE_BOX
    draw = ImageDraw.Draw(image, "RGBA")
    y = box[1] + 352   # 橫向的折痕（兩行字中間偏下），暗線下面跟一道亮線
    draw.line((box[0], y, box[2], y + 6), fill=(90, 70, 40, 80), width=3)
    draw.line((box[0], y + 3, box[2], y + 9), fill=(255, 246, 214, 70), width=2)
    cx, cy, r = box[2] - 150, box[1] + 120, 74   # 圓印：上緣受光的那一側亮、下緣暗
    draw.arc((cx - r, cy - r, cx + r, cy + r), 200, 340, fill=(255, 244, 210, 80), width=3)
    draw.arc((cx - r, cy - r, cx + r, cy + r), 20, 160, fill=(96, 74, 40, 80), width=3)
    draw.arc((cx - r + 6, cy - r + 6, cx + r - 6, cy + r - 6), 0, 360, fill=(120, 96, 56, 30), width=2)


def _write(image: Image.Image, origin: tuple[float, float], size: int, shake: float, drift: float, seed: int,
           retrace: int = -1) -> None:
    handwrite(image, TEXT, ImageFont.truetype(str(FONT), size), INK, origin, size, shake, drift, seed, retrace)


def build() -> tuple[Image.Image, Image.Image, Image.Image]:
    """回傳只有第一行、兩行都有的特寫，和便條本身的形狀（櫃台上那張小圖用）。"""
    sheet, shape = _sheet()
    _write(sheet, (340, 200), 64, shake=0.05, drift=0.6, seed=1)
    first_sheet = sheet.copy()
    _write(sheet, (352, 400), 66, shake=0.7, drift=4.0, seed=7, retrace=6)
    images = []
    for page in (first_sheet, sheet):
        _wear(page)
        page_shape = shape.copy()
        _curl(page, page_shape)
        desk = wood(WOOD, 4)
        placed = _place(desk, page, page_shape)
        images.append(lamp(desk, color=LAMP))
    return images[0], images[1], placed


def sleeve() -> Image.Image:
    """打開的透明防水袋，裡面有幾張紙；袋口的藍色夾鏈還沒壓上。"""
    image = Image.new("RGBA", (180, 120), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    for offset, tone in ((10, 226), (5, 238), (0, 248)):
        draw.rectangle((26 + offset, 30 - offset // 2, 150 + offset // 2, 112), fill=(tone, tone, tone - 10, 255))
    for y in range(44, 106, 9):
        draw.line((40, y, 128, y), fill=(140, 140, 152, 255), width=2)
    plastic = Image.new("RGBA", image.size, (0, 0, 0, 0))
    film = ImageDraw.Draw(plastic)
    film.rectangle((14, 22, 166, 116), fill=(200, 226, 236, 60), outline=(220, 240, 248, 210), width=3)
    film.line((14, 22, 166, 22), fill=(60, 120, 210, 255), width=5)
    film.line((24, 34, 44, 100), fill=(255, 255, 255, 110), width=4)
    return Image.alpha_composite(image, plastic)


def main() -> int:
    if not FONT.exists():
        print(f"missing font {FONT.relative_to(ROOT).as_posix()}", file=sys.stderr)
        return 1
    OUT.mkdir(parents=True, exist_ok=True)
    first, full, shape = build()
    first.save(OUT / "ch4_note__close_first.png")
    full.save(OUT / "ch4_note__close_full.png")
    sleeve().save(OUT / "ch4_note__sleeve.png")
    # 櫃台上那張：同一張便條縮小（舞台上只有幾個像素寬，字看不清楚，讀字交給特寫）
    counter = full.convert("RGBA")
    counter.putalpha(shape)
    counter = counter.crop(NOTE_BOX).resize((140, 120), Image.LANCZOS)
    counter.save(OUT / "ch4_note__counter.png")
    normal = normal_map(np.asarray(counter, np.float32) / 255)   # 關卡裡也擺這張，要吃得到燈光
    Image.fromarray((normal * 255 + 0.5).clip(0, 255).astype(np.uint8)).save(OUT / "ch4_note__counter_n.png")
    print(f"wrote 4 images to {OUT.relative_to(ROOT).as_posix()}")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
