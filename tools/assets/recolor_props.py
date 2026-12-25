#!/usr/bin/env python3
"""把地圖擺設的一塊顏色換成過場裡的顏色（BG-150）：形狀、線條、法線都不動。

    python tools/assets/recolor_props.py [id ...]

原圖：assets_src/generated/recolor_props/<id>.png。只動 LIST 寫的色相範圍，染到指定的色相，飽和度與亮度乘上倍率。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
# id: (原圖裡要換的色相範圍（度，可跨 0）、最低飽和度、只動這一框（左上右下，None＝整張）、新的色相（None＝不變）、飽和度倍率、亮度倍率)
LIST = {
    "abandoned_factory__press_machine": ((345, 32), 0.35, None, 22, 1.18, 1.08),   # 深紅 → 過場那排沖床的鏽橘
    "nursing_ward__ward_bed": ((320, 25), 0.2, (490, 0, 545, 90), 158, 0.28, 1.12),   # 床頭板 → 過場病床的白綠
    "ch2_medic_transport__stretcher": ((320, 25), 0.2, (0, 0, 55, 90), 158, 0.28, 1.12),   # 同一張床左右翻過來
    "nursing_ward__bedside_locker": ((0, 360), -1, None, None, 0.9, 0.69),   # 太白 → 和病床一樣暗（BG-162）
}


def recolor(rgba: np.ndarray, rule: tuple) -> np.ndarray:
    (low, high), least, box, hue, saturation, value = rule
    hsv = np.asarray(Image.fromarray(rgba[..., :3]).convert("HSV")).astype(np.float32)
    degrees, sat = hsv[..., 0] * 360 / 255, hsv[..., 1] / 255
    inside = (degrees >= low) | (degrees <= high) if low > high else (degrees >= low) & (degrees <= high)
    weight = inside * np.clip((sat - least) / 0.12, 0, 1)
    if box is not None:
        keep = np.zeros_like(weight)
        keep[box[1]:box[3], box[0]:box[2]] = 1
        weight = weight * keep
    new = hsv.copy()
    new[..., 0], new[..., 1], new[..., 2] = hsv[..., 0] if hue is None else hue * 255 / 360, hsv[..., 1] * saturation, hsv[..., 2] * value
    painted = np.asarray(Image.fromarray(new.clip(0, 255).astype(np.uint8), "HSV").convert("RGB")).astype(np.float32)
    weight = weight[..., None]
    rgb = rgba[..., :3] * (1 - weight) + painted * weight
    return np.dstack([(rgb + 0.5).clip(0, 255).astype(np.uint8), rgba[..., 3]])


if __name__ == "__main__":
    for ident in sys.argv[1:] or LIST:
        source = np.asarray(Image.open(ROOT / f"assets_src/generated/recolor_props/{ident}.png").convert("RGBA"))
        out = ROOT / f"art/environment/scene_props/{ident.split('__')[0]}/{ident}.png"
        Image.fromarray(recolor(source, LIST[ident]), "RGBA").save(out)
        print(ident)
