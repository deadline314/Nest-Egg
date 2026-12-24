"""取帳那場桌上攤開的帳冊（ch2_medic_transport__open_ledger）：從辦公桌那張圖把帳冊沿外框切下來，不另外生圖。

原圖改了就重跑：python tools/assets/cut_medic_ledger.py
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

PROPS = Path(__file__).resolve().parents[2] / "art/environment/scene_props"
SOURCE = PROPS / "factory_office/factory_office__desk_with_ledger.png"
OUT = PROPS / "ch2_medic_transport/ch2_medic_transport__open_ledger.png"
OVER = 8
# 帳冊外框（原圖像素），從左上角順時針
OUTLINE = ((72.8, 102.5), (78.3, 98.0), (116.5, 96.4), (120.5, 97.8), (126.0, 93.8), (135.0, 92.2), (150.0, 94.2), (167.0, 96.6),
           (170.0, 99.5), (194.7, 133.5), (194.7, 135.8), (143.5, 138.8), (130.0, 139.6), (81.0, 143.6), (80.0, 142.0))


if __name__ == "__main__":
    image = Image.open(SOURCE).convert("RGBA")
    mask = Image.new("L", (image.width * OVER, image.height * OVER), 0)
    ImageDraw.Draw(mask).polygon([(x * OVER, y * OVER) for x, y in OUTLINE], fill=255)
    image.putalpha(ImageChops.multiply(image.getchannel("A"), mask.resize(image.size, Image.LANCZOS)))
    book = image.crop(image.getbbox())
    book.save(OUT)
    Image.new("RGB", book.size, (128, 128, 255)).save(OUT.with_name(f"{OUT.stem}_n.png"))
    print(OUT.name, book.size)
