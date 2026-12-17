"""Draw the close-up of Old K's counter note for CH4-1 (ST-70) and the open waterproof sleeve on the counter.

The note is a worn, lamp-lit yellow note on the counter (folded once, a coin tray pressed a ring into it, one corner lifting) (a small copy of the close-up is the counter prop), seen from above at 1280x720 like
the other inserts. Old K wrote the same question twice in blue ballpoint; the second time the line drifts, the strokes
shake and one character is gone over twice. The first image has only the first line, the second has both, so the
scene can fade from one to the other as Rin reads down. The text stays in Chinese (it is his handwriting); the scene
does not read it aloud, Rin only names whose writing it is.

Usage: python tools/assets/build_ch4_note_insert.py
"""
from __future__ import annotations

import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

import texture_import

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "art/environment/scene_props/ch4_note"
FONT = ROOT / "art/fonts/NestEggSansTC-Regular.ttf"
W, H = 1280, 720
TEXT = "今天下雨，帶傘了嗎？"
INK = (40, 50, 118)           # 藍色原子筆，舊了有點灰
NOTE = (232, 210, 142)        # 便條紙：被店裡的燈照著的舊黃，不是新便利貼的亮黃
NOTE_GLUE = (220, 196, 128)
WOOD = (46, 30, 20)
LAMP = (255, 214, 160)        # 櫃台燈（左上）
TILT = 2.6                    # 便條擺得有點歪（度）


def _desk() -> Image.Image:
    image = Image.new("RGB", (W, H), WOOD)
    draw = ImageDraw.Draw(image)
    rng = random.Random(4)
    for _ in range(240):
        y = rng.randrange(H)
        shade = rng.randint(-9, 7)
        draw.line([(0, y), (W, y + rng.randint(-5, 5))], fill=tuple(max(0, c + shade) for c in WOOD), width=rng.randint(1, 3))
    return image


NOTE_BOX = (290, 60, 990, 660)
CURL = 86   # 右下角捲起來的大小


def _paper_grain(seed: int) -> Image.Image:
    """紙纖維：亮暗的細點加很淡的短纖維，乘在紙面上（255＝不變）。"""
    rng = random.Random(seed)
    grain = Image.effect_noise((W, H), 40).point(lambda v: min(255, 226 + (v - 128) // 4))
    draw = ImageDraw.Draw(grain)
    for _ in range(700):
        x, y = rng.randrange(W), rng.randrange(H)
        length, slope = rng.randint(5, 18), rng.uniform(-1.2, 1.2)
        draw.line([(x, y), (x + length, y + length * slope)], fill=rng.choice((206, 250)), width=1)
    return grain.filter(ImageFilter.GaussianBlur(0.6))


def _sheet() -> tuple[Image.Image, Image.Image]:
    """平放的便條（還沒轉歪）：紙面、黏膠條、紙纖維、邊緣稍暗；回傳畫面與紙的形狀（右下角捲起）。"""
    box = NOTE_BOX
    sheet = Image.new("RGB", (W, H), NOTE)
    ImageDraw.Draw(sheet).rectangle((box[0], box[1], box[2], box[1] + 64), fill=NOTE_GLUE)
    sheet = Image.composite(sheet, Image.new("RGB", (W, H), (0, 0, 0)), _paper_grain(11))
    edge = Image.new("L", (W, H), 0)   # 紙邊受光少一點、也比較舊
    ImageDraw.Draw(edge).rectangle((box[0] + 26, box[1] + 26, box[2] - 26, box[3] - 26), fill=255)
    edge = edge.filter(ImageFilter.GaussianBlur(26)).point(lambda v: 205 + v * 50 // 255)
    sheet = Image.composite(sheet, Image.new("RGB", (W, H), (0, 0, 0)), edge)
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


def _light(image: Image.Image) -> Image.Image:
    """櫃台燈從左上照下來：亮處偏暖，往右下暗掉。乘在整張圖上（紙、墨水、木頭都一樣受光）。"""
    light = Image.new("L", (W, H), 0)
    draw = ImageDraw.Draw(light)
    for radius in range(1300, 0, -25):
        draw.ellipse((260 - radius, -60 - radius, 260 + radius, -60 + radius), fill=max(0, 255 - radius * 255 // 1300))
    light = light.filter(ImageFilter.GaussianBlur(30))
    tint = Image.composite(Image.new("RGB", (W, H), LAMP), Image.new("RGB", (W, H), (120, 104, 96)), light)
    multiplied = Image.eval(Image.merge("RGB", [Image.eval(a, lambda v: v) for a in image.split()]), lambda v: v)
    from PIL import ImageChops
    lit = ImageChops.multiply(multiplied, tint)
    return Image.composite(lit, Image.new("RGB", (W, H), (0, 0, 0)), light.point(lambda v: 150 + v * 105 // 255))


def _write(image: Image.Image, origin: tuple[float, float], size: int, shake: float, drift: float, seed: int,
           retrace: int = -1) -> None:
    """一個字一個字蓋上去：細原子筆線、字的大小與基線不齊、往右斜；shake 越大抖得越兇，drift 是整行往下斜。"""
    rng = random.Random(seed)
    font = ImageFont.truetype(str(FONT), size)
    x, y = origin
    for index, char in enumerate(TEXT):
        box = size * 2
        glyph = Image.new("L", (box, box), 0)
        pen = ImageDraw.Draw(glyph)
        pen.text((size // 2, size // 2), char, font=font, fill=235)
        if index == retrace:   # 這個字描了兩次，第二次沒對準
            pen.text((size // 2 + 3, size // 2 + 2), char, font=font, fill=150)
        shear = 0.18 + rng.uniform(-0.05, 0.08) * (1 + shake)
        glyph = glyph.transform(glyph.size, Image.AFFINE, (1, shear, -shear * size, 0, 1, 0), resample=Image.BICUBIC)
        glyph = glyph.rotate(rng.uniform(-4, 4) + rng.uniform(-12, 12) * shake, resample=Image.BICUBIC)
        scale = 1.0 + rng.uniform(-0.08, 0.1) + rng.uniform(-0.12, 0.18) * shake
        glyph = glyph.resize((int(glyph.width * scale), int(glyph.height * scale)), Image.BICUBIC)
        glyph = glyph.filter(ImageFilter.GaussianBlur(0.6))
        jitter = rng.uniform(-3, 3) + rng.uniform(-9, 9) * shake
        image.paste(INK, (int(x - size / 2), int(y - size / 2 + jitter + drift * index)), glyph)
        advance = 0.55 if char in "，？" else 0.9
        x += size * advance * scale + rng.uniform(-2, 4) + rng.uniform(-2, 9) * shake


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
        desk = _desk()
        placed = _place(desk, page, page_shape)
        images.append(_light(desk))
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
    counter.crop(NOTE_BOX).resize((140, 120), Image.LANCZOS).save(OUT / "ch4_note__counter.png")
    print(f"wrote 4 images to {OUT.relative_to(ROOT).as_posix()}")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
