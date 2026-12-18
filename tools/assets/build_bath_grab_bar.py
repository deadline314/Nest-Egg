"""BG-137：當舖浴室的扶手（劇本 6.09：老 K 扶著扶手換衣）。

浴室道具包裡沒有扶手，照同一包的畫法（深色描邊、兩階明暗、左上受光）畫一支鉻色橫桿與兩個圓形壁座。
畫在 8 倍世界尺寸（和浴缸、洗手台同一個比例），世界尺寸寫在 PropData。重跑結果相同。
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from qwen_matte import normal_map

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "art/environment/scene_props/pawnshop_bathroom/pawnshop_bathroom__grab_bar.png"
K = 8                       # 每個世界像素幾個圖素（和浴缸同比例）
W, H = 26 * K, 5 * K        # 世界 26×5：約老 K 半個身寬，離地約腰高
INK = (28, 26, 22, 255)
METAL, METAL_LIT, METAL_DARK = (150, 156, 160, 255), (214, 220, 222, 255), (92, 96, 102, 255)
MOUNT, MOUNT_LIT = (120, 112, 98, 255), (176, 166, 146, 255)
SS = 3


def main():
    img = Image.new("RGBA", (W * SS, H * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    s = lambda v: int(v * SS)
    # 橫桿：圓角長條，上半受光、下緣陰影
    y0, y1 = s(1.6 * K), s(3.4 * K)
    d.rounded_rectangle((s(1.2 * K), y0, s(W - 1.2 * K), y1), radius=s(0.9 * K), fill=METAL, outline=INK, width=s(0.35 * K))
    d.rectangle((s(2.0 * K), y0 + s(0.45 * K), s(W - 2.0 * K), y0 + s(0.85 * K)), fill=METAL_LIT)
    d.rectangle((s(2.0 * K), y1 - s(0.7 * K), s(W - 2.0 * K), y1 - s(0.4 * K)), fill=METAL_DARK)
    # 兩個壁座：圓盤＋螺絲
    for cx in (2.4 * K, W - 2.4 * K):
        r = 2.2 * K
        d.ellipse((s(cx - r), s(H / 2 - r), s(cx + r), s(H / 2 + r)), fill=MOUNT, outline=INK, width=s(0.35 * K))
        d.ellipse((s(cx - r * 0.75), s(H / 2 - r * 0.8), s(cx + r * 0.2), s(H / 2 - r * 0.1)), fill=MOUNT_LIT)
        d.ellipse((s(cx - 0.4 * K), s(H / 2 - 0.4 * K), s(cx + 0.4 * K), s(H / 2 + 0.4 * K)), fill=INK)
    img = img.resize((W, H), Image.LANCZOS)
    img.save(OUT)
    # 法線：和其他場景道具同一支（qwen_matte.normal_map），燈從上方照時桿子上緣亮。
    rgba = np.asarray(img, dtype=np.float32) / 255.0
    Image.fromarray((normal_map(rgba) * 255.0 + 0.5).clip(0, 255).astype(np.uint8)).save(OUT.with_name(OUT.stem + "_n.png"))
    print(f"wrote {OUT.relative_to(ROOT)} {W}x{H}")


if __name__ == "__main__":
    main()
