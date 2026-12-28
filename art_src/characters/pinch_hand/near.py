"""靠鏡頭那隻手捏紙，看得到手背（NE-663、NE-685）：把畫好的圖切成手和拇指，去掉底色和示意的紙。

fine/near_pinch.png 是整隻手（連拇指），畫在紙後面；fine/near_pinch_over.png 是手背和四根手指，畫在紙前面。
疊起來由後到前：拇指 → 紙 → 手指。

    python art_src/characters/pinch_hand/near.py
"""
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
BOX = (0, 270, 820, 750)      # 圖上手的範圍
# 紙的外框線黏在手指上的地方，和拇指（食指上緣以上）
PAPER_LINES = [[(536, 336), (552, 336), (600, 290), (560, 285)], [(624, 590), (640, 590), (640, 612), (622, 606)]]
THUMB = [(318, 363), (340, 361), (400, 350), (440, 340), (536, 338), (548, 300), (430, 292), (290, 345)]
CUT = 430      # 前面那一片從指根開始：手掌和手腕留在後面那一片，不會蓋住袖口
TAPER = (170, 340, 0.86)      # 從手掌（第二個）往手腕（第一個）慢慢收細到這個比例，收得進袖口和前臂


def inside(points: list, size: tuple) -> np.ndarray:
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).polygon(points, fill=255)
    return np.array(mask) > 0


def tapered(p: np.ndarray) -> np.ndarray:
    """手腕收細：每一欄繞著手腕的中線往內縮。"""
    wrist, palm, narrow = TAPER
    rows = np.nonzero(p[:, wrist, 3] > 128)[0]
    middle = (rows[0] + rows[-1]) / 2
    y, x = np.mgrid[0:p.shape[0], 0:p.shape[1]].astype(np.float32)
    t = np.clip((x - wrist) / (palm - wrist), 0, 1)
    size = narrow + (1 - narrow) * t * t * (3 - 2 * t)
    q = p.astype(np.float32)
    q[..., :3] *= q[..., 3:] / 255
    q = cv2.remap(q, x, (middle + (y - middle) / size).astype(np.float32), cv2.INTER_LINEAR)
    q[..., :3] /= np.maximum(q[..., 3:], 1) / 255
    return np.clip(q, 0, 255).round().astype(np.uint8)


def main() -> None:
    image = Image.open(HERE / "near_src.png").convert("RGB")
    p = np.array(image).astype(np.int32)
    red, blue = p[..., 0], p[..., 2]
    skin = (red - blue > red * 0.38) & (red > 100)      # 紙上的影子偏黃但很淡，不算手
    dark = p.max(2) < 100
    near = cv2.dilate(skin.astype(np.uint8), np.ones((7, 7), np.uint8)) > 0
    solid = skin | (dark & near)
    for line in PAPER_LINES:
        solid &= ~inside(line, image.size)
    count, label, stats, _ = cv2.connectedComponentsWithStats(solid.astype(np.uint8), connectivity=4)
    solid = label == 1 + int(np.argmax(stats[1:, 4]))
    holes = cv2.connectedComponentsWithStats((~solid).astype(np.uint8), connectivity=4)      # 指頭上的小洞補起來，指縫留著
    for i in range(1, holes[0]):
        if holes[2][i, 4] < 60:
            solid |= holes[1] == i
    marks = cv2.connectedComponentsWithStats((solid & dark).astype(np.uint8), connectivity=8)      # 皺紋上零星的黑點：描線加粗會變成一顆一顆的痣
    for i in range(1, marks[0]):
        if marks[2][i, 4] < 90:
            spot = cv2.dilate((marks[1] == i).astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
            p[spot & solid] = np.maximum(p[spot & solid], (112, 78, 58))
    alpha = cv2.GaussianBlur(solid.astype(np.float32) * 255, (0, 0), 0.8)
    whole = tapered(np.dstack([p, alpha]))
    over = whole.copy()
    over[inside(THUMB, image.size), 3] = 0
    over[:, :CUT, 3] = 0
    Image.fromarray(whole).crop(BOX).save(HERE / "fine/near_pinch.png")
    Image.fromarray(over).crop(BOX).save(HERE / "fine/near_pinch_over.png")


if __name__ == "__main__":
    main()
