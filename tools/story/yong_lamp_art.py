"""帳房桌上的檯燈剪成單獨一件（ST-90）：阿勇把鐵櫃掃出去時桌子震一下，燈要跟著晃。

燈本來畫在帳房立繪裡。這裡用同一張立繪做兩張圖：燈本身（透明底），和把燈拿掉的那一小塊背景。
執行：python tools/story/yong_lamp_art.py（要 opencv 補燈後面的書架；補的地方只在燈晃開的一兩個像素露出來）
"""
from __future__ import annotations

from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
PLATE = ROOT / "art/environment/scenes/yong_hideout.webp"
OUT = ROOT / "art/environment/stages"
CROP = (560, 440, 720, 560)      # 立繪上的範圍
Z = 8                            # 輪廓是放大八倍描的
OUTLINES = (
    ((440, 362), (438, 318), (455, 268), (488, 226), (718, 238), (752, 280), (784, 340), (780, 364), (640, 370)),   # 燈罩
    ((380, 284), (480, 284), (480, 316), (420, 314), (424, 374), (534, 512), (512, 530), (398, 386), (394, 312), (380, 308)),   # 燈臂
    ((512, 514), (542, 514), (572, 568), (566, 640), (576, 690), (672, 744), (662, 780), (396, 780), (400, 744), (480, 690), (478, 570)),   # 燈座
    ((636, 360), (654, 360), (656, 592), (632, 592)),   # 拉繩
)


def main() -> None:
    crop = Image.open(PLATE).convert("RGB").crop(CROP)
    mask = Image.new("L", (crop.width * Z, crop.height * Z))
    for outline in OUTLINES:
        ImageDraw.Draw(mask).polygon(outline, fill=255)
    mask = mask.resize(crop.size, Image.BOX)
    pixels = np.array(crop)
    lamp = np.dstack([pixels, np.array(mask)])
    hole = cv2.dilate((np.array(mask) > 8).astype(np.uint8), np.ones((5, 5), np.uint8))
    behind = cv2.inpaint(pixels, hole, 4, cv2.INPAINT_TELEA)
    Image.fromarray(lamp, "RGBA").save(OUT / "ch2_ledger_lamp.png")
    Image.fromarray(behind, "RGB").save(OUT / "ch2_ledger_lamp_behind.png")


if __name__ == "__main__":
    main()
