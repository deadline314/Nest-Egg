"""裝卸場進場短片裡被水沖出來的紙箱（NE-638）：六種，排成一列，每格一樣大。沒有字，邊線與上色刻意畫得不平均。
python art_src/environment/flood_cartons/build.py  → art/environment/scene_props/film/flood_cartons.png
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[3] / "art/environment/scene_props/film/flood_cartons.png"
CELL = (112, 88)   # 一格（輸出像素）；遊戲裡縮成四分之一
OVER = 4           # 先畫四倍大再縮，線條才不會有鋸齒
LINE = (30, 21, 17)
CARD = [(154, 112, 70), (140, 99, 62), (164, 124, 82)]
TAPE = (176, 158, 120)


def wobble(rng, a, b, sway):
    """一條手畫的線：中間略彎，每段粗細不同。"""
    points = []
    bend = rng.uniform(-sway, sway)
    length = math.dist(a, b)
    nx, ny = (b[1] - a[1]) / max(length, 1), (a[0] - b[0]) / max(length, 1)
    steps = 9
    for i in range(steps + 1):
        t = i / steps
        off = bend * math.sin(t * math.pi) + rng.uniform(-0.35, 0.35) * sway * 0.4
        points.append((a[0] + (b[0] - a[0]) * t + nx * off, a[1] + (b[1] - a[1]) * t + ny * off))
    return points


def outline(draw, rng, corners, width, color=LINE):
    for i, a in enumerate(corners):
        line = wobble(rng, a, corners[(i + 1) % len(corners)], 5)
        for p, q in zip(line, line[1:]):
            draw.line([p, q], fill=color, width=max(2, round(width * rng.uniform(0.6, 1.25))))


def shade(color, amount):
    return tuple(max(0, min(255, round(c * amount))) for c in color)


def face(image, rng, corners, color, wet_from, wet):
    """一個面：底色、紙的紋路、從底下泡上來的水痕（邊緣高高低低）。"""
    mask = Image.new("L", image.size, 0)
    ImageDraw.Draw(mask).polygon(corners, fill=255)
    paint = Image.new("RGB", image.size, color)
    draw = ImageDraw.Draw(paint)
    left, right = min(p[0] for p in corners), max(p[0] for p in corners)
    top, bottom = min(p[1] for p in corners), max(p[1] for p in corners)
    for _ in range(26):
        x, y = rng.uniform(left, right), rng.uniform(top, bottom)
        draw.line([(x, y), (x + rng.uniform(20, 90), y + rng.uniform(-3, 3))], fill=shade(color, rng.uniform(0.9, 1.08)), width=rng.randint(2, 5))
    if wet:
        line, level = [], bottom - (bottom - top) * wet_from
        x = left - 10
        while x < right + 20:
            line.append((x, level + rng.uniform(-6, 6)))
            x += rng.uniform(14, 34)
        draw.polygon(line + [(right + 20, bottom + 9), (left - 10, bottom + 9)], fill=shade(color, 0.62))
        draw.line(line, fill=shade(color, 0.5), width=4)
        for _ in range(5):
            x = rng.uniform(left, right)
            draw.line([(x, level - 4), (x + rng.uniform(-3, 3), level + rng.uniform(26, 60))], fill=shade(color, 0.52), width=5)
    image.paste(paint, (0, 0), Image.composite(mask, Image.new("L", image.size, 0), mask))


def carton(rng, kind):
    size = (CELL[0] * OVER, CELL[1] * OVER)
    image = Image.new("RGBA", size, (0, 0, 0, 0))
    solid = Image.new("RGB", size, (0, 0, 0))
    alpha = Image.new("L", size, 0)
    color = CARD[kind % len(CARD)]
    w, h, d = [(270, 200, 84), (210, 220, 70), (300, 150, 90), (240, 186, 80), (300, 120, 96), (230, 170, 76)][kind]
    x0, y1 = (size[0] - w - d) / 2, size[1] - 14
    lean = rng.uniform(-8, 8)
    sag = 30 if kind == 4 else rng.uniform(4, 12)
    a, b = (x0, y1), (x0 + w, y1)
    c, e = (x0 + w + lean + sag * 0.4, y1 - h), (x0 + lean - sag * 0.3, y1 - h + sag * (0.9 if kind == 4 else 0.3))
    lift = d * 0.34
    c2, b2, e2 = (c[0] + d, c[1] - lift), (b[0] + d, b[1] - lift), (e[0] + d, e[1] - lift)
    front, side, top = [a, b, c, e], [b, b2, c2, c], [e, c, c2, e2]
    face(solid, rng, side, shade(color, 0.58), rng.uniform(0.35, 0.6), True)
    face(solid, rng, top, shade(color, 1.2), 0, False)
    face(solid, rng, front, color, rng.uniform(0.3, 0.55), True)
    draw, cut = ImageDraw.Draw(solid), ImageDraw.Draw(alpha)
    for part in (front, side, top):
        cut.polygon(part, fill=255)
    mid = lambda p, q, t: (p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t)
    if kind in (0, 2, 3):   # 封箱膠帶：從頂面折到正面，尾端翹起來
        near, far = (mid(e, c, 0.45), mid(e, c, 0.57)), (mid(e2, c2, 0.45), mid(e2, c2, 0.57))
        draw.polygon([near[0], near[1], far[1], far[0]], fill=shade(TAPE, 1.12))
        drop = h * rng.uniform(0.2, 0.34)
        draw.polygon([near[0], near[1], (near[1][0] + 2, near[1][1] + drop), (near[0][0] + 5, near[0][1] + drop * 0.82)], fill=TAPE)
    if kind in (1, 5):   # 開著的：箱口是黑的，兩片蓋子垂下來
        draw.polygon(top, fill=(38, 27, 22))
        flap = [e, c, (c[0] - 14, c[1] + h * 0.34), (e[0] + 20, e[1] + h * 0.27)]
        draw.polygon(flap, fill=shade(color, 0.86))
        outline(draw, rng, flap, 7)
        back = [e2, c2, (c2[0] + 16, c2[1] - 40), (e2[0] - 4, e2[1] - 30)]
        draw.polygon(back, fill=shade(color, 0.72))
        cut.polygon(back, fill=255)
        outline(draw, rng, back, 7)
    if kind == 4:   # 壓扁的：正面有幾道折痕
        for t in (0.3, 0.62):
            crease = wobble(rng, mid(e, c, t), mid(a, b, t + rng.uniform(-0.16, 0.16)), 16)
            draw.line(crease, fill=shade(color, 0.6), width=6)
            draw.line([(p[0] + 6, p[1]) for p in crease], fill=shade(color, 1.16), width=3)
    for part in (side, top, front):
        outline(draw, rng, part, 9)
    # 頂緣一道濕的反光，斷斷續續
    gloss = wobble(rng, (e[0] + 10, e[1] + 9), (c[0] - 8, c[1] + 9), 4)
    for i, (p, q) in enumerate(zip(gloss, gloss[1:])):
        if i % 4 != 2:
            draw.line([p, q], fill=(206, 190, 160), width=4)
    alpha = ImageChops.lighter(alpha, alpha.filter(ImageFilter.MaxFilter(9)))
    image.paste(solid, (0, 0))
    image.putalpha(alpha)
    return image.resize(CELL, Image.LANCZOS)


def main():
    rng = random.Random(638)
    sheet = Image.new("RGBA", (CELL[0] * 6, CELL[1]), (0, 0, 0, 0))
    for kind in range(6):
        sheet.paste(carton(rng, kind), (kind * CELL[0], 0))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(OUT)


if __name__ == "__main__":
    main()
