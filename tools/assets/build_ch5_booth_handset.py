"""Lift the handset out of the warm phone booth for CH5-4 (ST-71): Rin picks it up and calls Lamp.

The warm booth (anchor_phone_booth__phone_booth_warm.png) has the handset painted hanging on the left of the wall
phone, dark against the lit back panel. This cuts it out by brightness into its own prop, and writes an off-hook copy
of the booth with that spot filled from the panel beside it, so the stage can swap the booth to off-hook the moment
she lifts the handset. The coiled cord stays painted (under one pixel wide at stage size).

The cyan booth outside the broadcast station (NE-572) has the same phone in the same place, so it gets its own off-hook copy
and shares the handset.

Usage: python tools/assets/build_ch5_booth_handset.py
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

import texture_import

ROOT = Path(__file__).resolve().parents[2]
BOOTH = ROOT / "art/environment/scene_props/anchor_phone_booth/anchor_phone_booth__phone_booth_warm.png"
B10 = BOOTH.with_name("anchor_phone_booth__phone_booth.png")
OUT = ROOT / "art/environment/scene_props/ch5_call"
HANDSET_BOX = (54, 190, 73, 237)   # 話筒在亭子貼圖裡的範圍（左邊掛著的那支；右邊是掛鉤與話機，下面是玻璃的橫框）
BODY = 36                          # 拿在手上的只有話筒本身；影子和背板都比它亮，切進來手上會多一塊方形的牆
SPOT = (54, 190, 73, 240)          # 摘下話筒後要補的範圍，比話筒多三列：玻璃橫框上緣還留著話筒口的黑線
HIDDEN = 6                         # 話筒口下面被玻璃的橫框擋住的幾列，照話筒口最寬的那一列補回來
MOUTH_ROW = 44
ROUNDED = {0: 2, 1: 1}             # 補完的下端最下面兩列，左右各收幾個像素


def _is_handset(pixel: tuple[int, int, int, int], limit: int = BODY) -> bool:
    r, g, b, a = pixel
    return a > 200 and (r * 299 + g * 587 + b * 114) // 1000 < limit


def _lifted(image: Image.Image) -> Image.Image:
    """摘掉話筒的空位補成背板：每一列用左邊背板的顏色，直的筆觸接著空位上面那幾列，不會變成一條一條的橫紋。
    image 是亭子本身或它的發光層。"""
    x0, y0, x1, y1 = SPOT
    out = np.asarray(image).astype(float)
    left = out[y0:y1, x0 - 4:x0].mean(axis=1, keepdims=True)
    above = out[y0 - 6:y0, x0:x1].mean(axis=0) / np.maximum(out[y0 - 6:y0, x0 - 4:x0].mean(axis=(0, 1)), 1.0)
    out[y0:y1, x0:x1] = left * above
    return Image.fromarray(out.clip(0, 255).round().astype(np.uint8))


def build(booth: Image.Image) -> tuple[Image.Image, Image.Image]:
    """回傳（話筒，摘下話筒的亭子）。"""
    seen = booth.crop(HANDSET_BOX)
    handset = Image.new("RGBA", (seen.width, seen.height + HIDDEN))
    handset.paste(seen, (0, 0))
    mouth = seen.crop((0, MOUTH_ROW, seen.width, MOUTH_ROW + 1))
    for row in range(MOUTH_ROW, handset.height):
        handset.paste(mouth, (0, row))
    pixels = handset.load()
    for y in range(handset.height):
        # 從中線往兩側連著的才是話筒，旁邊零星的深色是影子
        dark = "".join("x" if _is_handset(pixels[x, y]) else " " for x in range(handset.width))
        middle = handset.width // 2
        body = list(range(len(dark[:middle].rstrip("x")), middle + len(dark[middle:].split(" ")[0]))) if dark[middle] == "x" else []
        cut = ROUNDED.get(handset.height - 1 - y, 0)
        for x in range(handset.width):
            if x not in body[cut:len(body) - cut]:
                pixels[x, y] = (0, 0, 0, 0)
    return handset, _lifted(booth)


def _save_off_hook(source: Path, booth: Image.Image, off_hook: Image.Image, name: str) -> None:
    """亭子的窗光（發光層）也要有摘下話筒的一張，不然一拿起話筒窗子就暗下來。"""
    off_hook.save(OUT / f"ch5_call__{name}.png")
    glow = Image.open(source.with_name(source.stem + "_glow.png")).convert("RGBA").resize(booth.size, Image.LANCZOS)
    _lifted(glow).save(OUT / f"ch5_call__{name}_glow.png")


def main() -> int:
    if not BOOTH.exists():
        print(f"missing {BOOTH.relative_to(ROOT).as_posix()}", file=sys.stderr)
        return 1
    OUT.mkdir(parents=True, exist_ok=True)
    booth = Image.open(BOOTH).convert("RGBA")
    handset, off_hook = build(booth)
    if handset.getbbox() is None:
        print(f"no handset pixels in {HANDSET_BOX} of {BOOTH.name}", file=sys.stderr)
        return 1
    handset.save(OUT / "ch5_call__handset.png")
    _save_off_hook(BOOTH, booth, off_hook, "booth_off_hook")
    if B10.exists():
        other = Image.open(B10).convert("RGBA")
        _save_off_hook(B10, other, _lifted(other), "b10_off_hook")
    print(f"wrote handset {handset.getbbox()} and off-hook booth to {OUT.relative_to(ROOT).as_posix()}")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
