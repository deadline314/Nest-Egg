"""Lift the handset out of the warm phone booth for CH5-4 (ST-71): Rin picks it up and calls Lamp.

The warm booth (anchor_phone_booth__phone_booth_warm.png) has the handset painted hanging on the left of the wall
phone, dark against the lit back panel. This cuts it out by brightness into its own prop, and writes an off-hook copy
of the booth with that spot filled from the panel beside it, so the stage can swap the booth to off-hook the moment
she lifts the handset. The coiled cord stays painted (under one pixel wide at stage size).

Usage: python tools/assets/build_ch5_booth_handset.py
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image

import texture_import

ROOT = Path(__file__).resolve().parents[2]
BOOTH = ROOT / "art/environment/scene_props/anchor_phone_booth/anchor_phone_booth__phone_booth_warm.png"
OUT = ROOT / "art/environment/scene_props/ch5_call"
HANDSET_BOX = (54, 190, 73, 237)   # 話筒在亭子貼圖裡的範圍（左邊掛著的那支；右邊是掛鉤與話機，下面是玻璃的橫框）
DARK = 150                         # 比背板暗的就是話筒（背板被燈照成暖橘，亮度約 180；話筒邊緣混了背板色也算進來）


def _is_handset(pixel: tuple[int, int, int, int]) -> bool:
    r, g, b, a = pixel
    return a > 200 and (r * 299 + g * 587 + b * 114) // 1000 < DARK


def _lifted(image: Image.Image, booth: Image.Image) -> Image.Image:
    """摘掉話筒的空位：話筒加外面一圈像素都補成左邊的背板，不留輪廓。image 是亭子本身或它的發光層。"""
    x0, y0, x1, y1 = HANDSET_BOX
    out = image.copy()
    src, dst, seen = image.load(), out.load(), booth.load()
    for y in range(y0, y1):
        for x in range(x0, x1):
            if any(_is_handset(seen[nx, y]) for nx in (x - 1, x, x + 1) if x0 <= nx < x1):
                dst[x, y] = src[x0 - 1, y]
    return out


def build(booth: Image.Image) -> tuple[Image.Image, Image.Image]:
    """回傳（話筒，摘下話筒的亭子）。"""
    handset = booth.crop(HANDSET_BOX)
    pixels = handset.load()
    for y in range(handset.height):
        for x in range(handset.width):
            if not _is_handset(pixels[x, y]):
                pixels[x, y] = (0, 0, 0, 0)
    return handset, _lifted(booth, booth)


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
    off_hook.save(OUT / "ch5_call__booth_off_hook.png")
    # 亭子的窗光（發光層）也要有摘下話筒的一張，不然一拿起話筒窗子就暗下來
    glow = Image.open(BOOTH.with_name(BOOTH.stem + "_glow.png")).convert("RGBA").resize(booth.size, Image.LANCZOS)
    _lifted(glow, booth).save(OUT / "ch5_call__booth_off_hook_glow.png")
    print(f"wrote handset {handset.getbbox()} and off-hook booth to {OUT.relative_to(ROOT).as_posix()}")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
