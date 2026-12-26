"""第六章結尾那件外套「摺好」的樣子，和「落到肩上」「披著」「摺起來」的連續格子（ST-92），從畫好的圖算出來。

做法：把提著的那張圖當成一條布，沿著一條會彎的中線貼上去；最後幾格溶到畫好的那張，布料的線條才是手畫的。
每一格的畫布和原圖一樣大，手捏著的地方都在 GRIP，過場播的時候只換格子，手不用跟著跳。
  python tools/assets/build_ch6_coat.py                 寫出摺好的那張和三張分格圖
  python tools/assets/build_ch6_coat.py --preview <png>  排成一張給人看
"""
from __future__ import annotations

import sys
from math import cos, pi, radians, sin
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "art/environment/scene_props/ch6_ending"
FLAT = ROOT / "art_src/props/rin_coat/folded_flat.png"      # 摺好的原圖：四四方方，袖口露在外面
CANVAS = (680, 440)                      # 四張原圖共用的畫布
GRIP = (330.0, 50.0)                     # 每一格裡手捏著的地方
GRIPS = {"held": (90.0, 30.0), "draped": (250.0, 40.0), "folded": (130.0, 56.0)}
COLUMNS, ROWS = 4, 4
HALF = 2                                 # 分格圖存一半大小：遊戲裡最近的鏡頭也夠
TILT = radians(-24.0)                    # 蓋在他身上時整件往前轉一點：背那一片貼著他的背，袖子順著他的手臂
LENGTH = 400.0                           # 提著的圖：領口到下襬
INK = np.array([0.13, 0.05, 0.07], np.float32)      # 輪廓線的顏色（BGR）


def _read(path: Path) -> np.ndarray:
    image = cv2.imdecode(np.fromfile(path, np.uint8), cv2.IMREAD_UNCHANGED).astype(np.float32) / 255.0
    image[..., :3] *= image[..., 3:]     # 預乘透明度，縮放和溶接時邊緣不會發黑
    return image


def _ease(x: float) -> float:
    x = min(1.0, max(0.0, x))
    return x * x * (3.0 - 2.0 * x)


def _affine(image: np.ndarray, grip: tuple, angle: float = 0.0, sx: float = 1.0, sy: float = 1.0) -> np.ndarray:
    """繞著握點轉、伸縮，握點落在 GRIP。"""
    c, s = cos(angle), sin(angle)
    m = np.array([[c * sx, -s * sy], [s * sx, c * sy]])
    shift = np.array(GRIP) - m @ np.array(grip)
    return cv2.warpAffine(image, np.hstack([m, shift[:, None]]).astype(np.float32), CANVAS, flags=cv2.INTER_AREA)


def _over(under: np.ndarray, top: np.ndarray, amount: float = 1.0) -> np.ndarray:
    top = top * amount
    return top + under * (1.0 - top[..., 3:])


def _distance(mask: np.ndarray) -> np.ndarray:
    solid = (mask > 0.5).astype(np.uint8)
    return cv2.distanceTransform(solid, cv2.DIST_L2, 5) - cv2.distanceTransform(1 - solid, cv2.DIST_L2, 5)


def _spread(image: np.ndarray) -> np.ndarray:
    """把布的顏色往外推，輪廓變形時外面那一圈才有顏色可用。"""
    solid = (image[..., 3] > 0.95) & (image[..., 2] < 0.24)      # 粉紅滾邊不往外推，不然會拉出一條條的紋路
    _, near = cv2.distanceTransformWithLabels((~solid).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    table = np.zeros((near.max() + 1, 3), np.float32)
    table[near[solid]] = image[..., :3][solid]
    return table[near]


def _mix(a: np.ndarray, b: np.ndarray, u: float) -> np.ndarray:
    """a 變成 b：輪廓慢慢變形、顏色慢慢換，布一直是實的，不會看到兩個半透明的影子。"""
    if u <= 0.0:
        return a
    if u >= 1.0:
        return b
    edge = _distance(a[..., 3]) * (1.0 - u) + _distance(b[..., 3]) * u
    alpha = np.clip(edge / 1.5 + 0.5, 0.0, 1.0)[..., None]
    color = _spread(a) * (1.0 - u) + _spread(b) * u
    ink = np.clip(1.0 - np.abs(edge - 2.5) / 3.0, 0.0, 1.0)[..., None]       # 變形中的輪廓補一圈線
    color = color * (1.0 - 0.75 * ink) + INK * 0.75 * ink
    return np.concatenate([color * alpha, alpha], 2).astype(np.float32)


def _along(image: np.ndarray, angles) -> np.ndarray:
    """把提著的外套沿中線彎：angles(s) 是中線在 s（0 領口、1 下襬）的方向，π/2 是垂直往下。"""
    count = 161
    s = np.linspace(-0.05, 1.03, count)
    direction = np.array([angles(max(0.0, v)) for v in s])
    step = (s[1] - s[0]) * LENGTH
    points = np.cumsum(np.stack([np.cos(direction), np.sin(direction)], 1) * step, 0)
    zero = np.interp(0.0, s, np.arange(count))
    origin = np.array([np.interp(zero, np.arange(count), points[:, k]) for k in (0, 1)])
    points += np.array(GRIP) - origin
    normal = np.stack([np.sin(direction), -np.cos(direction)], 1)      # 中線往下時指向右邊
    ys, xs = np.mgrid[0:CANVAS[1], 0:CANVAS[0]].astype(np.float32)
    best = np.full(xs.shape, 1e9, np.float32)
    map_x, map_y = np.full(xs.shape, -10.0, np.float32), np.full(xs.shape, -10.0, np.float32)
    tangent = np.stack([np.cos(direction), np.sin(direction)], 1)
    for i in range(count):
        dx, dy = xs - points[i, 0], ys - points[i, 1]
        along = np.abs(dx * tangent[i, 0] + dy * tangent[i, 1])
        side = dx * normal[i, 0] + dy * normal[i, 1]
        hit = (along < best) & (along < step) & (np.abs(side) < 110.0)
        best[hit] = along[hit]
        signed = (dx * tangent[i, 0] + dy * tangent[i, 1])
        map_x[hit] = (GRIPS["held"][0] + side)[hit]
        map_y[hit] = (GRIPS["held"][1] + s[i] * LENGTH + signed)[hit]
    return cv2.remap(image, map_x, map_y, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)


def _inked(image: np.ndarray) -> np.ndarray:
    """切過、彎過的邊補回一圈輪廓線。"""
    alpha = image[..., 3:]
    ink = np.clip(1.0 - np.abs(_distance(image[..., 3]) - 2.0) / 2.6, 0.0, 1.0)[..., None] * alpha
    return np.concatenate([image[..., :3] * (1.0 - ink) + INK * ink, alpha], 2).astype(np.float32)


def soft(flat: np.ndarray) -> np.ndarray:
    """摺好放在膝蓋上：袖口塞進去，布扁一點，上緣有起伏，兩側順著膝蓋垂下來。"""
    ys, xs = np.mgrid[0:CANVAS[1], 0:CANVAS[0]].astype(np.float32)
    tucked = 52.0 + 26.0 * np.clip((92.0 - ys) / 60.0, 0.0, 1.0) ** 2      # 袖口只在上半截，越往上切得越圓
    body = flat * np.where(ys < 126.0, np.clip((xs - tucked) / 1.5, 0.0, 1.0), 1.0)[..., None]
    n = (xs - 172.0) / 112.0                                          # -1 靠他身體那側、0 膝蓋頂、1 小腿那側
    droop = np.where(n < 0.0, 30.0 * np.abs(n) ** 1.8, 30.0 * np.abs(n) ** 2.2)
    plump = 0.7 * np.sqrt(np.clip(1.0 - 0.62 * np.abs(n) ** 5, 0.05, 1.0))      # 兩端比中間薄，角是圓的
    bottom = 176.0 + droop - 12.0 * np.abs(n) ** 6
    level = np.clip((bottom - ys) / 125.0, 0.0, 1.2)                  # 0 貼著膝蓋、1 上緣
    wave = level * (6.0 * np.sin(xs / 21.0 + 0.6) + 3.5 * np.sin(xs / 9.5 + 2.0)) + (1.0 - np.clip(level, 0.0, 1.0)) * 3.0 * np.sin(xs / 27.0)
    from_y = 196.0 - (bottom - ys + wave) / plump
    lean = 7.0 * np.sin(ys / 30.0)
    return _inked(cv2.remap(body, xs + lean, from_y.astype(np.float32), cv2.INTER_CUBIC, borderMode=cv2.BORDER_CONSTANT).clip(0.0, 1.0))


def put_on(u: float, held: np.ndarray, draped: np.ndarray) -> np.ndarray:
    """提著的外套變成披著的樣子；倒著播就是他把外套從背上拉下來。"""
    def angle(s: float) -> float:
        late = _ease(u * 1.55 - 0.42 * s)
        arch = radians(52.0) * sin(pi * min(1.0, s * 1.05)) * late      # 中段拱過背
        return pi / 2 + radians(40.0) * late * (0.35 + 0.65 * s) + arch * 0.55 - radians(16.0) * sin(pi * min(1.0, u * 1.3)) * s
    cloth = _along(held, angle)
    settle = _affine(draped, GRIPS["draped"], angle=TILT - radians(7.0) * (1.0 - _ease((u - 0.62) / 0.38)), sy=1.0 + 0.05 * (1.0 - _ease((u - 0.7) / 0.3)))
    return _mix(cloth, settle, _ease((u - 0.52) / 0.4))


def drop(u: float, draped: np.ndarray) -> np.ndarray:
    """領口已經在他後頸：堆在肩上的布往下落，蓋住他的背和手臂，最後晃一下停住。"""
    down = _ease(u / 0.72)
    sway = sin(pi * min(1.0, max(0.0, (u - 0.6) / 0.4)))
    return _affine(draped, GRIPS["draped"], angle=TILT + radians(16.0) * (1.0 - down) - radians(3.0) * sway,
                   sx=0.72 + 0.28 * _ease(u / 0.5), sy=0.22 + 0.78 * down + 0.04 * sway)


def fold(u: float, held: np.ndarray, folded: np.ndarray) -> np.ndarray:
    """先把下襬往上翻到領口，對折的那一半再往旁邊攤平，壓成摺好的樣子。"""
    ys, xs = np.mgrid[0:CANVAS[1], 0:CANVAS[0]].astype(np.float32)
    crease = 214.0 - 20.0 * np.abs((xs - 92.0) / 78.0) ** 3 + 3.5 * np.sin(xs / 13.0)      # 對折的那條線：兩角是圓的，中間有起伏
    turn = pi * min(1.0, max(0.0, (u - 0.04) / 0.56))
    flap = cos(turn)
    upper = held * (ys <= crease)[..., None]
    source = crease + (ys - crease) / (flap if abs(flap) > 0.03 else 0.03)
    bent = cv2.remap(held, xs, source.astype(np.float32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT) * (source > crease)[..., None]
    bent[..., :3] *= 0.8 + 0.2 * abs(flap)                            # 立起來的時候背光
    half = _over(upper, bent)
    line = np.clip(1.0 - np.abs(ys - crease + 2.0) / 3.5, 0.0, 1.0)[..., None] * half[..., 3:] * min(1.0, 2.5 * u)
    half[..., :3] = half[..., :3] * (1.0 - line) + INK * line
    lay = _ease((u - 0.55) / 0.35)
    cloth = _affine(half, GRIPS["held"], angle=radians(9.0) * lay, sx=1.0 + 0.3 * lay, sy=1.0 - 0.06 * lay)
    done = _affine(folded, GRIPS["folded"], sx=1.0 - 0.2 * (1.0 - lay), sy=1.0 + 0.06 * (1.0 - lay))
    return _mix(cloth, done, _ease((u - 0.62) / 0.3))


def sheet(frame, *pictures) -> np.ndarray:
    count = COLUMNS * ROWS
    w, h = CANVAS[0] // HALF, CANVAS[1] // HALF
    out = np.zeros((h * ROWS, w * COLUMNS, 4), np.float32)
    for i in range(count):
        cell = cv2.resize(frame(i / (count - 1), *pictures), (w, h), interpolation=cv2.INTER_AREA)
        cell[[0, -1]] = 0.0
        cell[:, [0, -1]] = 0.0                            # 格子之間留一圈空的，不會取到隔壁
        out[i // COLUMNS * h:(i // COLUMNS + 1) * h, i % COLUMNS * w:(i % COLUMNS + 1) * w] = cell
    return _straight(out)


def _straight(image: np.ndarray) -> np.ndarray:
    """除回透明度，變成存檔的格式。"""
    alpha = image[..., 3:]
    color = np.where(alpha > 0.002, image[..., :3] / np.maximum(alpha, 0.002), 0.0)
    return (np.clip(np.concatenate([color, alpha], 2), 0, 1) * 255 + 0.5).astype(np.uint8)


def main() -> None:
    held, draped = (_read(ART / f"rin_coat_{name}.png") for name in ("held", "draped"))
    folded = soft(_read(FLAT))
    sheets = {"drop": sheet(drop, draped), "put_on": sheet(put_on, held, draped), "fold": sheet(fold, held, folded)}
    if "--preview" in sys.argv:
        both = np.vstack(list(sheets.values())).astype(np.float32)
        a = both[..., 3:] / 255
        cv2.imencode(".png", both[..., :3] * a + np.array([120, 140, 150]) * (1 - a))[1].tofile(sys.argv[sys.argv.index("--preview") + 1])
        return
    sheets["folded"] = _straight(folded)
    for name, picture in sheets.items():
        cv2.imencode(".png", picture, [cv2.IMWRITE_PNG_COMPRESSION, 9])[1].tofile(ART / f"rin_coat_{name}.png")


if __name__ == "__main__":
    main()
