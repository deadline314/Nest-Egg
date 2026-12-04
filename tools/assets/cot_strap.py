"""擔架綁帶（S13）：從側欄往上繞過她的身體的兩條織帶，一張圖左右並排（左＝胸前，右＝骨盆，身體較低所以較短）。

側面看，帶子貼著圓的身體往外鼓一點，到身體上緣時往另一側彎過去（上端收成斜的弧）；兩邊有車縫的亮邊，下段有和擔架貼圖一樣的小扣具。
用法：python tools/assets/cot_strap.py
"""
import math
from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / 'art/environment/scene_props/ch2_medic_transport/ch2_medic_transport__strap_over.png'
CELL = 72          # 每一條佔的寬度
HEIGHTS = (356, 296)
SS = 4             # 放大畫再縮小，線條才平滑
LINE, WEB, EDGE, SHADE, METAL = '#15161d', '#33353f', '#4d505d', '#23252e', '#a9adb8'


def strap(h):
    im = Image.new('RGBA', (CELL * SS, h * SS))
    d = ImageDraw.Draw(im)

    def at(t, u):
        """t：0＝身體上緣、1＝床墊邊；u：-1～1＝帶子左右緣。"""
        over = max(0.0, 1.0 - t / 0.16)                      # 上端往另一側彎過去
        half = 19.0 - 4.0 * over
        x = CELL / 2 - 6 + 9.0 * math.sin(math.pi * min(1.0, t * 1.05)) + 6.0 * over ** 2 + u * half
        y = t * h + (5.0 * (1 - u * u) * -1 + 7.0 * (u + 1) * 0.5) * over + 6
        return (x * SS, min(y, h - 1) * SS)

    def band(t0, t1, u0, u1, color):
        ts = [t0 + (t1 - t0) * i / 60 for i in range(61)]
        us = [u0 + (u1 - u0) * i / 12 for i in range(13)]
        d.polygon([at(t, u1) for t in ts] + [at(t1, u) for u in reversed(us)]
                  + [at(t, u0) for t in reversed(ts)] + [at(t0, u) for u in us], fill=color)

    band(0, 1, -1, 1, LINE)
    band(0.012, 1, -.82, .82, WEB)
    band(0.012, 1, .36, .82, SHADE)
    band(0.012, 1, -.82, -.62, EDGE)
    band(0.012, .05, -.82, .82, EDGE)       # 繞過身體上緣的地方接到光
    b = .74                                  # 扣具
    band(b, b + 30 / h, -1.35, 1.35, LINE)
    band(b + 4 / h, b + 26 / h, -1.15, 1.15, METAL)
    band(b + 10 / h, b + 20 / h, -.8, .8, LINE)
    return im.resize((CELL, h), Image.LANCZOS)


def main():
    sheet = Image.new('RGBA', (CELL * len(HEIGHTS), max(HEIGHTS)))
    for i, h in enumerate(HEIGHTS):
        sheet.paste(strap(h), (i * CELL, 0))
    sheet.save(OUT, optimize=True)


if __name__ == '__main__':
    main()
