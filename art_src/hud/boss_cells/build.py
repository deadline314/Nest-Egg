"""頭目血條下面的小圖示（NE-672）：阿勇的帳單、裁的線、棘的燈。
一張圖橫排三格：完整的、離開的那一片、留下來的。寫到 art/boss_cells/，尺寸與動法在 data/ui/boss_cells.json。
用法：python art_src/hud/boss_cells/build.py
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "art" / "boss_cells"
UP = 6      # 一個畫面像素幾個成品像素
SUPER = 4   # 先畫大再縮，邊緣才平順
K = UP * SUPER


def canvas(w, h):
    return Image.new("RGBA", (w * K, h * K), (0, 0, 0, 0))


def scaled(points):
    return [(x * K, y * K) for x, y in points]


def shape(size, points, color, blur=0.0):
    layer = Image.new("RGBA", size, (*color[:3], 0))
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).polygon(scaled(points), fill=color[3] if len(color) > 3 else 255)
    if blur:
        mask = mask.filter(ImageFilter.GaussianBlur(blur * K))
    layer.putalpha(mask)
    return layer


def stroke(img, points, width, color):
    draw = ImageDraw.Draw(img)
    pts = scaled(points)
    draw.line(pts, fill=color, width=max(1, round(width * K)), joint="curve")
    r = width * K / 2
    for x, y in (pts[0], pts[-1]):
        draw.ellipse((x - r, y - r, x + r, y + r), fill=color)


def dot(img, x, y, r, color):
    ImageDraw.Draw(img).ellipse(((x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K), fill=color)


def clip(img, mask_points):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).polygon(scaled(mask_points), fill=255)
    img.putalpha(ImageChops.multiply(img.getchannel("A"), mask))
    return img


INK = (24, 20, 22, 255)


def bill():
    w, h = 13, 16
    edge = [(1.7, 2.2), (10.2, 1.5), (11.5, 3.1), (11.2, 13.4), (8.0, 14.6), (4.6, 14.0), (1.5, 14.5)]
    page = canvas(w, h)
    page.alpha_composite(shape(page.size, [(x + 0.1, y + 0.2) for x, y in edge], INK))
    grow = [(6.5 + (x - 6.5) * 0.9, 8.1 + (y - 8.1) * 0.93) for x, y in edge]
    page.alpha_composite(shape(page.size, grow, (222, 206, 170, 255)))
    paper = canvas(w, h)
    # 右下比較暗、折過一次、右上角翻起來
    paper.alpha_composite(shape(page.size, [(7.6, 0), (13, 0), (13, 16), (5.4, 16)], (150, 122, 86, 120), 1.4))
    paper.alpha_composite(shape(page.size, [(0, 8.4), (13, 7.8), (13, 8.5), (0, 9.1)], (120, 98, 72, 130), 0.16))
    for y, a, b in ((4.6, 3.0, 7.6), (6.4, 3.0, 9.4), (10.4, 2.9, 6.3), (12.1, 2.9, 5.4)):
        stroke(paper, [(a, y), (b, y - 0.18)], 0.62, (62, 52, 50, 235))
    # 紅印：蓋歪的方章，印泥不勻，不是字
    seal = shape(page.size, [(6.7, 9.9), (10.2, 9.3), (10.7, 12.7), (7.2, 13.3)], (178, 40, 34, 255))
    seal.alpha_composite(shape(page.size, [(7.6, 10.7), (9.5, 10.4), (9.8, 11.9), (7.9, 12.2)], (222, 180, 146, 150), 0.25))
    seal.alpha_composite(shape(page.size, [(9.6, 12.0), (11, 11.8), (11, 13.4), (9.0, 13.4)], (222, 200, 166, 170), 0.35))
    paper.alpha_composite(seal)
    # 摸舊的髒
    grime = random.Random(3)
    for _ in range(5):
        spot = canvas(w, h)
        dot(spot, grime.uniform(1, 11), grime.uniform(3, 15), grime.uniform(0.8, 1.7), (118, 92, 62, 70))
        paper.alpha_composite(spot.filter(ImageFilter.GaussianBlur(0.7 * K)))
    page.alpha_composite(clip(paper, grow))
    page.alpha_composite(shape(page.size, [(9.4, 1.7), (11.3, 3.6), (9.2, 3.9)], (246, 236, 208, 255)))
    # 撕開的那條邊
    rnd = random.Random(7)
    tear = [(x, 4.4 + rnd.uniform(-0.75, 0.75)) for x in [i * 0.85 for i in range(0, 17)]]
    piece = clip(page.copy(), tear + [(14, 17), (-1, 17)])
    stub = clip(page.copy(), tear + [(14, -1), (-1, -1)])
    dark = Image.new("RGBA", stub.size, (30, 24, 24, 255))
    stub = Image.composite(Image.blend(stub, dark, 0.32), stub, stub.getchannel("A"))
    # 釘住它的圖釘：撕掉以後還在
    whole = page
    for img in (whole, stub):
        dot(img, 6.2, 2.5, 1.35, INK)
        dot(img, 6.2, 2.4, 0.95, (150, 160, 172, 255))
        dot(img, 5.9, 2.1, 0.36, (236, 242, 248, 255))
    return whole, piece, stub


STEEL = (184, 199, 219, 255)
STEEL_DARK = (92, 106, 128, 255)


def nail(img, x, y, lean):
    stroke(img, [(x - lean * 1.0, y - 3.4), (x + lean * 0.8, y + 3.9)], 2.5, INK)
    stroke(img, [(x - lean * 1.0, y - 3.4), (x + lean * 0.8, y + 3.9)], 1.35, STEEL_DARK)
    stroke(img, [(x - lean * 1.35, y - 3.1), (x + lean * 0.35, y + 3.4)], 0.42, (206, 216, 230, 255))
    stroke(img, [(x - lean - 1.5, y - 3.6), (x - lean + 1.5, y - 3.6)], 2.0, INK)
    stroke(img, [(x - lean - 1.4, y - 3.7), (x - lean + 1.4, y - 3.7)], 1.0, STEEL)


def wire(img, points, shine=1.0):
    stroke(img, points, 2.0, INK)
    stroke(img, points, 1.15, STEEL_DARK)
    lit = tuple(round(a + (b - a) * shine) for a, b in zip(STEEL_DARK, (222, 233, 247, 255)))
    stroke(img, [(x, y - 0.22) for x, y in points], 0.55, lit)


def knot(img, x, y):
    for dx in (-0.55, 0.55):
        stroke(img, [(x + dx - 0.35, y - 1.5), (x + dx + 0.35, y + 1.5)], 1.15, INK)
        stroke(img, [(x + dx - 0.35, y - 1.3), (x + dx + 0.35, y + 1.3)], 0.62, STEEL)


def thread():
    w, h = 42, 13
    left, right, mid = 4.0, 38.0, 6.8
    whole = canvas(w, h)
    wire(whole, [(left, mid), (right, mid)])
    glow = canvas(w, h)
    stroke(glow, [(17, mid - 0.2), (25, mid - 0.2)], 1.5, (190, 226, 255, 255))
    glow = glow.filter(ImageFilter.GaussianBlur(1.1 * K))
    whole.alpha_composite(glow)
    stroke(whole, [(18.4, mid - 0.25), (23.6, mid - 0.25)], 0.6, (255, 255, 255, 255))

    def curl(x, side, reach, drop):
        """斷掉的一頭：先往上彈、垂下來、末端捲回去。"""
        a, b, c, d = (0, 0), (reach * 0.55, -4.6), (reach * 1.25, drop * 1.5), (reach * 0.72, drop)
        pts = []
        for i in range(60):
            t = i / 59
            u = 1 - t
            pts.append(tuple(o + k * (3 * u * u * t * q1 + 3 * u * t * t * q2 + t ** 3 * q3) for o, k, q1, q2, q3 in (
                (x, side, b[0], c[0], d[0]), (mid, 1, b[1], c[1], d[1]))))
        return pts

    snap = canvas(w, h)
    flash = canvas(w, h)
    dot(flash, 21, mid, 2.6, (255, 214, 170, 255))
    snap.alpha_composite(flash.filter(ImageFilter.GaussianBlur(1.1 * K)))
    for x0, side in ((21, -1), (21, 1)):
        stroke(snap, [(x0 + side * 0.8, mid), (x0 + side * 5.0, mid - 2.6)], 0.6, (255, 240, 214, 255))
        stroke(snap, [(x0 + side * 0.8, mid + 0.4), (x0 + side * 4.0, mid + 3.2)], 0.5, (255, 206, 150, 255))
    rest = canvas(w, h)
    wire(rest, curl(left, 1, 11.0, 3.4), 0.35)
    wire(rest, curl(right, -1, 8.5, 2.6), 0.35)
    for img in (whole, rest):
        nail(img, left - 0.6, mid, -0.5)
        nail(img, right + 0.6, mid, 0.5)
        knot(img, left, mid)
        knot(img, right, mid)
    return whole, snap, rest


def lamp():
    w, h = 17, 18
    cx = 8.5

    def body(on):
        img = canvas(w, h)
        if on:
            halo = canvas(w, h)
            dot(halo, cx, 7.4, 5.6, (70, 226, 210, 200))
            img.alpha_composite(halo.filter(ImageFilter.GaussianBlur(1.5 * K)))
        # 玻璃
        glass = [(cx - 3.7, 11.6)] + [(cx - 4.1 * math.cos(math.pi * i / 40), 7.0 - 4.4 * math.sin(math.pi * i / 40)) for i in range(41)] + [(cx + 3.7, 11.6)]
        img.alpha_composite(shape(img.size, [(cx + (x - cx) * 1.17, 7.4 + (y - 7.4) * 1.12) for x, y in glass], INK))
        img.alpha_composite(shape(img.size, glass, (88, 226, 212, 255) if on else (40, 52, 60, 255)))
        inner = canvas(w, h)
        if on:
            dot(inner, cx, 7.6, 2.5, (236, 255, 250, 255))
            inner = inner.filter(ImageFilter.GaussianBlur(0.75 * K))
        else:
            inner.alpha_composite(shape(img.size, [(cx, 0), (17, 0), (17, 18), (cx + 1, 18)], (18, 24, 30, 170), 0.9))
        img.alpha_composite(clip(inner, glass))
        wick = (26, 96, 96, 255) if on else (92, 104, 112, 255)
        stroke(img, [(cx - 1.5, 11.4), (cx - 1.9, 8.4)], 0.5, wick)
        stroke(img, [(cx + 1.5, 11.4), (cx + 1.9, 8.4)], 0.5, wick)
        stroke(img, [(cx - 1.9 + 3.8 * i / 48, 8.2 + 0.6 * math.sin(i / 48 * math.tau * 3)) for i in range(49)], 0.5, wick)
        stroke(img, [(cx - 3.0 * math.cos(a / 20), 7.0 - 3.2 * math.sin(a / 20)) for a in range(1, 19)], 0.6, (255, 255, 255, 235 if on else 120))
        # 金屬座：上寬下窄，兩道螺紋
        base = [(cx - 4.9, 11.3), (cx + 4.9, 11.3), (cx + 4.3, 14.0), (cx + 3.0, 16.3), (cx - 3.0, 16.3), (cx - 4.3, 14.0)]
        img.alpha_composite(shape(img.size, [(cx + (x - cx) * 1.12, 13.8 + (y - 13.8) * 1.2) for x, y in base], INK))
        img.alpha_composite(shape(img.size, base, (112, 122, 138, 255)))
        img.alpha_composite(clip(shape(img.size, [(cx + 0.8, 10), (17, 10), (17, 18), (cx + 0.2, 18)], (48, 54, 66, 210), 0.6), base))
        stroke(img, [(cx - 4.2, 12.1), (cx + 3.4, 12.1)], 0.55, (196, 206, 218, 255))
        stroke(img, [(cx - 4.0, 13.9), (cx + 4.0, 13.7)], 0.5, (44, 48, 58, 255))
        return img

    lit, off = body(True), body(False)
    return lit, lit, off


def strip(name, frames):
    w, h = frames[0].size
    sheet = Image.new("RGBA", (w * 3 // SUPER, h // SUPER), (0, 0, 0, 0))
    for i, frame in enumerate(frames):
        # 預乘再縮：透明邊緣不會帶黑邊
        small = frame.convert("RGBa").resize((w // SUPER, h // SUPER), Image.LANCZOS).convert("RGBA")
        sheet.paste(small, (i * w // SUPER, 0))
    OUT.mkdir(parents=True, exist_ok=True)
    sheet.save(OUT / f"{name}.png", optimize=True)
    return sheet


if __name__ == "__main__":
    for name, make in (("bill", bill), ("thread", thread), ("lamp", lamp)):
        print(name, strip(name, make()).size)
