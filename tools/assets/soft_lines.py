"""把畫死的黑外線收掉（BG-166）：細線換成旁邊的顏色、只暗一點點；角孔這類大塊的黑是洞，不動。

貨櫃與架子的邊緣由遊戲裡的燈照出來，不靠圖上一圈黑線。build_containers.py 與 build_decks.py 存檔前呼叫。
"""
from __future__ import annotations

import cv2
import numpy as np
from PIL import Image

LEVEL = 0.8   # 線的位置剩幾成亮


def _disc(size: int) -> np.ndarray:
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (size, size))


def soften(image: Image.Image, dark: int) -> Image.Image:
    """dark：平均亮度低於它的算墨線。"""
    pixels = np.asarray(image.convert("RGBA")).copy()
    rgb, alpha = pixels[..., :3], pixels[..., 3]
    ink = ((rgb.mean(-1) < dark) & (alpha > 120)).astype(np.uint8)
    holes = cv2.dilate(cv2.morphologyEx(ink, cv2.MORPH_OPEN, _disc(11)), _disc(5))
    line = ink & (1 - holes)
    # 透明處也當成要補的，邊上的線才會補到裡面的顏色
    missing = cv2.dilate(((line > 0) | (alpha <= 120)).astype(np.uint8), _disc(3))
    near = cv2.GaussianBlur(cv2.inpaint(rgb.copy(), missing, 3, cv2.INPAINT_TELEA).astype(np.float32), (0, 0), 2)
    soft = (cv2.dilate(line, _disc(3)) > 0) & (holes == 0)
    pixels[soft, :3] = np.clip(near[soft] * LEVEL, 0, 255)
    return Image.fromarray(pixels)
