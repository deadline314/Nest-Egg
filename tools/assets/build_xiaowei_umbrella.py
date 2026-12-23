"""小薇的黃色小傘（ST-84）：從安親班傘架那張圖切出一把，拿掉掛桿、夾子和貼紙，再把亮度壓到帳房的光。
用法：python tools/assets/build_xiaowei_umbrella.py"""
from pathlib import Path

import numpy as np
from PIL import Image

from qwen_matte import normal_map

PROPS = Path(__file__).resolve().parents[2] / 'art/environment/scene_props'
SOURCE = PROPS / 'school_terminal/school_terminal__child_umbrella_pegs.png'
TARGET = PROPS / 'ch2_medic_transport/ch2_medic_transport__yellow_umbrella.png'
BOX = (352, 0, 408, 252)          # 傘架上的第六把
SHAFT = slice(20, 32)             # 傘柄的左右邊
CLIP_ROWS = (35, 57)              # 夾子和掛桿蓋住傘柄的那幾列：用上面乾淨的一列補
STICKER_ROWS = (124, 158)         # 貼紙：用正下方的傘布上下翻過來補
STICKER_X = 35
HANDLE_END = 66                   # 握把是棕色的，和她坐在椅子上那場同一把（yong_hideout__xiaowei_chair_umbrella）


def build() -> Image.Image:
    a = np.array(Image.open(SOURCE).convert('RGBA').crop(BOX)).astype(float)
    top, end = CLIP_ROWS
    a[top:end] = 0
    a[top:end, SHAFT] = a[top - 1, SHAFT]
    a[end:HANDLE_END, SHAFT.stop + 1:] = 0
    first, last = STICKER_ROWS
    a[first:last, STICKER_X:] = a[last:2 * last - first, STICKER_X:][::-1]
    grey = a[..., :3].mean(axis=2, keepdims=True)
    a[..., :3] = (grey + (a[..., :3] - grey) * 0.85) * [0.72, 0.72, 0.70]
    a[:HANDLE_END, :, :3] = a[:HANDLE_END, :, :3].mean(axis=2, keepdims=True) * [0.95, 0.66, 0.50]
    return Image.fromarray(a.clip(0, 255).astype('uint8'))


if __name__ == '__main__':
    umbrella = build()
    umbrella.save(TARGET)
    Image.fromarray((normal_map(np.array(umbrella)) * 255).round().astype('uint8')).save(TARGET.with_name(TARGET.stem + '_n.png'))
    print('wrote', TARGET)
