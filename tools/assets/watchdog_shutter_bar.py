"""看門狗的鐵捲門（ST-98）：把最下面那條鏽鋼條從掛著的門片上切開，兩張各自一個檔（含法線圖）。

  python tools/assets/watchdog_shutter_bar.py

輸出 shutter_loose（少了鋼條的門片，和 shutter_hanging 同大小）與 shutter_bar（鋼條，裁到自己的大小），
以及門下那個油桶的法線圖（drum、drum_crushed：只有圓筒的弧度，照圖上的明暗推出來的會像被敲過）。
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw

ART = Path(__file__).resolve().parents[2] / "art" / "props" / "watchdog"
# 鋼條的上緣（掛著的門片圖上的像素），由左到右。
EDGE = [(0, 340), (150, 333), (300, 323), (460, 324), (600, 314), (832, 303)]


def drum_normal(name):
    alpha = np.array(Image.open(ART / f"{name}.png").convert("RGBA"))[..., 3]
    height, width = alpha.shape
    across = np.tile(np.linspace(-0.75, 0.75, width), (height, 1))
    facing = np.dstack([across, np.zeros_like(across), np.sqrt(1.0 - across ** 2)])
    out = np.dstack([np.round((facing * 0.5 + 0.5) * 255.0), alpha]).astype(np.uint8)
    Image.fromarray(out).save(ART / f"{name}_n.png", optimize=True)


def main():
    whole = Image.open(ART / "shutter_hanging.png").convert("RGBA")
    width, height = whole.size
    below = Image.new("L", whole.size, 0)
    ImageDraw.Draw(below).polygon(EDGE + [(width, height), (0, height)], fill=255)
    alpha = whole.getchannel("A")
    bar_alpha = ImageChops.multiply(alpha, below)
    loose_alpha = ImageChops.multiply(alpha, ImageChops.invert(below))
    box = bar_alpha.getbbox()
    for suffix in ("", "_n"):
        picture = Image.open(ART / f"shutter_hanging{suffix}.png").convert("RGBA")
        loose, bar = picture.copy(), picture.copy()
        loose.putalpha(loose_alpha)
        bar.putalpha(bar_alpha)
        loose.save(ART / f"shutter_loose{suffix}.png", optimize=True)
        bar.crop(box).save(ART / f"shutter_bar{suffix}.png", optimize=True)
    for name in ("drum", "drum_crushed"):
        drum_normal(name)
    print("鋼條", box)


if __name__ == "__main__":
    main()
