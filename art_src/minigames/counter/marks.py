"""阿勇親手寫的那個大字與簽名（NE-614）：一筆一筆用粗筆畫出來，不是印刷字。三種語言各一張。

執行：python art_src/minigames/counter/marks.py  → art/minigames/counter/paid_{zh,ja,en}.png
座標是 100×100 的字格；一筆＝(粗細, 點…)。紙（slip_front.png）上筆壓破的那一道，墨水讓開，看得到破口。
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[3] / "art/minigames/counter"
S = 7            # 字格 1 單位＝幾個像素
WATER = [(10, (12, 13), (23, 24)), (10, (5, 37), (18, 47)), (9, (7, 86), (15, 76), (27, 60))]
QING = WATER + [
    (9, (39, 19), (62, 16), (88, 14)), (9, (43, 32), (64, 30), (84, 29)), (9.5, (64, 4), (63, 26), (63, 44)),
    (10.5, (31, 47), (60, 43), (96, 41)), (9, (46, 55), (45, 78), (36, 98)),
    (10.5, (47, 55), (66, 52), (83, 52), (83, 74), (82, 95), (71, 88)), (8, (48, 67), (80, 65)), (8, (47, 79), (80, 77))]
SAI = WATER + [
    (9, (63, 3), (65, 16)), (10, (34, 21), (64, 18), (94, 17)), (9.5, (81, 23), (65, 42), (35, 55)), (10.5, (45, 25), (64, 42), (96, 54)),
    (9, (48, 57), (47, 77), (37, 98)), (10.5, (80, 56), (81, 76), (80, 101)), (8, (49, 68), (79, 66)), (8, (48, 80), (79, 78))]
YONG = [(8, (28, 9), (54, 7), (72, 8), (53, 24)), (8, (41, 17), (59, 28)), (8, (26, 35), (25, 50), (24, 63)),
        (8.5, (26, 35), (52, 32), (77, 33), (76, 48), (75, 63)), (7, (27, 48), (75, 46)), (7, (51, 33), (50, 61)), (7, (25, 62), (75, 60)),
        (9, (16, 75), (50, 71), (83, 70), (80, 88), (74, 98), (63, 92)), (8.5, (51, 62), (47, 80), (20, 100))]
PAID = [[(12, (14, 8), (13, 50), (12, 94)), (12, (13, 9), (44, 6), (62, 24), (46, 45), (14, 50))],
        [(12, (40, 6), (24, 50), (4, 95)), (12, (40, 6), (56, 48), (74, 96)), (10, (18, 64), (64, 61))],
        [(12, (24, 7), (23, 50), (22, 95))],
        [(12, (14, 7), (13, 50), (12, 95)), (12.5, (10, 9), (48, 10), (72, 46), (52, 84), (11, 95))]]
SIGN_EN = [(8, (4, 10), (20, 40)), (8, (42, 6), (22, 44), (8, 84)), (8, (62, 44), (46, 48), (46, 66), (62, 68), (70, 52), (60, 44)),
           (8, (82, 44), (82, 68)), (8, (82, 50), (96, 42), (102, 52), (102, 69)),
           (8, (138, 48), (122, 44), (116, 58), (126, 68), (138, 58)), (8, (138, 44), (138, 80), (126, 94), (112, 86)), (6, (0, 108), (70, 102), (150, 105))]


def spline(points, steps=26):
    p = [np.array(points[0], float)] + [np.array(q, float) for q in points] + [np.array(points[-1], float)]
    if len(points) == 2:
        return [p[1] + (p[2] - p[1]) * t for t in np.linspace(0, 1, steps)]
    out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1:i + 3]
        for t in np.linspace(0, 1, steps, endpoint=i == len(p) - 3):
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return out


def draw(placed, width, height, seed):
    """placed：[(筆畫, 左上角, 放大倍率)]。"""
    rng = np.random.default_rng(seed)
    big = Image.new("L", (width * S, height * S))
    pen = ImageDraw.Draw(big)
    dry = np.zeros((height * S, width * S))
    for strokes, at, size in placed:
        for stroke in strokes:
            line = spline(stroke[1:])
            n = len(line)
            for i, q in enumerate(line):
                t = i / (n - 1)
                press = 1.12 - 0.34 * np.sin(np.pi * min(t * 1.25, 1)) + 0.1 * (t < 0.1) - 0.3 * max(0, t - 0.82) / 0.18
                r = stroke[0] * size * press * S * 0.5 * (1 + rng.normal(0, 0.018))
                x, y = (q * size + at + rng.normal(0, 0.10, 2)) * S
                pen.ellipse([x - r, y - r * 0.86, x + r, y + r * 0.86], fill=255)
            # 收筆前墨水不夠，露出一絲一絲的紙
            q0, q1 = line[int(n * 0.55)], line[-1]
            along = (q1 - q0) / max(np.linalg.norm(q1 - q0), 1e-6)
            for _ in range(5):
                side = rng.uniform(-0.36, 0.36) * stroke[0] * size
                a = (q0 * size + at + (q1 - q0) * size * rng.uniform(0.2, 0.6) + np.array([-along[1], along[0]]) * side) * S
                b = (q1 * size + at + np.array([-along[1], along[0]]) * side) * S
                m = Image.new("L", big.size)
                ImageDraw.Draw(m).line([tuple(a), tuple(b)], fill=int(rng.uniform(60, 150)), width=max(2, int(S * 0.45)))
                dry = np.maximum(dry, np.array(m))
    # 邊緣滲進紙裡：不均勻
    grain = np.array(Image.fromarray((rng.random((height * S // 5, width * S // 5)) * 255).astype("uint8")).resize(big.size, Image.BICUBIC), float) / 255
    soft = np.array(big.filter(ImageFilter.GaussianBlur(S * 0.42)), float) / 255
    ink = np.clip((soft - 0.34 - grain * 0.3) * 5, 0, 1)
    fine = np.array(Image.fromarray((rng.random((height * S // 2, width * S // 2)) * 255).astype("uint8")).resize(big.size, Image.BICUBIC), float) / 255
    ink *= 0.9 + 0.1 * fine
    ink *= 1 - dry / 255 * 0.8
    rgba = np.zeros((height * S, width * S, 4), "uint8")
    rgba[..., :3] = (26, 27, 38)
    rgba[..., 3] = (ink * 238).astype("uint8")
    return Image.fromarray(rgba).resize((width * S // 2, height * S // 2), Image.LANCZOS)


# 紙上那道破口走哪裡（slip_front.png 的像素）。
TEAR = [(345, 763), (357, 758), (366, 760), (376, 753), (393, 751)]


def tear():
    """破口換成這張字的像素；字在紙上的範圍和 CounterScreen.MARK 一樣（紙 184×239、原點在中心、一格 4 像素）。"""
    left, top, wide = (-67 + 92) * 4, (24 + 119.5) * 4, 140 * 4
    size = (184 * S // 2, 122 * S // 2)
    k = size[0] / wide
    mask = Image.new("L", size)
    ImageDraw.Draw(mask).line([((x - left) * k, (y - top) * k) for x, y in TEAR], fill=255, width=round(7 * k), joint="curve")
    return np.array(mask.filter(ImageFilter.GaussianBlur(0.8)), float) / 255


def save(image, name):
    rgba = np.array(image)
    rgba[..., 3] = (rgba[..., 3] * (1 - tear() * 0.92)).astype("uint8")
    Image.fromarray(rgba).save(OUT / name)


def main():
    at = lambda x, y: np.array([x, y], float)
    save(draw([(QING, at(8, 8), 1.0), (YONG, at(122, 62), 0.5)], 184, 122, 3), "paid_zh.png")
    save(draw([(SAI, at(8, 8), 1.0), (YONG, at(122, 62), 0.5)], 184, 122, 5), "paid_ja.png")
    save(draw([(PAID[0], at(4, 12), 0.62), (PAID[1], at(40, 13), 0.62), (PAID[2], at(82, 11), 0.62), (PAID[3], at(104, 12), 0.62),
          (SIGN_EN, at(100, 80), 0.36)], 184, 122, 7), "paid_en.png")


main()
