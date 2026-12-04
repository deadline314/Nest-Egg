"""第四章回到當舖（ch4_t_homecoming）桌上的紙：原帳副本平放的樣子，以及空白標籤（拿在手上、平放）。

側面看桌面，紙放下後只剩薄薄一片；每一種狀態的畫布大小相同，換貼圖時位置不跳。
用法：python tools/assets/homecoming_papers.py
"""
from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / 'art/environment/stages'
SS = 8
LINE, PAPER, SHADE, INK, RUST = '#2a2420', '#efe6d2', '#cbbd9f', '#8d8577', '#9c4a34'


def canvas(size, draw):
    im = Image.new('RGBA', (size[0] * SS, size[1] * SS))
    draw(ImageDraw.Draw(im), lambda pts: [(x * SS, y * SS) for x, y in pts])
    return im.resize(size, Image.LANCZOS)


def ledger_flat(d, p):
    """96×96，底邊 y=84（和 art/items/world/document.png 的紙底同一條線）：一疊裝訂過的影本，微微翹起一角。"""
    d.polygon(p([(8, 84), (14, 66), (78, 63), (90, 84)]), fill=LINE)
    d.polygon(p([(11, 80), (16, 68), (77, 65), (86, 80)]), fill=PAPER)
    d.polygon(p([(11, 80), (86, 80), (87, 82), (11, 82)]), fill=SHADE)
    for y, a, b in ((70, 22, 62), (73.5, 21, 70), (77, 20, 54)):
        d.line(p([(a, y), (b, y)]), fill=INK, width=int(1.4 * SS))


def tag(d, p):
    """64×100：對摺角的空白厚紙標籤，上端有補強圈與麻繩。"""
    d.line(p([(32, 22), (27, 8), (32, 2), (37, 8), (32, 22)]), fill='#8a7650', width=int(2.6 * SS))
    d.polygon(p([(20, 12), (44, 12), (56, 26), (56, 98), (8, 98), (8, 26)]), fill=LINE)
    d.polygon(p([(21, 15), (43, 15), (53, 27), (53, 95), (11, 95), (11, 27)]), fill=PAPER)
    d.polygon(p([(44, 30), (53, 27), (53, 95), (40, 95)]), fill=SHADE)
    d.ellipse(p([(25, 19), (39, 33)]), fill=RUST)
    d.ellipse(p([(29, 23), (35, 29)]), fill=LINE)


def tag_flat(d, p):
    d.line(p([(52, 92), (60, 90), (63, 95)]), fill='#8a7650', width=int(2.6 * SS))
    d.polygon(p([(1, 98), (6, 86), (50, 85), (58, 91), (54, 98)]), fill=LINE)
    d.polygon(p([(5, 95), (9, 88), (49, 87), (54, 91), (51, 95)]), fill=PAPER)
    d.ellipse(p([(44, 88.5), (51, 92.5)]), fill=RUST)


def main():
    for name, size, draw in (('ledger_flat', (96, 96), ledger_flat), ('tag', (64, 100), tag), ('tag_flat', (64, 100), tag_flat)):
        canvas(size, draw).save(OUT / f'ch4_homecoming_{name}.png', optimize=True)


if __name__ == '__main__':
    main()
