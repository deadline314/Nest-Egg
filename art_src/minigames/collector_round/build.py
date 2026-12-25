"""跟著收帳人走一圈（NE-587）的小東西：代收簿、蓋過章的收據、名單、信用點、吊籃。全部用程式畫，沒有字，只有線條。
四倍大畫好再縮，邊緣才平順。用法：python art_src/minigames/collector_round/build.py"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[3] / "art/minigames/collector_round"
K = 4
INK = (34, 26, 24, 255)
PAPER, PAPER_DARK = (205, 192, 160, 255), (164, 148, 116, 255)


def sheet(w: int, h: int):
    image = Image.new("RGBA", (w * K, h * K))
    return image, ImageDraw.Draw(image)


def poly(d, points, fill, line=2.0):
    points = [(x * K, y * K) for x, y in points]
    d.polygon(points, fill=fill)
    d.line(points + points[:1], fill=INK, width=round(line * K), joint="curve")


def rule(d, x0, y, x1, color=(92, 78, 62, 200), width=1.6):
    d.line([(x0 * K, y * K), (x1 * K, y * K)], fill=color, width=round(width * K))


def save(image: Image.Image, name: str):
    w, h = image.size
    image.resize((w // K, h // K), Image.LANCZOS).save(OUT / f"{name}.png", optimize=True)


def book():
    image, d = sheet(52, 66)
    poly(d, [(6, 8), (44, 5), (48, 9), (48, 60), (10, 63), (6, 59)], PAPER_DARK)          # 書頁
    for x in (45.5, 47):
        d.line([(x * K, 11 * K), (x * K, 58 * K)], fill=(226, 214, 184, 255), width=K)
    poly(d, [(5, 7), (43, 4), (44, 56), (6, 60)], (88, 36, 34, 255))                       # 布面封皮
    poly(d, [(5, 7), (12, 6.4), (13, 59.3), (6, 60)], (52, 24, 26, 255), 1.4)              # 書脊
    poly(d, [(19, 16), (38, 14.6), (38.4, 25), (19.4, 26.4)], PAPER, 1.4)                  # 標籤
    rule(d, 22, 20.5, 35.5)
    d.line([(33 * K, 3 * K), (34 * K, 61 * K)], fill=(196, 152, 84, 255), width=round(2.4 * K))   # 綁帶
    d.line([(15 * K, 10 * K), (41 * K, 8 * K)], fill=(140, 68, 58, 255), width=K)
    save(image, "book")


def paper(name: str, w: int, h: int, rows: int, stamped: bool, ticks: bool):
    image, d = sheet(w, h)
    poly(d, [(3, 4), (w - 4, 3), (w - 3, h - 6), (w * 0.6, h - 4), (4, h - 5)], PAPER, 1.8)
    rule(d, 8, 10, w * 0.62, (70, 58, 48, 230), 2.4)
    step = (h - 26) / rows
    for i in range(rows):
        y = 17 + i * step
        rule(d, 13 if ticks else 8, y, w - (9 if i % 3 else 15))
        if ticks and i % 2 == 0:
            d.line([(7 * K, y * K), (8.6 * K, (y + 1.6) * K), (11.4 * K, (y - 2.6) * K)], fill=(150, 44, 36, 255), width=round(1.5 * K), joint="curve")
    if stamped:                                                                             # 印章：圓框裡一筆波浪，不是字
        ink = Image.new("RGBA", image.size)
        s = ImageDraw.Draw(ink)
        cx, cy, r = w * 0.62 * K, h * 0.66 * K, 10.5 * K
        red = (176, 40, 34, 225)
        s.ellipse([cx - r, cy - r, cx + r, cy + r], outline=red, width=round(2.2 * K))
        s.line([(cx - r * 0.6, cy + r * 0.15), (cx - r * 0.2, cy - r * 0.35), (cx + r * 0.2, cy + r * 0.35), (cx + r * 0.6, cy - r * 0.15)],
               fill=red, width=round(2.6 * K), joint="curve")
        image.alpha_composite(ink.rotate(-9, center=(cx, cy)))
    save(image, name)


def token():
    image, d = sheet(24, 24)
    d.ellipse([3 * K, 3 * K, 21 * K, 21 * K], fill=(206, 160, 74, 255), outline=INK, width=round(1.8 * K))
    d.ellipse([7 * K, 7 * K, 17 * K, 17 * K], outline=(120, 84, 36, 255), width=round(1.4 * K))
    d.arc([5 * K, 5 * K, 19 * K, 19 * K], 190, 280, fill=(246, 216, 140, 255), width=round(1.4 * K))
    save(image, "token")


def basket():
    image, d = sheet(100, 82)
    body = [(6, 20), (94, 20), (84, 76), (16, 76)]
    poly(d, body, (112, 80, 44, 255), 2.4)
    for row in range(5):                                                                    # 一上一下的藤編
        y = 24 + row * 10.4
        inset = (y - 20) / 56 * 10
        for col in range(9):
            x0, x1 = 8 + inset + col * (84 - 2 * inset) / 9, 8 + inset + (col + 1) * (84 - 2 * inset) / 9
            light = (row + col) % 2 == 0
            d.rounded_rectangle([x0 * K, y * K, x1 * K, (y + 8.6) * K], radius=3 * K, fill=(156, 114, 64, 255) if light else (92, 64, 36, 255),
                                outline=(58, 40, 26, 255), width=round(0.9 * K))
    d.rounded_rectangle([3 * K, 13 * K, 97 * K, 23 * K], radius=5 * K, fill=(134, 96, 52, 255), outline=INK, width=round(2.2 * K))
    d.line([(8 * K, 16 * K), (92 * K, 16 * K)], fill=(188, 146, 88, 255), width=round(1.6 * K))
    for x in (12, 88):                                                                      # 綁繩子的地方
        d.ellipse([(x - 4) * K, 8 * K, (x + 4) * K, 16 * K], fill=(150, 132, 96, 255), outline=INK, width=round(1.6 * K))
    save(image, "basket")


def tin():
    """壓在雨棚破洞上的浪板：從側面看，中間拱起、一頭翹著，邊上有鏽。八個像素是世界裡的一格像素。"""
    w, h = 464 * K, 60 * K
    x = np.linspace(0.0, 1.0, w)
    ys = np.arange(h)[:, None] / K
    wave = np.sin(x * np.pi * 2 * 9)
    top = 25 - 9 * np.sin(np.pi * x) ** 0.8 - 16 * np.clip(1 - x / 0.12, 0, 1) ** 2          # 拱起與翹起來的左邊
    near = top + 27 + 1.8 * wave + 1.6 * np.sin(x * 17.0) + 1.1 * np.sin(x * 41.0 + 1.0)                                                                # 靠近鏡頭的波浪邊
    face = (ys >= top) & (ys <= near)
    shade = 0.72 + 0.28 * np.sin(x * np.pi * 2 * 9 + 0.9)                                     # 一道一道的浪
    depth = np.clip((ys - top) / (near - top), 0, 1)
    light = (0.55 + 0.45 * shade) * (1.0 - 0.28 * depth)
    grey = np.stack([light * c for c in (176, 190, 196)], -1)
    noise = Image.fromarray((np.random.default_rng(663).random((5, 40)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    rust = np.clip((np.asarray(noise) / 255.0 - 0.52 + 0.30 * np.clip(np.abs(x - 0.5) * 2 - 0.55, 0, 1)) * 2.2, 0, 1)[..., None] * 0.85
    rgb = grey * (1 - rust) + np.stack([light * c for c in (124, 76, 52)], -1) * rust
    alpha = face.astype(np.float32)
    edge = ((ys > near - 2.6) & (ys <= near)) | ((ys >= top) & (ys < top + 1.8))
    rgb[edge] = rgb[edge] * 0.42
    rgb[(ys >= top + 1.8) & (ys < top + 4.0)] *= 1.3                                             # 朝天的那一邊接到的光
    out = np.dstack([np.clip(rgb, 0, 255), alpha * 255]).astype(np.uint8)
    save(Image.fromarray(out, "RGBA"), "tin")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    book()
    paper("receipt", 40, 54, 3, True, False)
    paper("list", 44, 62, 6, False, True)
    token()
    basket()
    tin()
    print("wrote", OUT)
