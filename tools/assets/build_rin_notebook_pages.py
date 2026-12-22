"""凜的小本子特寫（rin_notebook__page_*.png）：紙不變，上面的字一筆一筆畫，不用字型。

每個數字是幾條手寫筆畫，每次寫都有一點歪、大小、墨色與粗細的差別；同一筆金額在五張圖上完全一樣（種子跟著那一筆走），
切換時只會多出新寫的東西。用法：python tools/assets/build_rin_notebook_pages.py
"""
from __future__ import annotations

import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ART = Path(__file__).resolve().parents[2] / "art/environment/scene_props/rin_notebook"
SCALE = 4
RULE, ROW = 118, 64                  # 第一條橫線的 y、行距
LEFT, RIGHT = 150, 712               # 兩頁開始寫字的 x
OLD_INK, INK = (62, 64, 92), (26, 28, 50)
OLD = ("3,200", "8,900", "14,000", "19,600", "25,300")
CLEAN_FROM, WRITTEN = 440, (112, 440, 54, 420)     # 左頁沒寫過字的欄；寫過字的範圍（左、右、上、下）
RULE_FROM = 130

# 筆畫：0～1 是字高，y 往下；寬度另外給。點之間用平滑曲線接。
GLYPHS: dict[str, tuple[float, tuple[tuple[tuple[float, float], ...], ...]]] = {
    "0": (0.56, (((.33, .04), (.10, .22), (.05, .58), (.20, .95), (.42, .90), (.53, .52), (.46, .14), (.27, .03)),)),
    "1": (0.34, (((.06, .22), (.21, .03), (.20, .45), (.17, .98)),)),
    "2": (0.56, (((.07, .22), (.20, .04), (.42, .08), (.44, .32), (.26, .66), (.04, .95), (.10, .93), (.32, .92), (.55, .95)),)),
    "3": (0.52, (((.08, .12), (.27, .02), (.43, .17), (.36, .37), (.19, .45), (.38, .50), (.48, .73), (.30, .97), (.03, .88)),)),
    "4": (0.58, (((.33, .03), (.19, .34), (.03, .64), (.28, .63), (.56, .60)), ((.42, .36), (.39, .66), (.36, 1.02)))),
    "5": (0.54, (((.14, .07), (.11, .26), (.08, .46), (.28, .39), (.47, .56), (.41, .86), (.20, .98), (.02, .88)), ((.13, .07), (.30, .06), (.51, .02)))),
    "6": (0.52, (((.41, .03), (.20, .24), (.06, .60), (.14, .93), (.36, .95), (.46, .72), (.32, .52), (.10, .64)),)),
    "7": (0.52, (((.03, .09), (.24, .08), (.49, .04), (.36, .38), (.24, .70), (.17, 1.0)),)),
    "8": (0.52, (((.40, .13), (.23, .02), (.10, .17), (.22, .41), (.43, .64), (.38, .92), (.17, .97), (.06, .77), (.20, .52), (.41, .29), (.40, .11)),)),
    "9": (0.52, (((.43, .16), (.24, .03), (.07, .21), (.17, .44), (.37, .37), (.44, .13), (.41, .50), (.30, 1.0)),)),
    ",": (0.13, (((.06, .90), (.08, .99), (.00, 1.15)),)),
    "明": (0.98, (((.06, .16), (.07, .50), (.08, .80)), ((.06, .17), (.22, .14), (.36, .13), (.36, .45), (.35, .78)),
                ((.09, .45), (.22, .43), (.33, .42)), ((.09, .77), (.22, .75), (.35, .73)),
                ((.55, .08), (.55, .45), (.50, .76), (.38, 1.0)), ((.56, .09), (.72, .06), (.90, .05), (.90, .50), (.90, .93), (.85, .97), (.77, .89)),
                ((.57, .34), (.72, .32), (.88, .31)), ((.55, .58), (.72, .56), (.88, .55)))),
    "早": (0.94, (((.22, .06), (.24, .28), (.26, .50)), ((.23, .07), (.48, .04), (.73, .03), (.71, .25), (.69, .46)),
                ((.26, .27), (.48, .25), (.69, .24)), ((.27, .49), (.48, .47), (.69, .45)),
                ((.02, .72), (.30, .69), (.62, .66), (.95, .65)), ((.49, .50), (.49, .78), (.47, 1.06)))),
}


def _curve(points: list[tuple[float, float]]) -> list[tuple[float, float]]:
    """經過每一點的平滑曲線（Catmull-Rom）。"""
    out = []
    ends = [points[0], *points, points[-1]]
    for a, b, c, d in zip(ends, ends[1:], ends[2:], ends[3:]):
        steps = max(2, int(math.dist(b, c)))
        for i in range(steps):
            t = i / steps
            out.append(tuple(.5 * (2 * q + (r - p) * t + (2 * p - 5 * q + 4 * r - s) * t * t + (3 * q - p - 3 * r + s) * t ** 3)
                             for p, q, r, s in zip(a, b, c, d)))
    return [*out, points[-1]]


class Pen:
    """在紙上寫字；同一個種子寫出來的那一筆永遠一樣。"""

    def __init__(self, paper: Image.Image) -> None:
        self.image = paper.convert("RGB")

    def _stroke(self, points: list[tuple[float, float]], width: float, ink: tuple[int, int, int], rng: random.Random) -> None:
        layer = Image.new("L", (self.image.width * SCALE, self.image.height * SCALE), 0)
        draw = ImageDraw.Draw(layer)
        path = _curve([(x * SCALE, y * SCALE) for x, y in points])
        phase, strength = rng.uniform(0, 6.28), rng.uniform(.80, .97)
        for i, (x, y) in enumerate(path):
            t = i / max(1, len(path) - 1)
            taper = min(1.0, .62 + 5 * t, .45 + 5 * (1 - t))           # 起筆頓一下，收筆變細
            r = width * SCALE * .5 * taper * (1 + .13 * math.sin(phase + t * 7))
            shade = int(255 * strength * (1 - .13 * (.5 + .5 * math.sin(phase * 2 + t * 11))))
            draw.ellipse((x - r, y - r, x + r, y + r), fill=shade)
        self.image.paste(ink, mask=layer.resize(self.image.size, Image.LANCZOS))

    def write(self, text: str, x: float, base: float, height: float, width: float, ink: tuple[int, int, int], seed: str) -> float:
        """從 x 開始寫在 base 這條線上，回傳寫完的 x。"""
        rng = random.Random(f"{seed}:{text}")
        slope = rng.uniform(-.045, .012)          # 越寫越往上飄一點
        start = x
        for glyph in text:
            advance, strokes = GLYPHS[glyph]
            size = height * rng.uniform(.92, 1.07)
            lean, sink = rng.uniform(.02, .16), rng.uniform(-.045, .045) * height
            shade = rng.uniform(.88, 1.18)
            colour = tuple(min(255, int(c * shade)) for c in ink)
            for stroke in strokes:
                points = []
                for px, py in stroke:
                    px, py = px + rng.uniform(-.016, .016), py + rng.uniform(-.016, .016)
                    points.append((x + (px + (1 - py) * lean) * size, base + sink + (x - start) * slope + (py - 1) * size))
                self._stroke(points, width * rng.uniform(.9, 1.12), colour, rng)
            x += (advance + (.02 if glyph == "," else rng.uniform(.07, .13))) * size
        return x

    def strike(self, x0: float, x1: float, y: float, width: float, ink: tuple[int, int, int], seed: str) -> None:
        """手畫的刪除線：起點、終點、弧度每一條都不同。"""
        rng = random.Random(f"strike:{seed}")
        span = x1 - x0
        x0, x1 = x0 - rng.uniform(4, 16), x1 + rng.uniform(2, 24)
        drop, bow = rng.uniform(-.09, .03) * span, rng.uniform(-.035, .035) * span
        points = [(x0 + (x1 - x0) * t, y + drop * (t - .5) + bow * math.sin(math.pi * t) + rng.uniform(-1.6, 1.6)) for t in (0, .22, .5, .78, 1)]
        self._stroke(points, width * rng.uniform(.85, 1.2), ink, rng)


def clean_page() -> Image.Image:
    """沒有字的紙：左頁寫過字的地方用同一列沒寫過的紙補回來。"""
    pixels = np.asarray(Image.open(ART / "rin_notebook__page_blank.png").convert("RGB")).copy()
    left, right, top, bottom = WRITTEN
    unwritten = pixels[top:bottom, CLEAN_FROM:CLEAN_FROM + 140]
    pixels[top:bottom, left:right] = np.median(unwritten, axis=1, keepdims=True)
    pixels[top:bottom, left:RULE_FROM] = np.median(unwritten, axis=(0, 1))       # 橫線從頁邊往內一點才開始
    return Image.fromarray(pixels)


def pages() -> dict[str, Image.Image]:
    pen = Pen(clean_page())
    out = {}

    def keep(name: str) -> None:
        out[name] = pen.image.copy()

    for i, amount in enumerate(OLD):
        base = RULE - 3 + ROW * i
        start = LEFT + random.Random(amount).uniform(-7, 9)
        end = pen.write(amount, start, base, 43, 3.6, OLD_INK, "old")
        pen.strike(start, end, base - 21, 3.2, OLD_INK, amount)
    keep("blank")
    pen.write("27,400", RIGHT, RULE + ROW * 2 - 4, 98, 7.0, INK, "owed")
    keep("27400")
    end = pen.write("800", RIGHT + 6, RULE + ROW * 5 - 6, 94, 7.0, INK, "pay")
    keep("800")
    pen.strike(RIGHT + 6, end, RULE + ROW * 5 - 52, 6.4, INK, "pay")
    keep("800_struck")
    pen.write("明早", 868, RULE + ROW * 8 - 8, 104, 6.2, INK, "morning")
    keep("morning")
    return out


if __name__ == "__main__":
    for name, page in pages().items():
        page.save(ART / f"rin_notebook__page_{name}.png")
        print(f"rin_notebook__page_{name}.png")
