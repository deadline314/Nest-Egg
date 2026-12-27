"""把太亮的門框壓暗（BG-166）：冷白的邊收掉、門框比旁邊的牆亮一點就好，內側落一道影子，門像嵌在牆裡。

門板、字、燈不動，只改門框那一圈的明暗；法線圖不用重算。
用法：python tools/assets/dark_frames.py            全部（已經壓過的略過）
門框的原圖重畫之後（paint_door_frame.py、old_iron_door.py、clean_art_text.py），把 FRAMES 裡的 source 換成新圖的雜湊再跑一次。
"""
from __future__ import annotations

import hashlib
from pathlib import Path

import numpy as np
from PIL import Image

PROPS = Path(__file__).resolve().parents[2] / "art/environment/scene_props"
IRON = (0.25, 0.225, 0.205)   # 深色舊鐵
# source＝壓暗前的雜湊；inner＝門板的範圍（左、上、右、下，占整張圖的比例），裡面不動；
# level＝門框剩幾成亮；knee＝超過這個亮度的（冷白的邊）只留兩成；iron＝整圈換成深色舊鐵。
FRAMES = {
    "basement_door/basement_door__locked_iron_door": {"source": "3791bc1a2675", "inner": (0.1004, 0.0456, 0.8956, 0.9841), "iron": True, "knee": 95, "shade": 9},
    "basement_door/basement_door__locked_iron_door_unlit": {"source": "e48fc183469c", "inner": (0.1004, 0.0456, 0.8956, 0.9841), "iron": True, "knee": 95, "shade": 9},
    "door_parts/door_parts__office_frame": {"source": "2d9e61b7ffb0", "level": 0.46, "knee": 110},
    "door_parts/door_parts__factory_frame": {"source": "8c994690e049", "level": 0.6, "knee": 100},
    "door_parts/door_parts__steel_frame": {"source": "9ccdf9b22c90", "level": 0.9, "knee": 70},
    "door_parts/door_parts__wood_frame": {"source": "266c79ff5966", "level": 0.85, "knee": 70},
    "door_parts/door_parts__window_frame": {"source": "6e1df10dd3da", "level": 0.9, "knee": 80},
    "door_parts/door_parts__lane_frame": {"source": "9b51b8e5f649", "level": 0.95, "knee": 70},
}


def darken(image: Image.Image, inner=None, iron=False, level=1.0, knee=100, shade=0) -> Image.Image:
    pixels = np.asarray(image.convert("RGBA")).astype(np.float32).copy()
    height, width = pixels.shape[:2]
    rgb = pixels[..., :3]
    light = rgb @ np.array([0.299, 0.587, 0.114], np.float32)
    flat = np.minimum(light, knee) + np.maximum(light - knee, 0) * 0.2
    frame = rgb * (flat / np.maximum(light, 1.0) * level)[..., None]
    y, x = np.mgrid[0:height, 0:width]
    if iron:
        rust = np.clip((rgb[..., 0] - rgb[..., 2]) / 40.0, 0, 1)[..., None]
        frame = flat[..., None] * np.array(IRON, np.float32) * 1.6 * (1 - rust) + rgb * 0.62 * rust
        frame *= 1 + np.clip(1 - (y - 1) / 2.0, 0, 1)[..., None] * 0.45   # 上緣留一點點亮
    if inner is not None:
        x0, y0, x1, y1 = np.round(np.array(inner) * (width, height, width, height))
        inside = ((x >= x0) & (x < x1) & (y >= y0) & (y < y1))[..., None]
        gap = np.minimum(np.minimum(x - x0, x1 - 1 - x) / shade, (y - y0) / (shade * 1.6))
        frame = np.where(inside, rgb * (0.35 + 0.65 * np.clip(gap, 0, 1))[..., None], frame)
    pixels[..., :3] = np.clip(frame, 0, 255)
    return Image.fromarray(pixels.astype(np.uint8))


def main() -> None:
    for name, look in FRAMES.items():
        path = PROPS / f"{name}.png"
        options = dict(look)
        if not hashlib.sha256(path.read_bytes()).hexdigest().startswith(options.pop("source")):
            print(f"{name}: skipped, not the picture this was written for (already darkened, or repainted)")
            continue
        darken(Image.open(path), **options).save(path)
        print(name)


if __name__ == "__main__":
    main()
