"""BG-115：租攤窗口畫在市集背景裡（art/environment/scenes/market_rent_window.webp），職員坐在窗裡。

從同一張畫切出窗口下半那一塊（櫃台、窗框兩側、櫃台下的牆）當前景，窗洞挖空，
職員畫在背景與前景之間：看得到窗裡的上半身，下半身被櫃台和牆擋住。前景只取窗口附近，
凜站在窗外不會被蓋到。座標都是原畫（1536×864）的像素，舞台怎麼縮放寫在 tools/story/rent_window_staging.py。

  python tools/assets/build_rent_window_painted.py
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAINTING = ROOT / "art/environment/scenes/market_rent_window_set.webp"  # 先跑 build_market_day_details.py
OUT = ROOT / "art/environment/scene_props/rent_window_contacts/window_painted_front.png"
# 前景範圍（含櫃台兩端與下方的牆，底邊到牆腳）與窗洞（窗框內緣，下緣是櫃台面）。量自原畫。
CHAIR = ROOT / "art/environment/scene_props/control_room/control_room__control_chair.png"
CHAIR_OUT = OUT.with_name("clerk_chair_facing_left.png")
FRONT_RECT = (556, 440, 934, 700)
OPENING = (598, 457, 852, 576)
PAINT_SIZE = (1536, 864)


def build() -> Image.Image:
    with Image.open(PAINTING) as painting:
        if painting.size != PAINT_SIZE:
            raise ValueError(f"租攤窗口原畫尺寸是 {painting.size}，預期 {PAINT_SIZE}：{PAINTING}")
        front = np.array(painting.convert("RGBA").crop(FRONT_RECT))
    x0, y0, x1, y1 = (OPENING[0] - FRONT_RECT[0], OPENING[1] - FRONT_RECT[1],
                      OPENING[2] - FRONT_RECT[0], OPENING[3] - FRONT_RECT[1])
    front[y0:y1, x0:x1, 3] = 0
    return Image.fromarray(front)


def main() -> int:
    if not PAINTING.exists():
        print(f"build_rent_window_painted：找不到原畫 {PAINTING}", file=sys.stderr)
        return 1
    build().save(OUT)
    # 控制室的辦公椅椅背在左邊（面向右）；職員面向窗外的凜（左邊），椅背要在她身後，所以鏡像一份。
    # 法線圖跟著鏡像，紅色（x 方向）反過來，打光才不會左右顛倒。
    with Image.open(CHAIR) as chair:
        chair.convert("RGBA").transpose(Image.Transpose.FLIP_LEFT_RIGHT).save(CHAIR_OUT)
    normal_src = CHAIR.with_name(CHAIR.stem + "_n.png")
    if normal_src.exists():
        normal = np.array(Image.open(normal_src).convert("RGBA").transpose(Image.Transpose.FLIP_LEFT_RIGHT))
        normal[..., 0] = 255 - normal[..., 0]
        Image.fromarray(normal).save(CHAIR_OUT.with_name(CHAIR_OUT.stem + "_n.png"))
    print(f"{OUT.relative_to(ROOT)}：{FRONT_RECT[2] - FRONT_RECT[0]}×{FRONT_RECT[3] - FRONT_RECT[1]}，窗洞挖空")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
