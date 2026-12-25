"""把一個人自己的前臂和手重新上色成到手肘的橡膠手套（ST-90 的 7-3）：形狀照原本的零件，戴上去一定合。

用法：python tools/assets/draw_rubber_gloves.py    → art/props/rubber_gloves/
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/characters/ch2_patroller/parts"
OUT = ROOT / "art/props/rubber_gloves"
DARK, MID, LIGHT = (62, 30, 14), (176, 88, 26), (236, 158, 74)   # 舊的橘色橡膠：暗面、本色、反光


def rubber(part: Path) -> Image.Image:
    pixels = np.asarray(Image.open(part).convert("RGBA")).astype(float)
    solid = pixels[..., 3] > 128
    light = pixels[..., :3].mean(axis=2)
    low, high = np.percentile(light[solid], (4, 96))
    level = np.clip((light - low) / max(high - low, 1.0), 0.0, 1.0)
    level = 0.18 + level * 0.72   # 橡膠比布料平滑，明暗收窄
    for channel in range(3):
        pixels[..., channel] = np.interp(level, (0.0, 0.5, 1.0), (DARK[channel], MID[channel], LIGHT[channel]))
    return Image.fromarray(pixels.astype("uint8"), "RGBA")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for part in sorted(SOURCE.glob("*.png")):
        if part.stem in ("arm_lower", "hand"):
            rubber(part).save(OUT / part.name)
            print("wrote", OUT / part.name)
