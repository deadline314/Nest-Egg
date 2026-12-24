#!/usr/bin/env python3
"""第五、六章三件擺設的修圖（BG-124）：只裁切與去底，不重畫。原圖從 git 的 SOURCE 版本讀，所以可以重跑。

    python art_src/props/ch5_ch6_repair/repair.py

麥克風：拿掉底下那張小桌子（它是放在控台上的）。觀察窗：拿掉窗框外面半透明的黑底。粉筆箭頭：拿掉切下來的那塊磚牆，只留粉筆。
"""
from __future__ import annotations

import io
import subprocess
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[3]
ART = "art/environment/scene_props/"
SOURCE = "84171dab4"


def read(path: str) -> np.ndarray:
    raw = subprocess.run(["git", "show", f"{SOURCE}:{ART}{path}.png"], cwd=ROOT, capture_output=True, check=True).stdout
    return np.array(Image.open(io.BytesIO(raw)).convert("RGBA"))


def write(source: str, target: str, alpha: np.ndarray, layers: tuple[str, ...]) -> None:
    ys, xs = np.nonzero(alpha > 12)
    box = np.s_[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    for layer in layers:
        img = read(source + layer).copy()
        img[..., 3] = np.minimum(img[..., 3], alpha) if layer == "_glow" else alpha
        Image.fromarray(img[box]).save(ROOT / f"{ART}{target}{layer}.png")
    print(target, img[box].shape[1::-1])


def microphone() -> None:
    img = read("recording_booth/recording_booth__boom_microphone")
    keep = np.zeros(img.shape[:2], bool)
    keep[:204, 30:] = True
    keep[165:, 112:] = False      # 水杯
    keep[172:, :36] = False       # 掛在桌邊的耳機
    rgb = img[..., :3].astype(int)
    keep &= rgb[..., 0] - rgb[..., 2] < 24   # 桌面
    label, _ = ndimage.label(keep & (img[..., 3] > 40))
    biggest = np.argmax(np.bincount(label.ravel())[1:]) + 1
    near = ndimage.binary_dilation(label == biggest, iterations=2) & keep
    write("recording_booth/recording_booth__boom_microphone", "recording_booth/recording_booth__desk_microphone", np.where(near, img[..., 3], 0).astype(np.uint8), ("", "_n"))


def window() -> None:
    name = "recording_booth/recording_booth__glass_window"
    a = read(name)[..., 3].astype(float)
    write(name, name, (np.clip((a - 190) / 60, 0, 1) * 255).astype(np.uint8), ("", "_n", "_glow"))


def chalk() -> None:
    name = "rain_chase_alley/rain_chase_alley__chalk_arrow_wall"
    img = read(name)
    white = np.clip((img[..., :3].min(-1).astype(float) - 95) / 110, 0, 1)
    white[:, int(img.shape[1] * 0.835):] = 0
    white[:, :int(img.shape[1] * 0.2)] = 0
    white[:30] = 0      # 磚牆上緣的亮邊
    white[270:] = 0
    write(name, name, (white * 225).astype(np.uint8), ("", "_n"))


if __name__ == "__main__":
    microphone()
    window()
    chalk()
