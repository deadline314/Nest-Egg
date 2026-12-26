"""主選單「天光」的圖層（NE-674）：把 art_src/title/well.png 拆成遊戲要用的三張圖。

用法（專案根目錄）：python tools/assets/build_title_art.py [--check <預覽圖>]
    art/title/city.webp   城市與天光；屋頂、天線和畫死的雨絲拿掉，補上後面的顏色
    art/title/roof.png    前景屋頂（透明），飛船和凜在它後面經過
    art/title/masks.png   R＝這裡受多少天光　G＝第幾扇窗（編號 × 6）　B＝裂縫裡面（巡邏艇只在這裡看得到）
"""

import argparse
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art_src/title/well.png"
OUT = ROOT / "art/title"
ROOF_LINE = 684  # 屋頂上緣（原圖像素）；天線與水塔另外往上找
ROOF_LEFT, ROOF_RIGHT = 207, 1356
# 屋頂上高出去的東西的範圍（x0, y0, x1）：只在這些框裡找黑色剪影。
TALL = [(218, 560, 344), (170, 700, 214), (366, 672, 404), (926, 672, 968), (1004, 668, 1046), (1104, 604, 1176), (1150, 545, 1330), (1310, 600, 1480), (742, 674, 796)]
# 畫死的雨絲（x, y0, y1）。
PAINTED_RAIN = [(555, 12, 86), (866, 0, 42), (937, 18, 62)]
WINDOW_STEP = 6


def roof_mask(gray):
    h, w = gray.shape
    mask = np.zeros((h, w), np.uint8)
    background = cv2.medianBlur(gray, 41).astype(int)
    # 兩側是一片霧：背景就是同一列空曠處的顏色，大塊的剪影（水塔）才不會被當成背景
    for x0, x1, clear in [(0, 400, slice(20, 160)), (1146, w, slice(1480, 1530))]:
        background[:, x0:x1] = np.median(gray[:, clear], axis=1)[:, None]
    for x0, y0, x1 in TALL:
        part = gray[y0:, x0:x1].astype(int)
        around = background[y0:, x0:x1]
        found = (part < around - 9) | (part > around + 24)
        mask[y0:, x0:x1] |= (found * 255).astype(np.uint8)
    # 牆面（受光的水泥）整塊算屋頂
    for x0, y0, x1, y1 in [(245, 646, 338, 690), (1153, 606, 1314, 690), (1108, 648, 1172, 690)]:
        mask[y0:y1, x0:x1] = 255
    for x in range(w):  # 屋頂本體：從上緣往下找到第一個不是天空的點
        band = range(ROOF_LINE - 4, 700) if ROOF_LEFT <= x <= ROOF_RIGHT else range(716, 740)
        first = next((y for y in band if gray[y, x] < 14 or gray[y, x] > background[y, x] + 22), band[-1])
        mask[first:, x] = 255
    return mask


def windows(image, inside):
    """亮著的窗：比周圍亮而且偏暖的小塊，靠得近的併成一扇。"""
    b, g, r = [image[..., i].astype(int) for i in range(3)]
    gray = cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
    local = cv2.medianBlur(gray, 31).astype(int)
    hot = ((gray.astype(int) > local + 26) & (r > b - 4)).astype(np.uint8)
    hot[inside > 0] = 0
    hot[ROOF_LINE - 4:] = 0
    hot = cv2.morphologyEx(hot, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
    count, labels, stats, _ = cv2.connectedComponentsWithStats(hot)
    result, spots = np.zeros(gray.shape, np.uint8), []
    for i in range(1, count):
        x, y, w, h, area = stats[i]
        if not (5 <= w <= 22 and 6 <= h <= 22 and w < h * 1.9 and h < w * 2.2 and area >= 24):
            continue
        spots.append((x + w / 2, y + h / 2))
        result[max(0, y - 2):y + h + 2, max(0, x - 2):x + w + 2] = min(len(spots) * WINDOW_STEP, 252)
    return result, spots


def build():
    image = cv2.imread(str(SOURCE), cv2.IMREAD_COLOR)
    gray = cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
    roof = roof_mask(gray)
    holes = np.zeros_like(gray)
    for x, y0, y1 in PAINTED_RAIN:
        holes[y0:y1, x - 4:x + 5] = 255
    holes[ROOF_LINE - 20:] = 0
    for x0, y0, x1 in TALL:
        holes[y0:, x0:x1] = np.maximum(holes[y0:, x0:x1], roof[y0:, x0:x1])
    holes = cv2.dilate(holes, np.ones((5, 5), np.uint8))
    city = cv2.inpaint(image, holes, 5, cv2.INPAINT_TELEA)
    # 屋頂線以下補成霧的顏色往下延伸（飛出去、推近時才看得到一點）
    for y in range(ROOF_LINE - 3, image.shape[0]):
        city[y] = cv2.blur(city[ROOF_LINE - 6:ROOF_LINE - 4], (41, 1))[0]
    light = cv2.cvtColor(city, cv2.COLOR_BGR2GRAY).astype(np.float32)
    # 裂縫：亮而且連在一起的那一塊
    pale = ((light > 58) & (np.abs(np.arange(1536)[None, :] - 790) < 105)).astype(np.uint8)
    pale = cv2.morphologyEx(pale, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    count, labels, stats, _ = cv2.connectedComponentsWithStats(pale)
    inside = np.zeros_like(gray)
    for i in range(1, count):
        if stats[i][4] > 700:
            inside[labels == i] = 255
    ids, spots = windows(city, inside)
    lit = np.clip((light - 18) / 70, 0, 1)
    glow = cv2.GaussianBlur(lit, (0, 0), 26)
    daylight = np.clip(np.maximum(cv2.GaussianBlur(lit, (0, 0), 1.2), glow * 1.6), 0, 1)
    daylight *= np.interp(np.arange(1536), [300, 560, 1000, 1240], [0.6, 1, 1, 0.6])[None, :]  # 兩側的霧是散過來的光，跟著暗一點就好
    daylight[ids > 0] = np.minimum(daylight[ids > 0], glow[ids > 0])
    masks = np.dstack([cv2.GaussianBlur(inside, (0, 0), 0.8), ids, (daylight * 255).astype(np.uint8)])  # BGR
    alpha = cv2.GaussianBlur(roof, (0, 0), 0.6)
    return city, np.dstack([np.where(alpha[..., None] > 0, image, 0), alpha]), masks, spots


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", type=Path)
    args = parser.parse_args()
    city, roof, masks, spots = build()
    OUT.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(OUT / "city.webp"), city, [cv2.IMWRITE_WEBP_QUALITY, 96])
    cv2.imwrite(str(OUT / "roof.png"), roof)
    cv2.imwrite(str(OUT / "masks.png"), masks)
    print("windows", len(spots), [tuple(round(v) for v in s) for s in spots])
    if args.check:
        pink = np.full(city.shape, (200, 60, 220), np.uint8)
        a = roof[..., 3:] / 255.0
        cv2.imwrite(str(args.check), np.vstack([city, (roof[..., :3] * a + pink * (1 - a)).astype(np.uint8), masks]))


if __name__ == "__main__":
    main()
