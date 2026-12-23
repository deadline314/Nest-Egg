#!/usr/bin/env python3
"""把錨椅靠近鏡頭的扶手從椅子的貼圖裁成單獨一張（ST-83）：小凜坐在椅子裡，扶手要擋在她前面。椅子重畫時重跑一次。"""
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
CHAIR = ROOT / "art/environment/scene_props/basement/basement__anchor_chair.png"
OUT = ROOT / "art/environment/stages/ch5_anchor_armrest.png"
# 扶手墊、橫桿、立柱的外框（椅子貼圖的像素，250×312）
OUTLINE = ((56, 148), (72, 143), (137, 143), (141, 136), (206, 139), (216, 150), (212, 165), (203, 172), (191, 175), (190, 249),
           (178, 249), (177, 176), (56, 175))

if __name__ == "__main__":
    chair = Image.open(CHAIR).convert("RGBA")
    big = Image.new("L", (chair.width * 4, chair.height * 4), 0)
    ImageDraw.Draw(big).polygon([(x * 4, y * 4) for x, y in OUTLINE], fill=255)
    chair.putalpha(ImageChops.multiply(chair.getchannel("A"), big.resize(chair.size, Image.LANCZOS)))
    chair.save(OUT, optimize=True)
