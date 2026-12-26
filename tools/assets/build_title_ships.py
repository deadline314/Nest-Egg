"""主選單天上的兩艘船（NE-674）：大貨船與巡邏艇，平塗色塊、邊緣不齊，和底圖同一種畫法。

用法（專案根目錄）：python tools/assets/build_title_ships.py [--check <預覽圖>]
輸出 art/title/freighter.png、freighter_b.png（同一種船、不同的貨）、art/title/patrol.png（透明，都朝左；1920×1080 的畫面上一比一）。
"""

import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, map_coordinates

OUT = Path(__file__).resolve().parents[2] / "art/title"
S = 3  # 先畫三倍大再縮小
INK = (3, 9, 11)
LIT = (176, 172, 140)
CREAM = (236, 208, 150)


class Board:
    def __init__(self, width, height, seed):
        self.size = (width, height)
        self.image = Image.new("RGBA", (width * S, height * S))
        self.draw = ImageDraw.Draw(self.image)
        self.rng = np.random.default_rng(seed)

    def poly(self, points, color):
        self.draw.polygon([(x * S, y * S) for x, y in points], fill=color)

    def box(self, x, y, w, h, color):
        j = self.rng.uniform(-1.2, 1.2, 4)
        self.poly([(x, y + j[0]), (x + w, y + j[1]), (x + w + j[2], y + h), (x + j[3], y + h)], color)

    def line(self, points, color, width=1.0):
        self.draw.line([(x * S, y * S) for x, y in points], fill=color, width=max(1, round(width * S)), joint="curve")

    def dry(self, x0, y0, x1, y1, color, width=1.4, gap=0.3):
        """受光的邊：一段一段、有粗有細，不是一條直線。"""
        length = float(np.hypot(x1 - x0, y1 - y0))
        at = 0.0
        while at < length:
            run = self.rng.uniform(10, 60)
            if self.rng.random() > gap:
                a, b = at / length, min(1.0, (at + run) / length)
                shade = self.rng.uniform(0.35, 1.0)
                tint = tuple(int(INK[i] + (color[i] - INK[i]) * shade) for i in range(3))
                self.line([(x0 + (x1 - x0) * a, y0 + (y1 - y0) * a), (x0 + (x1 - x0) * b, y0 + (y1 - y0) * b)], tint, width * self.rng.uniform(0.5, 1.2))
            at += run

    def finish(self):
        pixels = np.asarray(self.image).astype(np.float32)
        h, w = pixels.shape[:2]
        # 邊緣像筆刷：整張圖照一片細雜訊微微錯開
        shift = [gaussian_filter(self.rng.standard_normal((h, w)), 5) * 26 for _ in range(2)]
        rows, cols = np.mgrid[0:h, 0:w].astype(np.float32)
        pixels[..., :3] *= (pixels[..., 3:] / 255)
        moved = np.dstack([map_coordinates(pixels[..., i], [rows + shift[0], cols + shift[1]], order=1) for i in range(4)])
        # 平塗裡的刷痕
        grain = gaussian_filter(self.rng.standard_normal((h, w)), (5, 16)) * 7
        moved[..., :3] *= (1 + np.clip(grain, -0.13, 0.13))[..., None]
        small = moved.reshape(h // S, S, w // S, S, 4).mean(axis=(1, 3))
        alpha = np.maximum(small[..., 3:], 1e-3) / 255
        small[..., :3] /= alpha
        return Image.fromarray(np.clip(small, 0, 255).astype(np.uint8), "RGBA")


def freighter(seed):
    b = Board(1980, 330, seed)
    r = b.rng
    top, keel = 30, 176
    # 上層：甲板上的東西只剩剪影，多半在畫面外
    for x, w, h in [(420, 90, 16), (640, 150, 22), (900, 60, 12), (1080, 210, 20), (1400, 120, 24), (1610, 70, 30)]:
        b.box(x, top - h, w, h + 4, INK)
    # 船身
    b.poly([(34, 118), (96, 74), (250, top + 6), (420, top), (1760, top), (1872, top + 22), (1930, 92), (1938, 140), (1880, 164), (1500, keel), (300, keel), (120, 160)], (8, 21, 24))
    b.poly([(34, 118), (96, 74), (250, top + 6), (330, top + 3), (300, 112), (120, 128)], (13, 30, 33))   # 船頭斜面
    b.poly([(120, 128), (300, 112), (1880, 116), (1938, 140), (1880, 164), (1500, keel), (300, keel), (120, 160)], (5, 14, 17))   # 船腹
    x = 330.0
    while x < 1850:   # 外板：大小不一，偶爾一塊顏色不同
        w = r.uniform(46, 128)
        tint = [(10, 25, 28), (7, 19, 22), (14, 29, 30), (17, 27, 26), (9, 23, 27)][r.integers(5)]
        b.box(x, top + 5 + r.uniform(0, 5), w - 3, 74 + r.uniform(-8, 4), tint)
        if r.random() < 0.35:
            b.box(x + w * 0.2, top + 24 + r.uniform(0, 20), w * 0.3, 12, INK)
        x += w
    for x in range(360, 1880, 96):   # 肋骨
        b.poly([(x, 112), (x + 9, 112), (x + 15, keel), (x + 2, keel)], (10, 24, 27))
    b.dry(110, 72, 260, top + 7, LIT, 1.6, 0.2)
    b.dry(36, 118, 98, 74, LIT, 1.4, 0.25)
    b.dry(300, 112, 1880, 116, (70, 84, 76), 1.1, 0.45)
    # 駕駛艙：船頭下面一排小窗
    b.poly([(150, 150), (330, 146), (318, 186), (190, 184)], (11, 26, 29))
    for i in range(9):
        if i not in (3, 7):
            b.box(188 + i * 13, 160, 8, 7, CREAM if i in (0, 1, 5) else (128, 116, 86))
    b.dry(152, 150, 330, 146, LIT, 1.0, 0.4)
    # 吊在肚子下面的貨櫃：兩層，有空位
    x = 380.0
    while x < 1560:
        w = r.uniform(70, 116)
        if r.random() < 0.8:
            rows = 1 if r.random() < 0.34 else 2
            for row in range(rows):
                h = 36
                y = keel + 5 + row * (h + 3)
                tint = [(16, 33, 35), (11, 25, 28), (27, 26, 24), (22, 33, 31), (13, 30, 34), (33, 29, 25)][r.integers(6)]
                b.box(x, y, w - 5, h, tint)
                for k in range(int(w // 13)):   # 波浪板
                    b.line([(x + 7 + k * 13, y + 3), (x + 7 + k * 13, y + h - 3)], tuple(int(c * 0.76) for c in tint), 1.3)
                b.dry(x, y + h, x + w - 6, y + h, (64, 76, 68), 1.0, 0.55)
            b.line([(x + 8, keel - 4), (x + 8, keel + 6)], INK, 2)
            b.line([(x + w - 14, keel - 4), (x + w - 14, keel + 6)], INK, 2)
        x += w
    # 吊臂與垂下來的鋼索
    for x, long in [(350, 86), (764, 118), (1168, 104), (1574, 96)]:
        b.box(x, keel - 6, 9, long, INK)
        b.box(x - 12, keel + long - 14, 34, 6, INK)
    for x0, x1, sag in [(350, 480, 118), (1168, 1290, 128), (1580, 1716, 92)]:
        t = np.linspace(0, 1, 16)
        b.line([(x0 + (x1 - x0) * u, keel + sag * 4 * u * (1 - u) * 0.8 + 20 * u) for u in t], INK, 1.6)
    # 推進器：船尾下面三具
    for x, s in [(1596, 1.0), (1706, 1.12), (1822, 0.92)]:
        w, h = 82 * s, 62 * s
        b.poly([(x, 158), (x + w, 156), (x + w + 10, 158 + h * 0.6), (x + w - 6, 158 + h), (x + 8, 160 + h), (x - 8, 160 + h * 0.55)], (12, 27, 30))
        for k in range(5):
            b.box(x + 10 + k * w * 0.17, 160 + h * 0.45, w * 0.09, h * 0.42, INK)
        b.poly([(x + 10, 159 + h), (x + w - 8, 157 + h), (x + w - 16, 164 + h), (x + 18, 166 + h)], (104, 116, 98))
        b.dry(x, 160, x + w, 158, LIT, 1.0, 0.45)
    for x in (70, 236, 1886):   # 天線
        b.line([(x, 150), (x - 3, 150 + r.uniform(34, 62))], INK, 1.8)
    return b.finish()


def patrol():
    b = Board(330, 132, 9)
    b.poly([(250, 40), (300, 12), (318, 12), (306, 58), (262, 64)], (10, 24, 27))   # 尾翼
    b.poly([(14, 66), (66, 42), (150, 34), (262, 42), (306, 58), (292, 78), (210, 92), (92, 92), (34, 82)], (9, 22, 25))
    b.poly([(34, 82), (92, 74), (292, 72), (292, 78), (210, 92), (92, 92)], INK)
    b.poly([(40, 60), (72, 46), (112, 44), (104, 60), (52, 66)], (30, 44, 44))   # 艙罩
    b.line([(46, 62), (72, 49), (108, 47)], CREAM, 1.6)
    for x, w in [(118, 66), (206, 60)]:   # 兩具風扇
        b.poly([(x, 28), (x + w, 26), (x + w + 4, 40), (x + w - 6, 48), (x + 4, 48), (x - 5, 40)], (13, 30, 33))
        b.box(x + 6, 40, w - 12, 5, INK)
        b.dry(x, 28, x + w, 26, LIT, 1.4, 0.1)
    b.dry(16, 66, 66, 42, LIT, 1.4, 0.1)
    b.line([(92, 76), (288, 73)], (44, 60, 58), 1.2)
    b.poly([(70, 90), (104, 90), (98, 108), (78, 108)], INK)   # 探照燈座
    b.box(76, 104, 24, 5, CREAM)
    b.line([(168, 90), (172, 112)], INK, 1.6)
    b.line([(300, 14), (312, 2)], INK, 1.4)
    return b.finish()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", type=Path)
    args = parser.parse_args()
    big, other, small = freighter(41), freighter(66), patrol()
    big.save(OUT / "freighter.png")
    other.save(OUT / "freighter_b.png")
    small.save(OUT / "patrol.png")
    if args.check:
        city = Image.open(OUT / "city.webp").convert("RGB").resize((1920, 1080))
        city.paste(big, (0, -20), big)
        city.paste(small, (1200, 480), small)
        near = city.crop((1180, 460, 1560, 640)).resize((1140, 540))
        sheet = Image.new("RGB", (1920, 1300))
        sheet.paste(city.crop((0, 0, 1920, 760)), (0, 0))
        sheet.paste(near, (0, 760))
        sheet.save(args.check)


if __name__ == "__main__":
    main()
