"""Draw the close-up of the rail terminal's screen for CH4-3 (ST-70): the count the lamp reads out.

1280x720, the top of the terminal housing seen straight on, the screen filling the middle. The screen shows the
revival count (#210) and a reading bar; below it the top of the palm pad with its five cyan lights. Colours follow
the rail terminal sprite (grey housing, cyan screen). No words, so nothing to translate.

Usage: python tools/assets/build_ch4_terminal_insert.py
"""
from __future__ import annotations

import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

import texture_import

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "art/environment/scene_props/ch4_terminal"
FONT = ROOT / "assets_src/fonts/IBMPlexMono-Medium.ttf"
W, H = 1280, 720
HOUSING = (74, 80, 86)
HOUSING_DARK = (40, 44, 48)
CYAN = (127, 227, 238)
SCREEN_BG = (14, 40, 46)


def _housing(image: Image.Image) -> None:
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, 0, W, H), fill=(22, 26, 30))                         # 機殼外：昏暗的廠房
    draw.rounded_rectangle((120, -60, 1160, 820), radius=70, fill=HOUSING)
    draw.rounded_rectangle((132, -48, 1148, 808), radius=62, outline=(108, 114, 120), width=4)   # 上緣的倒角反光
    rng = random.Random(210)
    for _ in range(46):   # 刮痕
        x, y = rng.randrange(150, 1130), rng.randrange(0, H)
        length, slope = rng.randint(14, 60), rng.uniform(-0.6, 0.6)
        draw.line([(x, y), (x + length, y + length * slope)], fill=(96, 102, 108), width=1)
    for _ in range(9):    # 鏽點
        x, y, r = rng.randrange(150, 1130), rng.randrange(0, H), rng.randint(2, 6)
        draw.ellipse((x - r, y - r, x + r, y + r), fill=(110, 62, 44))
    for x, y in ((190, 70), (1090, 70)):   # 固定螺絲
        draw.ellipse((x - 22, y - 22, x + 22, y + 22), fill=HOUSING_DARK)
        draw.ellipse((x - 14, y - 14, x + 14, y + 14), fill=(96, 102, 108))
        draw.line([(x - 9, y), (x + 9, y)], fill=HOUSING_DARK, width=4)


def _screen(image: Image.Image) -> None:
    box = (330, 120, 950, 470)
    bezel = (box[0] - 26, box[1] - 26, box[2] + 26, box[3] + 26)
    ImageDraw.Draw(image).rounded_rectangle(bezel, radius=18, fill=HOUSING_DARK)
    glow = Image.new("RGB", (W, H), (0, 0, 0))   # 螢幕的光暈落在機殼上
    ImageDraw.Draw(glow).rounded_rectangle(box, radius=10, fill=(40, 90, 96))
    image.paste(Image.blend(image, Image.new("RGB", (W, H), (60, 120, 128)), 0.18),
                mask=glow.convert("L").filter(ImageFilter.GaussianBlur(40)).point(lambda v: min(255, v * 3)))
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle(box, radius=10, fill=SCREEN_BG)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    text = ImageDraw.Draw(layer)
    big = ImageFont.truetype(str(FONT), 190)
    small = ImageFont.truetype(str(FONT), 46)
    text.text((box[0] + 44, box[1] + 30), "#", font=small, fill=CYAN + (170,))
    text.text(((box[0] + box[2]) // 2, box[1] + 150), "210", font=big, fill=CYAN + (255,), anchor="mm")
    bar = (box[0] + 60, box[3] - 70, box[2] - 60, box[3] - 44)   # 讀取中：條跑了三分之二
    text.rectangle(bar, outline=CYAN + (200,), width=3)
    text.rectangle((bar[0] + 6, bar[1] + 6, bar[0] + int((bar[2] - bar[0]) * 0.66), bar[3] - 6), fill=CYAN + (220,))
    halo = layer.filter(ImageFilter.GaussianBlur(10))
    image.paste(halo, mask=halo)
    image.paste(layer, mask=layer)
    for y in range(box[1] + 4, box[3] - 4, 4):   # 掃描線
        draw.line([(box[0] + 4, y), (box[2] - 4, y)], fill=(10, 30, 34), width=1)
    draw.line([(box[0] + 30, box[1] + 14), (box[0] + 230, box[1] + 14)], fill=(70, 110, 116), width=3)   # 玻璃反光


def _palm_pad(image: Image.Image) -> None:
    draw = ImageDraw.Draw(image)
    pad = (400, 560, 880, 800)
    draw.rounded_rectangle((pad[0] - 22, pad[1] - 22, pad[2] + 22, pad[3]), radius=18, fill=HOUSING_DARK)
    draw.rounded_rectangle(pad, radius=12, fill=(30, 33, 36))
    lights = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    light_draw = ImageDraw.Draw(lights)
    for i in range(5):
        x = pad[0] + 70 + i * 85
        light_draw.rounded_rectangle((x - 18, pad[1] + 18, x + 18, pad[1] + 30), radius=5, fill=CYAN + (255,))
    halo = lights.filter(ImageFilter.GaussianBlur(8))
    image.paste(halo, mask=halo)
    image.paste(lights, mask=lights)


def _weather(image: Image.Image) -> Image.Image:
    """天窗漏下來的冷光從左上打下來，往右下暗掉；機殼上掛著雨珠；四角壓暗。"""
    shade = Image.new("L", (W, H))
    shade_draw = ImageDraw.Draw(shade)
    for y in range(H):
        for x in range(0, W, 16):
            light = 1.0 - 0.55 * (0.6 * y / H + 0.4 * x / W)
            shade_draw.line([(x, y), (x + 16, y)], fill=int(255 * light))
    image = Image.composite(image, Image.new("RGB", (W, H), (6, 10, 14)), shade.filter(ImageFilter.GaussianBlur(30)))
    drops = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    drop_draw = ImageDraw.Draw(drops)
    rng = random.Random(17)
    for _ in range(70):
        x, y = rng.randrange(130, 1150), rng.randrange(0, H)
        if 300 < x < 980 and 90 < y < 500 and rng.random() < 0.7:
            continue   # 螢幕玻璃上少一點，數字要看得清楚
        r = rng.randint(3, 8)
        drop_draw.ellipse((x - r, y - r, x + r, y + int(r * 1.3)), fill=(150, 170, 180, 70))
        drop_draw.ellipse((x - r // 2, y - r // 2, x, y), fill=(220, 235, 240, 150))
        if rng.random() < 0.3:   # 往下流的水痕
            drop_draw.line([(x, y + r), (x + rng.randint(-2, 2), y + r + rng.randint(20, 70))], fill=(150, 170, 180, 50), width=2)
    image.paste(drops, mask=drops)
    vignette = Image.new("L", (W, H), 0)
    ImageDraw.Draw(vignette).ellipse((-200, -260, W + 200, H + 260), fill=255)
    return Image.composite(image, Image.new("RGB", (W, H), (4, 6, 8)), vignette.filter(ImageFilter.GaussianBlur(120)))


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    image = Image.new("RGB", (W, H))
    _housing(image)
    _screen(image)
    _palm_pad(image)
    image = _weather(image)
    path = OUT / "ch4_terminal__count.png"
    image.save(path)
    print(f"wrote {path.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
