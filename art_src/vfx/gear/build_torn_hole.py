"""裝備外殼被打開後露出來的洞：撕裂的金屬邊、裡面的線、燻黑的一圈。輸出 art/vfx/gear/torn_hole.png。

    python art_src/vfx/gear/build_torn_hole.py
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

SIZE = 128
K = 4
OUT = Path(__file__).resolve().parents[3] / "art/vfx/gear/torn_hole.png"
random.seed(658)


def edge(radius_x, radius_y, points, rough):
    result = []
    for i in range(points):
        a = math.tau * i / points
        r = 1.0 + random.uniform(-rough, rough)
        # 接近方形的圓：外殼本來是方的。
        c, s = math.cos(a), math.sin(a)
        k = (abs(c) ** 3 + abs(s) ** 3) ** (-1 / 3)
        result.append((SIZE * K / 2 + c * k * r * radius_x * K, SIZE * K / 2 + s * k * r * radius_y * K))
    return result


full = SIZE * K
soot = Image.new("RGBA", (full, full), (8, 8, 11, 0))
ImageDraw.Draw(soot).polygon(edge(54, 52, 18, 0.1), fill=(8, 8, 11, 170))
soot = soot.filter(ImageFilter.GaussianBlur(5 * K))
art = Image.alpha_composite(Image.new("RGBA", (full, full), (8, 8, 11, 0)), soot)
draw = ImageDraw.Draw(art)
rim = edge(45, 43, 22, 0.12)
hole = [(x + (full / 2 - x) * random.uniform(0.07, 0.2), y + (full / 2 - y) * random.uniform(0.07, 0.2)) for x, y in rim]
draw.polygon(rim, fill=(58, 60, 68, 255))
for i in range(0, len(rim), 3):  # 撕開的地方有的翻白、有的燻黑
    j = (i + 1) % len(rim)
    draw.polygon([rim[i], rim[j], hole[j], hole[i]], fill=(188, 186, 182, 255) if i % 9 == 0 else (30, 30, 35, 255))
draw.polygon(hole, fill=(10, 10, 13, 255))
inside = Image.new("L", (full, full), 0)
ImageDraw.Draw(inside).polygon(hole, fill=255)
wires = Image.new("RGBA", (full, full), (0, 0, 0, 0))
pen = ImageDraw.Draw(wires)


def wire(start, end, sag, color, width):
    line = []
    for i in range(25):
        t = i / 24
        x = start[0] + (end[0] - start[0]) * t + math.sin(t * math.pi * 2) * 3
        y = start[1] + (end[1] - start[1]) * t + math.sin(t * math.pi) * sag
        line.append((x * K, y * K))
    pen.line(line, fill=(5, 5, 7, 255), width=int((width + 3) * K), joint="curve")
    pen.line(line, fill=color, width=int(width * K), joint="curve")
    pen.line([(x - K, y - K) for x, y in line], fill=tuple(min(255, c + 45) for c in color[:3]) + (255,), width=K)


wire((26, 46), (100, 40), 22, (120, 36, 34, 255), 6)
wire((24, 70), (76, 92), 10, (62, 66, 76, 255), 7)
wire((44, 28), (66, 74), -8, (138, 84, 44, 255), 5)
pen.ellipse([62 * K, 70 * K, 71 * K, 79 * K], fill=(214, 150, 92, 255))  # 斷掉的銅線頭
art.paste(Image.alpha_composite(art, wires), (0, 0), inside)
art.resize((SIZE, SIZE), Image.LANCZOS).save(OUT)
