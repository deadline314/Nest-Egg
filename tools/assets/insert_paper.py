"""Shared paper and lamp treatment for the 1280x720 story close-ups (inserts).

Started with the chapter four counter note (build_ch4_note_insert.py); the chapter five appendix, offer and shelf-tag
close-ups use the same grain, worn edges and lamp so every sheet of paper in the story reads as the same world.
"""
from __future__ import annotations

import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

W, H = 1280, 720


def paper_grain(seed: int) -> Image.Image:
    """紙纖維：亮暗的細點加很淡的短纖維，乘在紙面上（255＝不變）。"""
    rng = random.Random(seed)
    grain = Image.effect_noise((W, H), 40).point(lambda v: min(255, 226 + (v - 128) // 4))
    draw = ImageDraw.Draw(grain)
    for _ in range(700):
        x, y = rng.randrange(W), rng.randrange(H)
        length, slope = rng.randint(5, 18), rng.uniform(-1.2, 1.2)
        draw.line([(x, y), (x + length, y + length * slope)], fill=rng.choice((206, 250)), width=1)
    return grain.filter(ImageFilter.GaussianBlur(0.6))


def worn(sheet: Image.Image, box: tuple[int, int, int, int], seed: int, inset: int = 26) -> Image.Image:
    """紙纖維乘上去，紙邊受光少一點、也比較舊（四邊往內 inset 像素慢慢暗下去）。"""
    black = Image.new("RGB", (W, H), (0, 0, 0))
    sheet = Image.composite(sheet, black, paper_grain(seed))
    edge = Image.new("L", (W, H), 0)
    ImageDraw.Draw(edge).rectangle((box[0] + inset, box[1] + inset, box[2] - inset, box[3] - inset), fill=255)
    edge = edge.filter(ImageFilter.GaussianBlur(inset)).point(lambda v: 205 + v * 50 // 255)
    return Image.composite(sheet, black, edge)


def lamp(image: Image.Image, center: tuple[int, int] = (260, -60), color: tuple[int, int, int] = (255, 214, 160),
         ambient: tuple[int, int, int] = (120, 104, 96), reach: int = 1300, floor: int = 150) -> Image.Image:
    """一盞燈從 center 照下來：亮處偏 color，往外暗到 ambient；乘在整張圖上（紙、墨水、木頭都一樣受光）。
    floor 是離燈最遠處還留下的亮度（0～255）。"""
    light = Image.new("L", (W, H), 0)
    draw = ImageDraw.Draw(light)
    cx, cy = center
    for radius in range(reach, 0, -25):
        draw.ellipse((cx - radius, cy - radius, cx + radius, cy + radius), fill=max(0, 255 - radius * 255 // reach))
    light = light.filter(ImageFilter.GaussianBlur(30))
    tint = Image.composite(Image.new("RGB", (W, H), color), Image.new("RGB", (W, H), ambient), light)
    lit = ImageChops.multiply(image, tint)
    return Image.composite(lit, Image.new("RGB", (W, H), (0, 0, 0)), light.point(lambda v: floor + v * (255 - floor) // 255))


def wood(color: tuple[int, int, int], seed: int, spread: tuple[int, int] = (-9, 7)) -> Image.Image:
    """木頭桌面：橫向的木紋線。"""
    image = Image.new("RGB", (W, H), color)
    draw = ImageDraw.Draw(image)
    rng = random.Random(seed)
    for _ in range(240):
        y = rng.randrange(H)
        shade = rng.randint(*spread)
        draw.line([(0, y), (W, y + rng.randint(-5, 5))], fill=tuple(max(0, c + shade) for c in color), width=rng.randint(1, 3))
    return image


def drop_shadow(image: Image.Image, shape: Image.Image, offset: tuple[int, int] = (12, 16), strength: int = 150,
                blur: int = 18) -> None:
    """紙底下一層柔和的影子（shape 是紙的形狀）。"""
    shadow = Image.new("L", (W, H), 0)
    shadow.paste(shape.point(lambda v: v * strength // 255), offset)
    image.paste((12, 7, 4), mask=shadow.filter(ImageFilter.GaussianBlur(blur)))


def handwrite(image: Image.Image, text: str, font: ImageFont.FreeTypeFont, ink: tuple[int, int, int],
              origin: tuple[float, float], size: int, shake: float, drift: float, seed: int, retrace: int = -1) -> None:
    """一個字一個字蓋上去：細原子筆線、字的大小與基線不齊、往右斜；shake 越大抖得越兇，drift 是整行往下斜。"""
    rng = random.Random(seed)
    x, y = origin
    for index, char in enumerate(text):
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
        image.paste(ink, (int(x - size / 2), int(y - size / 2 + jitter + drift * index)), glyph)
        advance = 0.55 if char in "，？" else 0.6 if char.isascii() else 0.9   # 半形數字與符號比較窄
        x += size * advance * scale + rng.uniform(-2, 4) + rng.uniform(-2, 9) * shake
