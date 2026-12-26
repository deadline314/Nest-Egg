"""玻璃邊緣進場短片（NE-638）：雲海（左右接得起來的一條）與玻璃電梯廂（人後面一片、人前面一片）。都沒有字。
python art_src/environment/film_lift/build.py  → art/environment/scene_props/film/cloud_sea.png、lift_back.png、lift_front.png
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[3] / "art/environment/scene_props/film"
OVER = 3
SEA = (1024, 320)
LIFT = (336, 448)   # 遊戲裡 84×112
LINE = (15, 16, 21)
STEEL = (44, 51, 62)
EDGE = (112, 126, 142)
RUST = (150, 72, 36)


def sea():
    """雲頂一團一團疊起來：每團上面受光、下面是影，左右邊緣接得起來。底下整片實心，遊戲裡往下接同一個顏色。"""
    rng = random.Random(638)
    w, h = SEA[0] * OVER, SEA[1] * OVER
    image = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    rows = [(0.34, 0.20, (255, 255, 255), (205, 213, 226)), (0.50, 0.17, (236, 240, 247), (184, 194, 212)), (0.70, 0.15, (214, 221, 233), (166, 178, 199))]
    for level, size, lit, dark in rows:
        base = h * level
        puffs = []
        x = 0.0
        while x < w:
            swell = 0.55 + 0.45 * math.sin(x / w * math.tau * 2 + level * 9) * math.sin(x / w * math.tau * 3 + 1.3)
            r = h * size * rng.uniform(0.55, 1.0) * (0.6 + 0.7 * swell)
            puffs.append((x, base - r * rng.uniform(0.1, 0.5) * swell, r))
            x += r * rng.uniform(0.55, 0.95)
        draw.rectangle([0, base, w, h], fill=dark)
        for shift in (-w, 0, w):
            for px, py, r in puffs:
                draw.ellipse([px + shift - r, py - r * 0.92, px + shift + r, py + r * 0.92], fill=lit)
        # 影子：同一團往右下移，留下左上的亮面
        for shift in (-w, 0, w):
            for px, py, r in puffs:
                k = r * 0.9
                draw.ellipse([px + shift - k + r * 0.16, py - k * 0.8 + r * 0.5, px + shift + k + r * 0.16, py + k + r * 0.5], fill=dark)
        for shift in (-w, 0, w):
            for px, py, r in puffs:
                a = 200 + (px * 7 % 50)
                draw.arc([px + shift - r * 0.72, py - r * 0.66, px + shift + r * 0.72, py + r * 0.66], a, a + 38 + (px * 3 % 30), fill=dark, width=max(3, int(r * 0.05)))
    return image.resize(SEA, Image.LANCZOS)


def bar(draw, box, fill=STEEL, light=EDGE, side="left"):
    draw.rectangle(box, fill=fill, outline=LINE, width=OVER * 2)
    x0, y0, x1, y1 = box
    if side == "left":
        draw.rectangle([x0 + OVER * 2, y0 + OVER * 2, x0 + OVER * 4, y1 - OVER * 2], fill=light)
    elif side == "top":
        draw.rectangle([x0 + OVER * 2, y0 + OVER * 2, x1 - OVER * 2, y0 + OVER * 4], fill=light)


def bolts(draw, points):
    for x, y in points:
        r = OVER * 2.4
        draw.ellipse([x - r, y - r, x + r, y + r], fill=(22, 25, 31))
        draw.ellipse([x - r * 0.4, y - r * 0.7, x + r * 0.3, y], fill=(120, 132, 146))


def rust(draw, rng, x, y, length):
    for i in range(3):
        dx = rng.uniform(-3, 2) * OVER
        draw.line([(x + dx, y), (x + dx + rng.uniform(-2, 2), y + length * rng.uniform(0.4, 1.0))], fill=RUST, width=OVER * rng.choice((1, 2)))


def lift():
    rng = random.Random(63)
    w, h = LIFT[0] * OVER, LIFT[1] * OVER
    s = OVER
    back = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(back)
    # 後面的玻璃：淡淡一層，外面看得到
    glass = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(glass).rectangle([22 * s, 46 * s, w - 22 * s, h - 40 * s], fill=(64, 84, 104, 70))
    back.alpha_composite(glass)
    for x in (112, 218):
        bar(d, [x * s, 46 * s, (x + 7) * s, h - 40 * s])
    bar(d, [22 * s, 268 * s, w - 22 * s, 280 * s], side="top")   # 扶手
    for x in (60, 165, 270):
        bar(d, [x * s, 280 * s, (x + 6) * s, h - 40 * s])
    # 頂燈
    d.rectangle([92 * s, 46 * s, 244 * s, 56 * s], fill=(255, 226, 176), outline=LINE, width=2 * s)

    front = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    shine = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shine)
    for x, wide in ((40, 26), (76, 9), (236, 34)):
        sd.polygon([(x * s, (h / s - 60) * s), ((x + wide) * s, (h / s - 60) * s), ((x + wide + 60) * s, 60 * s), ((x + 60) * s, 60 * s)], fill=(190, 214, 232, 26))
    clip = Image.new("L", (w, h), 0)
    ImageDraw.Draw(clip).rectangle([22 * s, 46 * s, w - 22 * s, h - 40 * s], fill=255)
    front.paste(shine, (0, 0), Image.composite(shine.getchannel("A"), Image.new("L", (w, h), 0), clip))
    f = ImageDraw.Draw(front)
    # 車頂、纜繩座
    bar(f, [140 * s, 2 * s, 196 * s, 18 * s], fill=(36, 41, 50), side="top")
    f.polygon([(16 * s, 46 * s), (30 * s, 16 * s), ((LIFT[0] - 30) * s, 16 * s), ((LIFT[0] - 16) * s, 46 * s)], fill=(52, 60, 72), outline=LINE, width=2 * s)
    f.line([(32 * s, 20 * s), ((LIFT[0] - 32) * s, 20 * s)], fill=EDGE, width=2 * s)
    bar(f, [10 * s, 38 * s, (LIFT[0] - 10) * s, 48 * s], side="top")
    # 兩根柱子
    for x in (10, LIFT[0] - 24):
        bar(f, [x * s, 46 * s, (x + 14) * s, (LIFT[1] - 36) * s])
        bolts(f, [((x + 8) * s, y * s) for y in (60, 150, 240, 330, 396)])
        rust(f, rng, (x + 9) * s, 64 * s, 34 * s)
        rust(f, rng, (x + 9) * s, 244 * s, 40 * s)
    # 底座：防滑邊與黃黑條已經磨掉一半
    bar(f, [4 * s, (LIFT[1] - 40) * s, (LIFT[0] - 4) * s, (LIFT[1] - 16) * s], fill=(50, 57, 68), side="top")
    for i in range(13):
        x = 22 + i * 23
        if rng.random() < 0.25:
            continue
        f.polygon([(x * s, 428 * s), ((x + 10) * s, 428 * s), ((x + 17) * s, 418 * s), ((x + 7) * s, 418 * s)], fill=(146, 92, 40))
    f.polygon([(40 * s, 432 * s), ((LIFT[0] - 40) * s, 432 * s), ((LIFT[0] - 70) * s, 446 * s), (70 * s, 446 * s)], fill=(30, 34, 42), outline=LINE, width=2 * s)
    return [x.resize(LIFT, Image.LANCZOS) for x in (back, front)]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    sea().save(OUT / "cloud_sea.png")
    for name, picture in zip(("lift_back", "lift_front"), lift()):
        picture.save(OUT / f"{name}.png")


if __name__ == "__main__":
    main()
