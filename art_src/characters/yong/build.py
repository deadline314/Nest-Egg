#!/usr/bin/env python3
"""阿勇演出用的三張圖（NE-651）：嘴巴張開的頭、背後拔掉電池的上身、拔下來的電池。全部從現有的部件改，尺寸和支點不變。

用法：python art_src/characters/yong/build.py
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools/comfyui"))
from cut_layers import make_normal_map  # noqa: E402

PARTS = ROOT / "art/characters/yong/parts"
# 頭：嘴縫在第幾列；下巴這一塊以耳朵下面為軸往下開幾度；嘴角在哪、嘴裡的顏色。
JAW = [(88, 118), (103, 107), (138, 107), (138, 146), (98, 146)]
HINGE = (62, 96)
JAW_TURN = -4.0
MOUTH = [(106, 105), (122, 104), (121, 112), (108, 110)]
MOUTH_COLOR = (46, 20, 20, 255)
# 上身：背後那顆電池的範圍；它後面的支架從下面那一段抄，上下翻過來斜度才接得上（抄自、貼到、多大）。
BOX = (3, 198, 33, 273)
STRUT_FROM = (18, 275, 38, 335)
STRUT_AT = (15, 194)
STRUT_SIZE = (23, 82)
SOCKET = (22, 212, 32, 252)


def open_mouth() -> Image.Image:
    head = Image.open(PARTS / "head.png").convert("RGBA")
    mask = Image.new("L", head.size, 0)
    ImageDraw.Draw(mask).polygon(JAW, fill=255)
    pixels = np.asarray(head)
    inside = np.asarray(mask) > 0
    jaw, rest = pixels.copy(), pixels.copy()
    jaw[~inside, 3] = 0
    # 嘴角以前的那一塊整個換掉；後面的臉頰留著墊底，轉開才不會露出縫
    rest[inside & (np.mgrid[0:head.height, 0:head.width][1] > 107), 3] = 0
    out = Image.fromarray(rest)
    ImageDraw.Draw(out).polygon(MOUTH, fill=MOUTH_COLOR)
    out.alpha_composite(Image.fromarray(jaw).rotate(JAW_TURN, Image.Resampling.BICUBIC, center=HINGE))
    return out


def battery() -> Image.Image:
    box = np.asarray(Image.open(PARTS / "torso.png").convert("RGBA").crop(BOX)).copy()
    box[-7:] = 0  # 底下是支架，不是電池
    return Image.fromarray(box)


def empty_back() -> Image.Image:
    torso = Image.open(PARTS / "torso.png").convert("RGBA")
    pixels = np.asarray(torso).copy()
    x0, y0, x1, y1 = BOX
    pixels[y0:y1, x0:x1] = 0
    under = Image.new("RGBA", torso.size)
    under.alpha_composite(torso.crop(STRUT_FROM).transpose(Image.Transpose.FLIP_TOP_BOTTOM).resize(STRUT_SIZE, Image.Resampling.LANCZOS), STRUT_AT)
    draw = ImageDraw.Draw(under)
    draw.rectangle(SOCKET, fill=(16, 15, 17, 255), outline=(70, 68, 68, 255), width=2)
    for y in (221, 240):
        draw.rectangle((26, y, 28, y + 3), fill=(150, 104, 62, 255))
    under.alpha_composite(Image.fromarray(pixels))
    return under


def save(image: Image.Image, name: str) -> None:
    image.save(PARTS / f"{name}.png", optimize=True)
    Image.fromarray(make_normal_map(np.asarray(image))).save(PARTS / f"{name}_n.png", optimize=True)


if __name__ == "__main__":
    save(open_mouth(), "head_silent")
    save(empty_back(), "torso_unplugged")
    save(battery(), "battery")
