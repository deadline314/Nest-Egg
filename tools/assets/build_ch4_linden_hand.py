"""CH4-2（ST-70）棠的近側手：從棠的坐姿原圖切成兩件，過場裡手可以繞手腕抬起、敲腿上的毛巾。

    python tools/assets/build_ch4_linden_hand.py

輸入：art_src/characters/linden/01_design/seated_rgba.png（關卡那張 112×188 就是它的透明範圍縮小）、
      art/environment/scene_props/nursing_ward/nursing_ward__linden_seated_n.png（關卡的法線，放大後照同樣切法用，光影跟關卡一致）
輸出：art/environment/scene_props/ch4_ward/
      ch4_ward__linden_body.png（+_n）  拿掉近側手的棠（手腕前一小段留著），手底下補上毛巾、褲子（cv2 inpaint；手只抬約 8 度，露出來的很少）
      ch4_ward__linden_hand.png（+_n）  手掌到手腕，畫布是 body 上同一個方框，HAND_BOX 記在這裡給舞台用
"""
from __future__ import annotations

import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

import texture_import

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art_src/characters/linden/01_design/seated_rgba.png"
WORLD_NORMAL = ROOT / "art/environment/scene_props/nursing_ward/nursing_ward__linden_seated_n.png"
OUT = ROOT / "art/environment/scene_props/ch4_ward"
CROP = (242, 50, 938, 1223)    # 原圖的透明範圍（alpha > 0），關卡貼圖就是這塊
SIZE = (448, 752)              # 關卡貼圖 112×188 的四倍：近景放大 2.4 倍仍有原圖的細節
K = SIZE[0] / (CROP[2] - CROP[0])
# 原圖座標：手掌與手指在 x 545～672、y 695～785；手腕在 (662, 716)，前臂往右上 (105, -47) 延伸到袖口
HAND_REGION = (540, 690, 676, 790)
WRIST = np.array([662.0, 716.0])
FOREARM = np.array([105.0, -47.0]) / np.hypot(105.0, -47.0)


def to_out(x: float, y: float) -> tuple[float, float]:
    return ((x - CROP[0]) * K, (y - CROP[1]) * K)


HAND_BOX = tuple(round(v) for v in (*to_out(HAND_REGION[0], HAND_REGION[1]), *to_out(HAND_REGION[2], HAND_REGION[3])))
WRIST_OUT = to_out(*WRIST)


def hand_mask(rgba: np.ndarray) -> np.ndarray:
    """膚色、在手腕線靠手指那一側、在手的方框裡；再往外長 2 像素把手的描邊一起帶走。"""
    h, w = rgba.shape[:2]
    ys, xs = np.mgrid[0:h, 0:w]
    hsv = cv2.cvtColor(np.ascontiguousarray(rgba[:, :, :3]), cv2.COLOR_RGB2HSV)
    skin = (hsv[:, :, 0] >= 5) & (hsv[:, :, 0] <= 25) & (hsv[:, :, 1] > 60) & (hsv[:, :, 2] > 120) & (rgba[:, :, 3] > 127)
    x0, y0, x1, y1 = HAND_REGION
    inside = (xs >= x0) & (xs < x1) & (ys >= y0) & (ys < y1)
    before_wrist = (xs - WRIST[0]) * FOREARM[0] + (ys - WRIST[1]) * FOREARM[1] < 0
    mask = skin & inside & before_wrist
    n, labels, stats, _ = cv2.connectedComponentsWithStats(mask.astype(np.uint8), connectivity=8)
    if n < 2:
        raise SystemExit(f"[linden_hand] no skin found in {HAND_REGION}: the source picture changed")
    largest = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
    mask = labels == largest
    grown = cv2.dilate(mask.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    return grown & inside & (before_wrist | mask)


def main() -> int:
    source = np.array(Image.open(SOURCE).convert("RGBA"))
    mask = hand_mask(source)
    hand = source.copy()   # 顏色整張照原圖，只用透明度切：縮小時切口兩側顏色一樣，手腕才不會出現一條亮線
    hand[:, :, 3] = np.where(mask, source[:, :, 3], 0)
    filled = source.copy()
    # 手腕前 12 像素的手留在身體上（手繞手腕轉，這段幾乎不動），手蓋上去時接縫才不會透出補過的底色
    ys, xs = np.mgrid[0:source.shape[0], 0:source.shape[1]]
    near_wrist = (xs - WRIST[0]) * FOREARM[0] + (ys - WRIST[1]) * FOREARM[1] > -12
    hole = mask & ~near_wrist
    filled[:, :, :3] = cv2.inpaint(np.ascontiguousarray(source[:, :, :3]), hole.astype(np.uint8) * 255, 6, cv2.INPAINT_TELEA)
    filled[mask & near_wrist] = source[mask & near_wrist]
    crop = lambda a: Image.fromarray(a).crop(CROP).resize(SIZE, Image.LANCZOS)  # noqa: E731
    body = crop(filled)
    # 手的顏色與透明度分開縮（RGBA 一起縮是預乘透明度，切口的顏色會變亮）
    hand_full = crop(np.ascontiguousarray(hand[:, :, :3])).convert("RGBA")
    hand_full.putalpha(crop(np.ascontiguousarray(hand[:, :, 3])))
    normal = Image.open(WORLD_NORMAL).convert("RGBA").resize(SIZE, Image.BICUBIC)
    hand_alpha = hand_full.getchannel("A")
    hand_normal = Image.new("RGBA", SIZE, (0, 0, 0, 0))
    hand_normal.paste(normal, mask=hand_alpha)
    OUT.mkdir(parents=True, exist_ok=True)
    body.save(OUT / "ch4_ward__linden_body.png")
    normal.save(OUT / "ch4_ward__linden_body_n.png")
    hand_full.crop(HAND_BOX).save(OUT / "ch4_ward__linden_hand.png")
    hand_normal.crop(HAND_BOX).save(OUT / "ch4_ward__linden_hand_n.png")
    print(f"linden body {SIZE}, hand box {HAND_BOX}, wrist {tuple(round(v, 1) for v in WRIST_OUT)}, {int(mask.sum())} source px moved")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
