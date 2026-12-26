"""畫收帳短片裡的兩樣小東西（NE-638）：紮起來的一疊鈔票、一袋零錢。

用法：python tools/assets/rent_money.py
"""
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "art/minigames/collector_round"
BIG = 4
INK = (38, 30, 28, 255)


def wobbly(points, by, seed):
    rng = random.Random(seed)
    out = []
    for (x0, y0), (x1, y1) in zip(points, points[1:] + points[:1]):
        for i in range(8):
            t = i / 8
            out.append(((x0 + (x1 - x0) * t + rng.uniform(-by, by)) * BIG, (y0 + (y1 - y0) * t + rng.uniform(-by, by)) * BIG))
    return out


def finish(image, name):
    image = image.filter(ImageFilter.GaussianBlur(BIG * 0.4)).resize((image.width // BIG, image.height // BIG), Image.LANCZOS)
    image.save(OUT / f"{name}.png", optimize=True)


def notes():
    image = Image.new("RGBA", (112 * BIG, 64 * BIG))
    draw = ImageDraw.Draw(image)
    for i, tone in enumerate([(126, 132, 104), (150, 154, 122), (139, 146, 113), (172, 172, 140)]):
        shape = wobbly([(8 + i, 50 - i * 7), (98 - i * 2, 54 - i * 7), (104 - i, 40 - i * 7), (14 + i, 34 - i * 7)], 0.7, i)
        draw.polygon(shape, fill=(*tone, 255))
        draw.line(shape + shape[:1], fill=INK, width=3 * BIG, joint="curve")
    band = wobbly([(48, 56), (62, 57), (65, 12), (52, 11)], 0.5, 9)
    draw.polygon(band, fill=(168, 74, 52, 255))
    draw.line(band + band[:1], fill=INK, width=2 * BIG, joint="curve")
    finish(image, "notes")


def pouch():
    image = Image.new("RGBA", (84 * BIG, 104 * BIG))
    draw = ImageDraw.Draw(image)
    bag = wobbly([(33, 34), (51, 34), (68, 52), (75, 78), (66, 97), (20, 98), (9, 80), (15, 54)], 0.9, 5)
    draw.polygon(bag, fill=(132, 112, 84, 255))
    draw.polygon(wobbly([(50, 38), (67, 54), (73, 78), (65, 95), (48, 96), (57, 72)], 0.8, 6), fill=(98, 80, 62, 255))
    for x0, y0, x1, y1 in ((38, 40, 30, 66), (45, 40, 47, 60), (25, 88, 38, 92)):
        draw.line([(x0 * BIG, y0 * BIG), (x1 * BIG, y1 * BIG)], fill=(74, 58, 46, 255), width=2 * BIG)
    draw.line(bag + bag[:1], fill=INK, width=3 * BIG, joint="curve")
    mouth = wobbly([(34, 30), (26, 9), (38, 14), (45, 6), (52, 14), (61, 11), (51, 30)], 0.7, 7)
    draw.polygon(mouth, fill=(150, 128, 96, 255))
    draw.line(mouth + mouth[:1], fill=INK, width=3 * BIG, joint="curve")
    cord = wobbly([(31, 28), (53, 28), (54, 36), (31, 36)], 0.5, 8)
    draw.polygon(cord, fill=(150, 62, 46, 255))
    draw.line(cord + cord[:1], fill=INK, width=2 * BIG, joint="curve")
    finish(image, "pouch")


if __name__ == "__main__":
    notes()
    pouch()
