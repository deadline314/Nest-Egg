"""Draw the close-up of Old K's counter note for CH4-1 (ST-70) and the open waterproof sleeve on the counter.

The note is a yellow sticky note on the counter (a small copy of the close-up is the counter prop), seen from above at 1280x720 like
the other inserts. Old K wrote the same question twice in blue ballpoint; the second time the line drifts, the strokes
shake and one character is gone over twice. The first image has only the first line, the second has both, so the
scene can fade from one to the other as Rin reads down. The text stays in Chinese (it is his handwriting); the scene's
label lines carry the translation.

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
INK = (34, 52, 150)
NOTE = (246, 232, 120)
WOOD = (52, 34, 22)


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


def _note(image: Image.Image) -> tuple[int, int, int, int]:
    box = NOTE_BOX
    shadow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(shadow).rectangle((box[0] + 12, box[1] + 16, box[2] + 12, box[3] + 16), fill=140)
    image.paste((14, 8, 4), mask=shadow.filter(ImageFilter.GaussianBlur(16)))
    draw = ImageDraw.Draw(image)
    draw.rectangle(box, fill=NOTE)
    draw.rectangle((box[0], box[1], box[2], box[1] + 70), fill=(238, 222, 104))         # 黏膠那一條
    draw.polygon(((box[2] - 70, box[3]), (box[2], box[3] - 70), (box[2], box[3])), fill=WOOD)   # 右下角捲起
    draw.polygon(((box[2] - 70, box[3]), (box[2], box[3] - 70), (box[2] - 58, box[3] - 58)), fill=(222, 204, 92))
    return box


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


def build() -> tuple[Image.Image, Image.Image]:
    first = _desk()
    _note(first)
    _write(first, (340, 200), 64, shake=0.05, drift=0.6, seed=1)
    full = first.copy()
    _write(full, (352, 390), 66, shake=0.7, drift=4.0, seed=7, retrace=6)
    return first, full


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
    first, full = build()
    first.save(OUT / "ch4_note__close_first.png")
    full.save(OUT / "ch4_note__close_full.png")
    sleeve().save(OUT / "ch4_note__sleeve.png")
    # 櫃台上那張：同一張便條縮小（舞台上只有幾個像素寬，字看不清楚，讀字交給特寫）
    full.crop(NOTE_BOX).resize((140, 120), Image.LANCZOS).save(OUT / "ch4_note__counter.png")
    print(f"wrote 4 images to {OUT.relative_to(ROOT).as_posix()}")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
