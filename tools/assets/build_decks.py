#!/usr/bin/env python3
"""站得上去的架子（BG-160）：每種地方一張圖集，遊戲照 data/environment/deck_looks.json 切開來拼。

    python tools/assets/build_decks.py [外觀 ...]

每一塊的位置（世界像素，圖上乘 PX）寫死在 PIECES，所有外觀共用同一張版面：
run 左右可以一直接下去；left／right 是兩端；brace 是鎖在牆上的斜撐；post 上下可以一直接下去；stain 是從固定點往下流的痕跡。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import depth_normals
from soft_lines import soften

ROOT = Path(__file__).resolve().parents[2]
PX = 8       # 一個世界像素畫幾個貼圖像素
FINE = 3     # 先畫大再縮小，邊緣才平滑
SIZE = (112, 84)
# 名稱: (x, y, 寬, 高)，世界像素；彼此留 2 像素，取樣時不會沾到隔壁
PIECES = {
    "run": (0, 0, 96, 14),
    "left": (0, 16, 10, 14),
    "right": (12, 16, 10, 14),
    "brace": (24, 16, 20, 22),
    "foot": (46, 16, 18, 10),
    "cap": (66, 16, 14, 6),
    "post": (0, 40, 10, 32),
    "hanger": (12, 40, 6, 32),
    "stain": (24, 40, 16, 36),
}


class Pen:
    """用世界像素畫的筆；座標相對於目前這一塊的左上角。"""

    def __init__(self, seed: int) -> None:
        self.scale = PX * FINE
        self.image = Image.new("RGBA", (SIZE[0] * self.scale, SIZE[1] * self.scale))
        self.rng = np.random.default_rng(seed)
        self.piece = PIECES["run"]

    def at(self, name: str) -> None:
        self.piece = PIECES[name]

    def _points(self, points):
        return [((self.piece[0] + x) * self.scale, (self.piece[1] + y) * self.scale) for x, y in points]

    def _merge(self, layer: Image.Image, clip: Image.Image | None = None) -> None:
        # 只留在這一塊裡
        x, y, w, h = (v * self.scale for v in self.piece)
        box = (x, y, x + w, y + h)
        part = layer.crop(box)
        if clip is not None:
            part.putalpha(Image.fromarray((np.asarray(part.getchannel("A")).astype(np.uint16) * np.asarray(clip.crop(box)) // 255).astype(np.uint8)))
        self.image.alpha_composite(part, (x, y))

    def poly(self, points, color, blur=0.0, clip=None) -> Image.Image:
        layer = Image.new("RGBA", self.image.size, tuple(color[:3]) + (0,))
        ImageDraw.Draw(layer).polygon(self._points(points), fill=tuple(color) if len(color) == 4 else tuple(color) + (255,))
        if blur:
            layer = layer.filter(ImageFilter.GaussianBlur(blur * self.scale))
        self._merge(layer, clip)
        return layer.getchannel("A")

    def line(self, points, color, width, clip=None) -> None:
        layer = Image.new("RGBA", self.image.size, tuple(color[:3]) + (0,))
        ImageDraw.Draw(layer).line(self._points(points), fill=tuple(color) if len(color) == 4 else tuple(color) + (255,),
                                   width=max(1, round(width * self.scale)), joint="curve")
        self._merge(layer, clip)

    def box(self, x, y, w, h, color, **more) -> Image.Image:
        return self.poly([(x, y), (x + w, y), (x + w, y + h), (x, y + h)], color, **more)


def shade(color, amount):
    return tuple(int(np.clip(c * amount, 0, 255)) for c in color[:3])


INK = (20, 17, 20)
WOOD = (104, 86, 74)
OLD = (76, 64, 58)
ROPE = (128, 112, 86)
IRON = (74, 78, 84)
RUST = (112, 62, 38)
CLOTH = (112, 48, 44)
CLOTH_PALE = (132, 126, 114)


def plank(pen: Pen, x, y, w, h, tone, upright=False, ends=(True, True), wobble=0.25) -> None:
    """一塊舊木板：墨線外框、受光的上緣、背光的下緣、順著長邊的木紋、幾個缺口。"""
    rng = pen.rng
    pen.box(x, y, w, h, INK)
    left, right = (0.45 if e else 0.0 for e in ends)
    if upright:
        inner = pen.box(x + 0.45, y, w - 0.9, h, tone)
        pen.box(x + 0.45, y, w * 0.24, h, shade(tone, 1.35), clip=inner)
        pen.box(x + w * 0.66, y, w * 0.34, h, shade(tone, 0.58), clip=inner)
        for _ in range(int(w * 1.6)):
            gx = rng.uniform(x + 0.7, x + w - 0.7)
            start, long = rng.uniform(y, y + h), rng.uniform(3, 11)
            for lap in (0, -h):   # 上下接得起來
                pen.line([(gx, start + lap), (gx + rng.uniform(-wobble, wobble), start + long + lap)], shade(tone, 0.62) + (150,), 0.22, inner)
        return
    inner = pen.box(x + left, y + 0.4, w - left - right, h - 0.8, tone)
    pen.box(x, y + 0.4, w, h * 0.2, shade(tone, 1.4), clip=inner)
    pen.box(x, y + h * 0.68, w, h, shade(tone, 0.6), clip=inner)
    for _ in range(int(w * h * 0.22)):
        gy = rng.uniform(y + h * 0.25, y + h - 0.5)
        gx, long = rng.uniform(x, x + w), rng.uniform(3, 13)
        pen.line([(gx, gy), (gx + long * 0.5, gy + rng.uniform(-wobble, wobble)), (gx + long, gy)], shade(tone, rng.choice([0.55, 0.7, 1.2])) + (140,), 0.2, inner)


def worn(pen: Pen, x, y, w, h) -> None:
    """用久的痕跡：下緣一片一片濕漬、邊上咬掉的缺口、從端面裂進去的縫。"""
    rng = pen.rng
    for _ in range(max(1, round(w / 9))):
        at, wide = rng.uniform(x, x + w * 0.8), rng.uniform(3, 8)
        pen.poly([(at, y + h - 0.3), (at + wide * 0.2, y + h * rng.uniform(0.35, 0.6)), (at + wide * 0.7, y + h * rng.uniform(0.3, 0.7)), (at + wide, y + h - 0.3)], (24, 22, 26, 105), blur=0.15)
    for _ in range(max(1, round(w / 16))):
        at, wide = rng.uniform(x + 1, x + w - 3), rng.uniform(0.8, 2.0)
        pen.poly([(at, y + h), (at + wide * 0.3, y + h - rng.uniform(0.5, 1.1)), (at + wide, y + h)], INK)
    crack = rng.uniform(3, 6)
    level = y + h * rng.uniform(0.4, 0.6)
    pen.poly([(x + 0.3, level - 0.22), (x + crack * 0.5, level + 0.1), (x + crack, level + 0.3), (x + 0.3, level + 0.3)], INK)


def nail(pen: Pen, x, y, weep=0.0) -> None:
    if weep:
        pen.poly([(x - 0.35, y), (x + 0.35, y), (x + 0.1, y + weep), (x - 0.1, y + weep)], RUST + (150,))
    pen.box(x - 0.4, y - 0.4, 0.8, 0.8, INK)
    pen.box(x - 0.25, y - 0.3, 0.4, 0.35, shade(IRON, 1.5))


def lashing(pen: Pen, x, y, w, h, turns) -> None:
    """繞幾圈的麻繩。"""
    pen.box(x - 0.3, y - 0.2, w + 0.6, h + 0.4, INK)
    step = w / turns
    for i in range(turns):
        pen.poly([(x + i * step + 0.12, y), (x + (i + 1) * step - 0.12, y), (x + (i + 1) * step - 0.35, y + h), (x + i * step - 0.1, y + h)], ROPE)
        pen.box(x + i * step + 0.12, y + h * 0.6, step - 0.35, h * 0.4, shade(ROPE, 0.6))


def rolled_awning(pen: Pen, x0, x1, y, h) -> None:
    """收起來綁在梁下的條紋布棚：一段紅一段米白，布摺往下垂一點。"""
    rng = pen.rng
    count = max(2, round((x1 - x0) / 5.5))
    step = (x1 - x0) / count
    sag = [0.0] + [rng.uniform(0.2, 1.1) for _ in range(count - 1)] + [0.0]
    outline = [(x0, y)] + [(x1, y)] + [(x0 + i * step, y + h + sag[i]) for i in range(count, -1, -1)]
    pen.poly([(px, py + (0.45 if py > y else 0)) for px, py in outline], INK)
    inside = pen.poly(outline, CLOTH)
    for i in range(count):
        tone = CLOTH if i % 2 else CLOTH_PALE
        a, b = x0 + i * step, x0 + (i + 1) * step
        pen.poly([(a + 0.7, y), (b + 0.7, y), (b - 0.4, y + h + 2), (a - 0.4, y + h + 2)], tone, clip=inside)
    pen.box(x0, y + h * 0.62, x1 - x0, h, INK + (110,), clip=inside)
    pen.box(x0, y + 0.35, x1 - x0, 0.7, (255, 240, 220, 46), clip=inside)
    for _ in range(count * 3):
        fx = rng.uniform(x0, x1)
        pen.line([(fx, y), (fx - 0.5, y + h * 0.5), (fx - 1.3, y + h + 1)], INK + (120,), 0.2, inside)


def stall(pen: Pen) -> None:
    """攤道：木板鋪面、舊木梁，梁下綁著收起來的布棚；木頭斜撐用鐵片鎖在牆上，柱子站在灌了水泥的鐵罐裡。"""
    rng = pen.rng
    pen.at("run")
    plank(pen, 0, 4.0, 96, 7.6, OLD, ends=(False, False))
    worn(pen, 36, 4.4, 20, 6.9)
    for a, b in ((7, 35), (57, 87)):
        rolled_awning(pen, a, b, 6.0, 4.6)
        for t in np.linspace(a + 2, b - 4, 3):
            lashing(pen, t, 4.2, 1.7, 7.3, 2)
    for x in (42, 47.5, 92.5):
        nail(pen, x, 7.4, rng.uniform(1.5, 3.5))
    x = 0.0
    for width in (22, 17, 25, 14, 18):   # 鋪面：一塊一塊長短不一，有一塊換過新的
        plank(pen, x, 0.0, width, 4.4, shade(WOOD, rng.uniform(0.86, 1.12)) if width != 14 else (124, 106, 84))
        worn(pen, x, 0.4, width, 3.7)
        nail(pen, x + 1.8, 2.3, 1.7)
        nail(pen, x + width - 1.8, 2.3)
        x += width
    for name, outer in (("left", 0), ("right", 1)):
        pen.at(name)
        flip = (lambda a, w: 10 - a - w) if outer else (lambda a, w: a)
        plank(pen, flip(1.2, 8.8), 4.0, 8.8, 7.6, OLD, ends=(not outer, bool(outer)))
        plank(pen, flip(0, 10), 0.0, 10, 4.4, shade(WOOD, 1.05), ends=(not outer, bool(outer)))
        nail(pen, flip(2.2, 0), 2.3)
        lashing(pen, flip(3.6, 3.2), 4.0, 3.2, 7.6, 4)
        tail = flip(5.0, 0)
        pen.line([(tail, 11.2), (tail + 0.5, 12.6), (tail - 0.2, 13.8)], INK, 0.9)
        pen.line([(tail, 11.2), (tail + 0.5, 12.6), (tail - 0.2, 13.6)], ROPE, 0.45)
    # 斜撐：牆在左邊（遊戲裡朝另一邊時左右翻過來），x=4 是固定點
    pen.at("brace")
    pen.poly([(4.2, 16.6), (15.8, 0), (19.4, 0), (6.6, 19.2)], INK)
    strut = pen.poly([(4.9, 16.6), (16.3, 0), (18.6, 0), (6.5, 18.2)], OLD)
    pen.poly([(4.9, 16.6), (16.3, 0), (17.0, 0), (5.3, 17.2)], shade(OLD, 1.45), clip=strut)
    pen.poly([(5.9, 18.2), (17.8, 0), (18.6, 0), (6.5, 18.6)], shade(OLD, 0.55), clip=strut)
    for _ in range(9):
        o = rng.uniform(0.2, 1.8)
        s = rng.uniform(0, 0.6)
        pen.line([(5 + o + 11.4 * s, 16.8 - 16.6 * s), (5 + o + 11.4 * (s + 0.3), 16.8 - 16.6 * (s + 0.3))], shade(OLD, 0.6) + (150,), 0.2, strut)
    plank(pen, 1.6, 0, 4.8, 20.5, shade(OLD, 0.92), upright=True)
    pen.box(1.6, 20.1, 4.8, 0.5, INK)
    for y in (3.4, 15.2):
        pen.box(0.7, y, 6.6, 3.0, INK)
        pen.box(1.1, y + 0.35, 5.8, 2.3, IRON)
        pen.box(1.1, y + 0.35, 5.8, 0.6, shade(IRON, 1.45))
        pen.box(1.1, y + 1.7, 5.8, 0.95, RUST + (170,))
        nail(pen, 2.2, y + 1.4, 1.6)
        nail(pen, 5.8, y + 1.4, 1.6)
    pen.at("post")
    plank(pen, 2, 0, 6, 32, OLD, upright=True)
    pen.at("cap")
    plank(pen, 1.0, 0, 12, 3.4, OLD)
    nail(pen, 3.4, 1.8, 2)
    nail(pen, 10.6, 1.8, 1.4)
    pen.at("foot")   # 灌了水泥的油漆罐
    pen.poly([(2.6, 1.4), (15.4, 1.4), (14.8, 10), (3.2, 10)], INK)
    tin = pen.poly([(3.1, 1.8), (14.9, 1.8), (14.4, 9.6), (3.6, 9.6)], (92, 98, 100))
    pen.box(3, 1.8, 2.6, 8, (150, 156, 156), clip=tin)
    pen.box(10.8, 1.8, 5, 8, (48, 50, 56), clip=tin)
    pen.box(3, 5.0, 12, 0.5, INK + (150,), clip=tin)
    pen.poly([(6, 6), (9, 5.4), (13, 7.2), (14.6, 9.8), (3.4, 9.8), (4.4, 7.6)], RUST + (165,), clip=tin)
    pen.poly([(2.2, 0.6), (15.8, 0.6), (15.8, 2.4), (2.2, 2.4)], INK)
    pen.box(2.7, 1.0, 12.6, 1.0, (128, 126, 120))
    pen.at("hanger")
    pen.box(1.4, 0, 3.0, 32, INK)
    for y in np.arange(0, 32, 2):
        pen.poly([(1.8, y + 0.2), (4.0, y - 0.9), (4.0, y + 0.7), (1.8, y + 1.8)], ROPE)
        pen.poly([(3.0, y - 0.4), (4.0, y - 0.9), (4.0, y + 0.7), (3.0, y + 1.2)], shade(ROPE, 0.62))
    stain(pen, (44, 34, 28), 0.5)


def stain(pen: Pen, tone, strength) -> None:
    """從固定點往下流的水痕和鏽：上面窄而深，越往下越淡，幾道長短不一。"""
    rng = pen.rng
    pen.at("stain")
    for x, wide, long, color in ((8, 2.6, 34, tone), (6.4, 1.1, 25, RUST), (9.4, 0.9, 30, tone), (10.4, 0.7, 17, RUST), (4.9, 0.7, 13, tone)):
        steps = 14
        for k in range(steps):
            t = k / steps
            drift = np.sin(t * 5 + x) * 0.35
            half = wide * (1 - t * 0.6) * 0.5 * rng.uniform(0.85, 1.15)
            alpha = int(255 * strength * (1 - t) ** 1.3 * 0.62)
            pen.poly([(x + drift - half, t * long), (x + drift + half, t * long), (x + drift + half * 0.95, (t + 1 / steps) * long), (x + drift - half * 0.95, (t + 1 / steps) * long)],
                     tuple(color) + (alpha,), blur=0.22)


LOOKS = {"stall": (stall, 160)}


def build(name: str) -> Path:
    draw, seed = LOOKS[name]
    pen = Pen(seed)
    draw(pen)
    small = np.asarray(pen.image.convert("RGBa").resize((SIZE[0] * PX, SIZE[1] * PX), Image.LANCZOS).convert("RGBA"))
    folder = ROOT / "art/environment/decks"
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / f"{name}.png"
    soften(Image.fromarray(small, "RGBA"), 24).save(path)
    normal = depth_normals.depth_normal_map(small.astype(np.float32) / 255.0, "flat", round_px=5.0)
    Image.fromarray((normal * 255.0 + 0.5).astype(np.uint8), "RGBA").save(folder / f"{name}_n.png")
    print(path.relative_to(ROOT))
    return path


if __name__ == "__main__":
    for look in sys.argv[1:] or LOOKS:
        build(look)
