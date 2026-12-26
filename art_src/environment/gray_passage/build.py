"""灰道後牆上的鐵柵窗（NE-638）：水泥窗框、鐵柵、底下的水痕。中間是空的，後面的走道由 game/level/gray_passage.gd 畫。沒有字。
python art_src/environment/gray_passage/build.py  → art/environment/scene_props/film/gray_grille.png
開口在圖上的位置寫在 gray_passage.gd 的 OPENING。
"""
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[3] / "art/environment/scene_props/film/gray_grille.png"
K = 8                # 一個遊戲單位畫 8 像素，最後縮成 4
W, H = 172, 120      # 遊戲單位
X0, Y0, X1, Y1 = 10, 10, 162, 92   # 開口
LINE = (9, 10, 11, 255)
STONE, LIT, DARK = (58, 58, 57, 255), (86, 85, 81, 255), (37, 38, 39, 255)
IRON, IRON_LIT, IRON_DARK = (34, 33, 33, 255), (74, 68, 62, 255), (17, 17, 18, 255)
RUST = (82, 50, 32, 255)
rng = random.Random(5)
image = Image.new("RGBA", (W * K, H * K), (0, 0, 0, 0))
draw = ImageDraw.Draw(image)


def poly(points, fill, line=0.0):
    pts = [(x * K, y * K) for x, y in points]
    draw.polygon(pts, fill=fill)
    if line:
        draw.line(pts + pts[:2], fill=LINE, width=max(1, int(line * K)), joint="curve")


def rough(x0, y0, x1, y1, fill, line=0.8, chip=0.7):
    """邊緣有一點缺角的石塊，不是尺畫的方塊。"""
    top = [(x0 + (x1 - x0) * i / 5 + (rng.uniform(-1, 1) if 0 < i < 5 else 0), y0 + rng.uniform(0, chip)) for i in range(6)]
    low = [(x1 - (x1 - x0) * i / 5 + (rng.uniform(-1, 1) if 0 < i < 5 else 0), y1 - rng.uniform(0, chip)) for i in range(6)]
    poly(top + low, fill, line)
    return top


# 水痕：從窗台往下，先畫，窗台蓋在上面
stain = Image.new("RGBA", image.size, (0, 0, 0, 0))
pen = ImageDraw.Draw(stain)
for _ in range(15):
    x, w, h = rng.uniform(8, 164), rng.uniform(1.0, 4.5), rng.uniform(6, 20)
    for i in range(12):
        t = i / 12
        pen.rectangle([(x - w * (1 - t * 0.6) / 2) * K, (98 + h * t) * K, (x + w * (1 - t * 0.6) / 2) * K, (98 + h * (t + 0.09)) * K], fill=(8, 8, 9, int(105 * (1 - t))))
image.alpha_composite(stain.filter(ImageFilter.GaussianBlur(K * 0.7)))
draw = ImageDraw.Draw(image)

# 窗洞裡的深度：上緣和兩側往裡暗
shade = Image.new("RGBA", image.size, (0, 0, 0, 0))
pen = ImageDraw.Draw(shade)
for i in range(14 * K):
    a = int(215 * (1 - i / (14 * K)) ** 1.6)
    pen.line([((X0 * K) + i, Y0 * K), ((X0 * K) + i, Y1 * K)], fill=(0, 0, 0, a))
    pen.line([((X1 * K) - i, Y0 * K), ((X1 * K) - i, Y1 * K)], fill=(0, 0, 0, a))
image.alpha_composite(shade)
draw = ImageDraw.Draw(image)

# 鐵柵：直的九根，兩根橫的
for y in (Y0 + 33.7, Y1 - 13):
    poly([(X0 - 1, y), (X1 + 1, y), (X1 + 1, y + 2.6), (X0 - 1, y + 2.6)], IRON, 0.5)
    poly([(X0, y + 0.4), (X1, y + 0.4), (X1, y + 0.9), (X0, y + 0.9)], IRON_LIT)
for i in range(1, 10):
    x = X0 + (X1 - X0) * i / 10 + rng.uniform(-0.35, 0.35)
    bend = rng.uniform(-0.8, 0.8)
    mid = (Y0 + Y1) / 2
    poly([(x - 1.0, Y0 - 1), (x + 1.0, Y0 - 1), (x + 1.0 + bend, mid), (x + 1.0, Y1 + 1), (x - 1.0, Y1 + 1), (x - 1.0 + bend, mid)], IRON, 0.5)
    poly([(x - 0.7, Y0), (x - 0.2, Y0), (x - 0.2 + bend, mid), (x - 0.2, Y1), (x - 0.7, Y1), (x - 0.7 + bend, mid)], IRON_LIT)
    for y in (Y0 + 35, Y1 - 11.7):   # 鉚接的箍
        poly([(x - 1.9, y - 2), (x + 1.9, y - 2), (x + 1.9, y + 2), (x - 1.9, y + 2)], IRON_DARK, 0.4)
        poly([(x - 1.4, y - 1.6), (x + 1.4, y - 1.6), (x + 1.4, y - 1.0), (x - 1.4, y - 1.0)], RUST)

# 窗框：上面一根過梁、兩側各四塊、下面一條窗台
for x0, x1 in ((2, X0 + 0.5), (X1 - 0.5, 170)):
    y = Y0 - 1
    for h in (24, 18, 23, 19):
        rough(x0 + rng.uniform(0, 1.2), y, x1 - rng.uniform(0, 0.6), y + h, rng.choice([STONE, STONE, DARK]))
        poly([(x0 + 2, y + 1.4), (x1 - 2, y + 1.4), (x1 - 2.4, y + 2.2), (x0 + 2, y + 2.4)], LIT)
        y += h
top = rough(0.8, 1, 171.2, Y0 + 0.5, STONE, chip=1.2)
poly([(3, 2.4), (169, 2.6), (168, 3.6), (4, 3.5)], LIT)
poly([(2, Y0 - 1.4), (170, Y0 - 1.2), (170, Y0 + 0.2), (2, Y0)], DARK)
rough(0.6, Y1 - 0.5, 171.4, Y1 + 8, STONE, chip=1.0)
poly([(2, Y1 + 0.4), (170, Y1 + 0.5), (169, Y1 + 1.6), (3, Y1 + 1.5)], LIT)
poly([(2, Y1 + 5.6), (170, Y1 + 5.6), (170, Y1 + 7.2), (2, Y1 + 7.2)], DARK)
for _ in range(26):    # 缺角與坑
    x, y = rng.uniform(4, 168), rng.choice([rng.uniform(4, 9), rng.uniform(Y1 + 2, Y1 + 7)])
    r = rng.uniform(0.5, 1.5)
    poly([(x - r, y), (x - r * 0.2, y - r * 0.6), (x + r, y - r * 0.1), (x + r * 0.3, y + r * 0.6)], DARK)

image.resize((W * 4, H * 4), Image.LANCZOS).save(OUT)
