#!/usr/bin/env python3
"""街上兩個人在搬的舊冰箱（ST-90 的 3-1）：拿廚房那台舊冰箱，去掉門上的便條和計時器，換成淡綠色，門用布帶綁起來。

用法：python tools/assets/build_moving_fridge.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/environment/scene_props/pawnshop_kitchen/pawnshop_kitchen__old_fridge.png"
OUT = ROOT / "art/props/moving_fridge/fridge.png"
# 175×384 的圖上要蓋掉的範圍：左、上、右、下。
NOTES = ((18, 38, 70, 102), (54, 24, 95, 86), (96, 12, 142, 78), (19, 134, 58, 178), (58, 138, 106, 214), (108, 128, 162, 194))
BANDS = (82, 262)


def build() -> Image.Image:
    fridge = Image.open(SOURCE).convert("RGBA")
    clean = np.asarray(fridge.crop((60, 290, 120, 340)).convert("RGB")).reshape(-1, 3)
    paint = tuple(int(v) for v in np.median(clean, axis=0))
    mask = Image.new("L", fridge.size, 0)
    for box in NOTES:
        ImageDraw.Draw(mask).rectangle(box, fill=255)
    ImageDraw.Draw(mask).rectangle((0, 112, 175, 126), fill=0)   # 兩扇門中間的縫留著
    plain = Image.new("RGBA", fridge.size, paint + (255,))
    fridge.paste(plain, (0, 0), Image.composite(mask.filter(ImageFilter.GaussianBlur(1.5)), Image.new("L", fridge.size, 0), fridge.getchannel("A")))
    pixels = np.asarray(fridge).astype(float)
    pixels[..., :3] *= (0.70, 0.86, 0.80)
    fridge = Image.fromarray(pixels.clip(0, 255).astype("uint8"), "RGBA")
    straps = Image.new("RGBA", fridge.size)
    draw = ImageDraw.Draw(straps)
    for y in BANDS:
        draw.rectangle((4, y, 172, y + 13), fill=(58, 74, 118, 255), outline=(20, 24, 40, 255), width=2)
    draw.rectangle((112, BANDS[0] - 4, 130, BANDS[0] + 17), fill=(150, 154, 160, 255), outline=(20, 24, 40, 255), width=2)
    draw.rectangle((112, BANDS[1] - 4, 130, BANDS[1] + 17), fill=(150, 154, 160, 255), outline=(20, 24, 40, 255), width=2)
    return Image.alpha_composite(fridge, straps)


if __name__ == "__main__":
    OUT.parent.mkdir(parents=True, exist_ok=True)
    build().save(OUT)
    print(OUT.relative_to(ROOT))
