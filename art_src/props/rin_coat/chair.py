"""凜的外套對折披在餐椅椅背上（NE-709）：掛著的樣子，和她坐下來以後被背壓住的樣子。
畫在椅子貼圖自己的座標裡（chair_left.png 的像素），椅子怎麼縮放外套就怎麼縮放。python art_src/props/rin_coat/chair.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "art/environment/scene_props/ch6_ending"
K, SS = 4, 3                    # 一個椅子像素畫幾格、再放大幾倍描線
W, H, X0, Y0 = 96, 150, -26, -14      # 畫布在椅子貼圖裡的範圍
SHORT = .66                     # 對折以後每一邊只有半件長
LINE, DARK, BASE, LIGHT, PIPE = (7, 8, 30), (14, 16, 55), (31, 31, 78), (43, 42, 92), (176, 20, 120)      # 和 rin_coat_held.png 同一組顏色


def place(q):
    return tuple((np.array([q[0] - .1 * (1 - SHORT) * (q[1] + 8), (q[1] + 8) * SHORT - 8]) - (X0, Y0)) * K * SS)


def smooth(points, closed=True, n=14):
    p = np.array(points, float)
    out = []
    m = len(p)
    for i in range(m if closed else m - 1):
        a, b, c, d = (p[(i + k) % m] if closed else p[min(max(i + k, 0), m - 1)] for k in (-1, 0, 1, 2))
        for t in np.linspace(0, 1, n, endpoint=False):
            out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return [place(q) for q in out]


def cloth(img, outline, folds=(), lights=(), clip_blur=.7):
    """一片布：底色、暗的摺、亮的面、描邊（粗細不均）。"""
    size = img.size
    shape = Image.new("L", size, 0)
    line = smooth(outline)
    ImageDraw.Draw(shape).polygon(line, fill=255)
    face = Image.new("RGB", size, BASE)
    for color, group in ((LIGHT, lights), (DARK, folds)):
        for g in group:
            m = Image.new("L", size, 0)
            ImageDraw.Draw(m).polygon(g, fill=235)
            face.paste(color, (0, 0), m.filter(ImageFilter.GaussianBlur(clip_blur * K * SS / 4)))
    img.paste(face, (0, 0), shape)
    d = ImageDraw.Draw(img)
    for i, (a, b) in enumerate(zip(line, line[1:] + line[:1])):
        w = (1.25 + .45 * np.sin(i * .09)) * K * SS / 2
        d.line([a, b], fill=LINE, width=int(w))
        d.ellipse([b[0] - w / 2, b[1] - w / 2, b[0] + w / 2, b[1] + w / 2], fill=LINE)


def stroke(img, points, color, width):
    d = ImageDraw.Draw(img)
    line = smooth(points, closed=False)
    w = width * K * SS
    for a, b in zip(line, line[1:]):
        d.line([a, b], fill=color, width=int(w))
        d.ellipse([b[0] - w / 2, b[1] - w / 2, b[0] + w / 2, b[1] + w / 2], fill=color)


def crease(a, b, width, bow=0.0):
    """一道摺：兩頭尖、中間粗，稍微彎。"""
    a, b = np.array(a, float), np.array(b, float)
    side = np.array([-(b - a)[1], (b - a)[0]]) / max(1e-6, np.hypot(*(b - a)))
    t = np.linspace(0, 1, 24)[:, None]
    middle, half = a + (b - a) * t + side * bow * 4 * t * (1 - t), side * width * .5 * (4 * t * (1 - t)) ** 1.3
    return [place(q) for q in np.vstack([middle + half, (middle - half)[::-1]])]


def draw(pressed: bool):
    img = Image.new("RGBA", (W * K * SS, H * K * SS), (0, 0, 0, 0))
    # 椅背後面垂下來的那一半：袖子比衣身長，袖口有羅紋
    cloth(img, [(1, 2), (-6, 14), (-9, 40), (-11, 66), (-10, 88), (0, 91), (8, 88), (12, 60), (12, 20)],
          folds=[crease((-2, 18), (-7, 70), 5, 1), crease((-1, 52), (-3, 88), 4), crease((6, 40), (4, 84), 4, -1)], lights=[crease((2, 14), (0, 56), 4, -1), crease((-7, 50), (-7, 82), 2)])
    cloth(img, [(-10, 87), (-9, 99), (0, 101), (7, 98), (8, 87), (0, 90)], folds=[crease((-7, 88), (-5, 100), 4)])
    for x in (-6, -2, 2, 5):
        stroke(img, [(x, 91), (x + .4, 98)], LINE, .45)
    # 前面這一半：蓋住椅背上段，下襬跟著椅背斜；坐下以後被背壓平，下襬擠出橫摺
    s = -5 if pressed else 0
    front = [(0, -4), (14, -8), (38, -5), (45, 2), (49, 26), (54 + s * .4, 52), (57 + s, 74), (46 + s, 80), (30 + s * .5, 78), (16, 82), (9, 78), (7, 50), (2, 20)]
    folds = [crease((13, 0), (22, 58), 6, -2), crease((20, 30), (27, 77), 5, 1), crease((40, 4), (43, 44), 5, 2), crease((36, 40), (45 + s, 77), 6, -2), crease((4, 6), (11, 74), 5, 1),
             crease((30, 14), (24, 36), 3, 1), crease((12, 50), (17, 78), 3)]
    lights = [crease((26, -3), (33, 50), 9, -1), crease((33, 46), (36 + s, 74), 6, 1), crease((8, 10), (15, 44), 4, -1), crease((45, 20), (49, 50), 3)]
    if pressed:
        folds += [crease((9, 54), (34, 64), 5, 2), crease((49, 50), (27, 60), 4, -2), crease((46, 34), (24, 45), 4, 2), crease((8, 36), (22, 42), 3, -1), crease((50, 66), (36, 71), 3)]
        lights += [crease((12, 60), (32, 68), 3, 1), crease((46, 41), (30, 49), 3, 1)]
    cloth(img, front, folds, lights)
    hem = [(9, 76), (16, 80), (30 + s * .5, 76), (46 + s, 78), (57 + s, 72)]
    cloth(img, hem + [(58 + s, 80), (47 + s, 87), (30 + s * .5, 85), (16, 89), (9, 85)], folds=[crease((10, 87), (56 + s, 82), 5)])
    for i in range(9):
        x = 13 + i * (43 + s) / 8.6
        stroke(img, [(x, 80.5 - .2 * i), (x + .5, 85.5 - .25 * i)], LINE, .4)
    stroke(img, [(44.5, 3), (48, 26), (52.5 + s * .4, 52), (55.5 + s, 73)], PIPE, 1.3)      # 拉鍊邊那條桃紅
    stroke(img, [(3, -1), (14, -5.4), (30, -4.2), (42, 1)], LIGHT, .9)      # 披在椅背頂端的那道亮邊
    img = img.resize((W * K, H * K), Image.LANCZOS)
    img.save(OUT / f"rin_coat_chair{'_sat' if pressed else ''}.png")


draw(False)
draw(True)
