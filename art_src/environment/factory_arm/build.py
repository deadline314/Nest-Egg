"""舊廠天花板上的機械臂（NE-638）：滑座、上臂、前臂、檢驗頭四件放在同一張圖，關節都在每件的上緣中間。沒有字。
python art_src/environment/factory_arm/build.py  → art/environment/scene_props/film/factory_arm.png、factory_arm_hunter.png
每件在圖上的位置寫在 game/level/factory_arms.gd 的 PARTS、factory_hunter.gd 的 PARTS。
factory_arm_hunter（NE-707）是還會抓人的那一支：灰白漆、黑黃警示紋、爪子大一號，前臂的油管鼓起來在漏油。
"""
import random
from pathlib import Path

from PIL import Image, ImageDraw

FILM = Path(__file__).resolve().parents[3] / "art/environment/scene_props/film"
K = 4 * 3            # 一個遊戲單位畫 12 像素，最後縮成 5
W, H = 96, 56        # 遊戲單位
LINE = (14, 15, 17, 255)
PAINT, PAINT_LIT, PAINT_DARK = (134, 78, 40, 255), (176, 112, 62, 255), (84, 50, 30, 255)
STEEL, STEEL_LIT, STEEL_DARK = (74, 82, 86, 255), (134, 146, 148, 255), (38, 44, 48, 255)
RUBBER = (24, 27, 30, 255)
HAZARD, OIL = (176, 138, 40, 255), (44, 30, 20, 255)


def poly(points, fill, line=0.7):
    pts = [(x * K, y * K) for x, y in points]
    draw.polygon(pts, fill=fill)
    if line:
        draw.line(pts + pts[:2], fill=LINE, width=int(line * K), joint="curve")


def flat(points, fill):
    poly(points, fill, 0)


def disc(x, y, r, fill, line=0.7):
    if line:
        draw.ellipse([(x - r - line) * K, (y - r - line) * K, (x + r + line) * K, (y + r + line) * K], fill=LINE)
    draw.ellipse([(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K], fill=fill)


def joint(x, y, r):
    disc(x, y, r, STEEL)
    draw.arc([(x - r + 0.6) * K, (y - r + 0.6) * K, (x + r - 0.6) * K, (y + r - 0.6) * K], 190, 320, fill=STEEL_LIT, width=int(0.8 * K))
    disc(x, y, r * 0.42, STEEL_DARK, 0.4)


def chips(x0, y0, x1, y1, count):
    for _ in range(count):   # 掉漆，邊緣多
        x, y = rng.choice([rng.uniform(x0, x0 + 1.2), rng.uniform(x1 - 1.2, x1)]), rng.uniform(y0, y1)
        w, h = rng.uniform(0.5, 1.1), rng.uniform(0.7, 2.4)
        flat([(x - w, y), (x, y - h * 0.6), (x + w * 0.8, y + h * 0.1), (x + w * 0.1, y + h * 0.6)], rng.choice([STEEL_DARK, STEEL, PAINT_DARK]))


for hunter in (False, True):
    image = Image.new("RGBA", (W * K, H * K), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    rng = random.Random(12)
    if hunter:
        PAINT, PAINT_LIT, PAINT_DARK = (150, 152, 144, 255), (204, 206, 196, 255), (92, 94, 92, 255)
    # 滑座：左上角 (0,0)，寬 28 高 14，關節在 (14, 9)
    for x in (5, 23):
        disc(x, 3.2, 2.1, STEEL_DARK)
    poly([(2.5, 3.6), (25.5, 3.6), (24, 8.6), (19, 10.5), (9, 10.5), (4, 8.6)], STEEL)
    flat([(3.4, 4.3), (24.6, 4.3), (24.4, 5.2), (3.6, 5.2)], STEEL_LIT)
    flat([(5, 8), (23, 8), (19, 9.9), (9, 9.9)], STEEL_DARK)
    joint(14, 9, 3.6)

    # 上臂：關節 (42, 6)，往下 38 到 (42, 44)
    poly([(37.2, 6), (46.8, 6), (45.6, 24), (45.2, 44), (38.8, 44), (38.2, 24)], PAINT)
    flat([(38, 7), (39.7, 7), (40.2, 43), (39.4, 43), (38.8, 24)], PAINT_LIT)
    flat([(44.2, 7), (46.1, 7), (45, 24), (44.6, 43), (43.4, 43)], PAINT_DARK)
    chips(38.8, 12, 45.2, 40, 9)
    poly([(46.6, 11), (49.4, 11), (49.4, 25), (46.6, 25)], STEEL_DARK, 0.5)   # 油壓缸
    flat([(47.1, 11.6), (47.8, 11.6), (47.8, 24.4), (47.1, 24.4)], STEEL_LIT)
    poly([(47.4, 25), (48.6, 25), (47.4, 40), (46.2, 40)], STEEL_LIT, 0.4)
    poly([(44, 38.4), (48, 38.4), (48, 41.2), (44, 41.2)], STEEL, 0.4)
    joint(42, 6, 5.2)
    joint(42, 44, 4.2)

    # 前臂：關節 (62, 5)，往下 34 到 (62, 39)
    if hunter:   # 油管：上半截正常，中間鼓起來裂了一道，底下一路是漏下來的油
        draw.line([(65.4 * K, 6 * K), (68 * K, 13 * K), (68 * K, 24 * K), (64 * K, 36 * K)], fill=LINE, width=int(3.0 * K), joint="curve")
        draw.line([(65.4 * K, 6 * K), (68 * K, 13 * K), (68 * K, 24 * K), (64 * K, 36 * K)], fill=(92, 44, 34, 255), width=int(2.0 * K), joint="curve")
    else:
        draw.line([(65.4 * K, 6 * K), (67.4 * K, 14 * K), (66.6 * K, 26 * K), (64 * K, 36 * K)], fill=RUBBER, width=int(1.7 * K), joint="curve")   # 電纜
    poly([(58.4, 5), (65.6, 5), (64.6, 20), (64, 39), (60, 39), (59.4, 20)], PAINT)
    flat([(59, 6), (60.4, 6), (61, 38), (60.6, 38), (60.1, 20)], PAINT_LIT)
    flat([(63.6, 6), (65, 6), (64, 20), (63.5, 38), (62.8, 38)], PAINT_DARK)
    chips(60, 9, 64, 33, 7)
    for y in (14.5, 27):
        poly([(59, y), (65.8, y), (65.6, y + 1.8), (59.2, y + 1.8)], STEEL, 0.4)
    if hunter:
        draw.ellipse([64.2 * K, 14 * K, 71.8 * K, 26 * K], fill=LINE)
        draw.ellipse([64.9 * K, 14.7 * K, 71.1 * K, 25.3 * K], fill=(138, 62, 42, 255))
        draw.ellipse([65.8 * K, 15.8 * K, 68.2 * K, 21 * K], fill=(196, 108, 70, 255))
        flat([(69.0, 19.4), (69.7, 21.4), (69.2, 24.9), (68.3, 24.9), (68.7, 21.6)], OIL)
        for y in (12.4, 25.6):   # 管束
            poly([(65.6, y), (70.4, y), (70.4, y + 1.7), (65.6, y + 1.7)], STEEL_LIT, 0.4)
        flat([(62.6, 28), (64.2, 27.4), (63.8, 38), (62.9, 37)], OIL)
    joint(62, 5, 4.0)
    joint(62, 39, 3.0)

    # 檢驗頭：關節 (84, 4)，鏡頭朝下在 (84, 19)
    poly([(82, 4), (86, 4), (86, 8), (82, 8)], STEEL_DARK)
    poly([(77, 8), (91, 8), (92, 11), (90.4, 18), (77.6, 18), (76, 11)], STEEL)
    flat([(77.4, 8.7), (90.6, 8.7), (91, 10), (77, 10)], STEEL_LIT)
    flat([(77.4, 14.4), (90.8, 14.4), (90.1, 17.5), (77.9, 17.5)], STEEL_DARK)
    poly([(77, 11.2), (80, 11.2), (80, 13.6), (76.7, 13.6)], PAINT, 0.3)
    poly([(88, 11.2), (91, 11.2), (91.3, 13.6), (88, 13.6)], PAINT, 0.3)
    disc(84, 17.4, 3.6, STEEL_DARK)
    disc(84, 17.8, 2.4, (10, 14, 18, 255), 0.3)
    if hunter:   # 黑黃警示紋、大一號的夾爪
        for i in range(5):
            flat([(77.6 + i * 2.8, 10.4), (79.0 + i * 2.8, 10.4), (78.0 + i * 2.8, 13.8), (76.6 + i * 2.8, 13.8)], HAZARD if i % 2 == 0 else LINE)
        for side in (-1, 1):
            poly([(84 + side * a, b) for a, b in ((6.0, 16.6), (9.2, 15.6), (11.2, 21), (10.2, 27), (4.4, 32.4), (3.4, 31.2), (7.2, 25.6), (7.6, 21.4))], STEEL, 0.6)
            flat([(84 + side * a, b) for a, b in ((8.6, 16.6), (10.4, 21), (9.5, 26.4), (8.8, 26.2), (9.2, 21.2))], STEEL_LIT)
            flat([(84 + side * a, b) for a, b in ((3.8, 31.2), (7.4, 26.4), (8.6, 27.2), (4.4, 31.8))], STEEL_DARK)
            disc(84 + side * 7.4, 17.4, 1.5, STEEL_DARK, 0.4)
    else:
        for side in (-1, 1):   # 兩根夾爪
            x = 84 + side * 6.2
            poly([(x - 1.1, 17.6), (x + 1.1, 17.6), (x + 1.1 + (0.6 if side > 0 else -0.8), 22), (x - side * 1.7, 25.4), (x - 1.1 + (0.8 if side > 0 else -0.6), 22)], STEEL_DARK, 0.45)
    joint(84, 4, 2.7)
    image.resize((W * 5, H * 5), Image.LANCZOS).save(FILM / ("factory_arm_hunter.png" if hunter else "factory_arm.png"))
