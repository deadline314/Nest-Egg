"""守門人機器會動的零件（NE-640，待看 25）：每一節都插在上一節裡、每根軸都有座，動起來不會分開。
漆和鋼材都裁自 gantry_source.png（原本的門架），顏色、磨損和受光方向才會一樣。圖的密度：8 像素＝1 世界像素。
輸出到 art/weapons/janus_gantry/：gantry（門架加上束環、接線盒、柱腳座、齒輪箱的外框）、seat（單獨的椅子，畫在夾臂前面）和一節一節的零件。
每張圖的原點（接在上一節的那一點）印在最後，和 JanusGantry.ORIGIN 是同一組數字。
用法：python art_src/weapons/janus_gantry/build_machine.py"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).parent
ART = HERE.parents[2] / "art/weapons/janus_gantry"
K = 8
INK = (17, 18, 21, 255)
EDGE = (240, 226, 196, 255)
SMOOTH = 3
GANTRY = Image.open(HERE / "gantry_source.png").convert("RGBA")
PAINT_H = GANTRY.crop((34, 14, 574, 68))
STEEL_H = GANTRY.crop((34, 78, 574, 102))
PAINT_V = GANTRY.crop((494, 90, 546, 660))
# 門架圖往外加的邊（左右、上）：接線盒比頂梁高，電纜比後柱寬。
SIDE, ROOF = 64, 72
CHAIR_TOP = 375


def shade(im, stops, vertical):
    """順著一個方向上明暗：stops 是（位置 0～1, 倍率）。"""
    a = np.array(im).astype(np.float32)
    n = a.shape[1 if vertical else 0]
    m = np.interp(np.linspace(0, 1, n), [s[0] for s in stops], [s[1] for s in stops])
    a[..., :3] *= m[None, :, None] if vertical else m[:, None, None]
    return Image.fromarray(a.clip(0, 255).astype(np.uint8))


def tile(src, w, h, off=0):
    """裁一塊材料，不夠長就鏡射接下去，不拉伸花紋。"""
    if src.height < h or src.width < w:
        out = Image.new("RGBA", (max(w, src.width), max(h, src.height)))
        for j, y in enumerate(range(0, out.height, src.height)):
            for i, x in enumerate(range(0, out.width, src.width)):
                t = src.transpose(Image.FLIP_LEFT_RIGHT) if i % 2 else src
                out.paste(t.transpose(Image.FLIP_TOP_BOTTOM) if j % 2 else t, (x, y))
        src = out
    x, y = off % max(1, src.width - w + 1), off % max(1, src.height - h + 1)
    return src.crop((x, y, x + w, y + h))


def framed(im, r=5, line=4):
    """圓角、黑邊。"""
    big = (im.width * SMOOTH, im.height * SMOOTH)
    box = (0, 0, big[0] - 1, big[1] - 1)
    mask, ink = Image.new("L", big), Image.new("RGBA", big)
    ImageDraw.Draw(mask).rounded_rectangle(box, r * SMOOTH, fill=255)
    ImageDraw.Draw(ink).rounded_rectangle(box, r * SMOOTH, outline=INK, width=line * SMOOTH)
    im = im.copy()
    im.putalpha(mask.resize(im.size, Image.LANCZOS))
    im.alpha_composite(ink.resize(im.size, Image.LANCZOS))
    return im


def steel(w, h, off=0, bright=1.0, vertical=False, r=5):
    source = STEEL_H if h <= 24 else STEEL_H.resize((540, h if h >= 130 else max(h, 60)), Image.LANCZOS)
    stops = [(0, 0.9), (0.12, 1.35), (0.3, 1.12), (0.62, 0.97), (1, 0.74)]
    return framed(shade(tile(source, w, h, off), [(p, m * bright) for p, m in stops], vertical), r)


def paint_h(w, h, off=0):
    low = max(8, int(h * 0.26))
    im = tile(PAINT_H.resize((540, h)), w, h, off)
    im.paste(shade(im.crop((0, h - low, w, h)), [(0, 0.66), (1, 0.6)], False), (0, h - low))
    d = ImageDraw.Draw(im)
    d.line((0, h - low, w, h - low), fill=INK, width=2)
    d.line((5, 5, w - 6, 5), fill=EDGE, width=2)
    return framed(im)


def paint_v(w, h, off=0):
    far = int(w * 0.24)
    im = tile(PAINT_V.resize((w, 570)), w, h, off)
    im.paste(shade(im.crop((w - far, 0, w, h)), [(0, 0.68), (1, 0.6)], True), (w - far, 0))
    d = ImageDraw.Draw(im)
    d.line((w - far, 0, w - far, h), fill=INK, width=2)
    d.line((5, 5, 5, h - 6), fill=EDGE, width=2)
    return framed(im)


def bolt(im, *spots, r=5):
    d = ImageDraw.Draw(im)
    for x, y in spots:
        d.ellipse((x - r, y - r, x + r, y + r), fill=(126, 124, 118, 255), outline=INK, width=2)
        d.line((x - r + 3, y + 1, x + r - 3, y - 1), fill=(48, 49, 52, 255), width=2)
    return im


def ring(r, hub=0.45):
    """軸的端蓋。"""
    s = int(r * 2)
    im = Image.new("RGBA", (s * SMOOTH, s * SMOOTH))
    d = ImageDraw.Draw(im)
    m, c, h = 2 * SMOOTH, r * SMOOTH, r * hub * SMOOTH
    n, e = m + 5 * SMOOTH, s * SMOOTH - m
    d.ellipse((m, m, e, e), fill=(112, 112, 113, 255), outline=INK, width=4 * SMOOTH)
    d.arc((n, n, e - 5 * SMOOTH, e - 5 * SMOOTH), 190, 300, fill=(160, 157, 150, 255), width=2 * SMOOTH)
    d.ellipse((c - h, c - h, c + h, c + h), fill=(48, 49, 54, 255), outline=INK, width=3 * SMOOTH)
    d.arc((c - h * 0.6, c - h * 0.6, c + h * 0.6, c + h * 0.6), 190, 300, fill=(120, 118, 114, 255), width=2 * SMOOTH)
    return im.resize((s, s), Image.LANCZOS)


class Board:
    """一塊畫布，座標用世界像素；origin 是原點在圖上的像素。"""

    def __init__(self, w, h, ox, oy):
        self.im, self.origin = Image.new("RGBA", (w, h)), (ox, oy)

    def at(self, x, y):
        return self.origin[0] + x * K, self.origin[1] + y * K

    def put(self, im, x, y, gx=0.5, gy=0.5):
        px, py = self.at(x, y)
        self.im.alpha_composite(im, (round(px - im.width * gx), round(py - im.height * gy)))

    def plate(self, poly, bolts=()):
        """任意形狀的鋼板：裁鋼材、描邊、鎖螺絲。"""
        poly = [self.at(*p) for p in poly]
        x0, y0 = int(min(p[0] for p in poly)), int(min(p[1] for p in poly))
        w, h = int(max(p[0] for p in poly)) - x0 + 1, int(max(p[1] for p in poly)) - y0 + 1
        im = shade(tile(STEEL_H.resize((540, max(h, 60))), w, h, 40), [(0, 1.2), (0.4, 1), (1, 0.78)], False)
        pts = [((x - x0) * SMOOTH, (y - y0) * SMOOTH) for x, y in poly]
        mask, ink, line = Image.new("L", (w * SMOOTH, h * SMOOTH)), Image.new("RGBA", (w * SMOOTH, h * SMOOTH)), Image.new("RGBA", (w * SMOOTH, h * SMOOTH))
        ImageDraw.Draw(mask).polygon(pts, fill=255)
        ImageDraw.Draw(line).line(pts + pts[:2], fill=INK, width=7 * SMOOTH, joint="curve")
        ink.paste(line, (0, 0), mask)
        im.putalpha(mask.resize((w, h), Image.LANCZOS))
        im.alpha_composite(ink.resize((w, h), Image.LANCZOS))
        self.im.alpha_composite(bolt(im, *[(self.at(*b)[0] - x0, self.at(*b)[1] - y0) for b in bolts]), (x0, y0))

    def cable(self, pts, w, col):
        big = Image.new("RGBA", (self.im.width * 2, self.im.height * 2))
        d = ImageDraw.Draw(big)
        p = [(x * 2, y * 2) for x, y in (self.at(*q) for q in pts)]
        light = tuple(min(255, int(v * 1.3)) for v in col[:3]) + (255,)
        for width, c, up in ((w + 6, INK, 0), (w, col, 0), (max(2, w // 3), light, w * 0.4)):
            q = [(x, y - up) for x, y in p]
            d.line(q, fill=c, width=int(width * 2), joint="curve")
            for x, y in (q[0], q[-1]):
                d.ellipse((x - width, y - width, x + width, y + width), fill=c)
        self.im.alpha_composite(big.resize(self.im.size, Image.LANCZOS))

    def save(self, name):
        self.im.save(ART / f"{name}.png")
        print(f"{name}: {self.im.size} origin {self.origin}")


def bezier(a, b, c, d, n=24):
    ts = [k / n for k in range(n + 1)]
    return [tuple((1 - t) ** 3 * a[i] + 3 * (1 - t) ** 2 * t * b[i] + 3 * (1 - t) * t * t * c[i] + t ** 3 * d[i] for i in (0, 1)) for t in ts]


def seat():
    """椅子（椅背、椅面、斜撐）單獨一張，位置和門架圖一樣，疊回去看不出來。"""
    im = Image.new("RGBA", GANTRY.size)
    im.paste(GANTRY.crop((121, CHAIR_TOP, 244, 618)), (121, CHAIR_TOP))
    im.paste(GANTRY.crop((138, 618, 244, 762)), (138, 618))
    return im


def gantry():
    b = Board(GANTRY.width + SIDE * 2, GANTRY.height + ROOF, GANTRY.width // 2 + SIDE, GANTRY.height + ROOF)
    corner = (SIDE, ROOF)
    b.im.alpha_composite(GANTRY, corner)
    for s, a, c in ((-1, -32, -21.5), (1, 22, 33.5)):
        # 柱腳插在座裡（蓋住上下兩截的接縫），柱頭和頂梁之間一塊角撐。
        b.plate([(a - 2.2, -20.2), (c + 2.2, -20.2), (c + 4, -13), (a - 4, -13)], [(a - 0.6, -17.6), (c + 0.6, -17.6)])
        b.plate([(s * 21.6, -102), (s * 12.5, -102), (s * 12.5, -100), (s * 19.6, -91.5), (s * 21.6, -91.5)], [(s * 19.8, -99.8), (s * 14.6, -100.9), (s * 20.4, -94)])
        b.put(bolt(steel(44, 128, 30, 1.05), (22, 18), (22, 110), r=6), s * 35.2, -109.1)  # 頂梁兩頭的束環，伸縮樑從這裡出來
    # 齒輪箱的外框：上下兩條抱在柱子上，維修蓋鉸在它的上緣。
    for y in (-67.6, -34.6):
        b.put(bolt(steel(118, 30, 90, 1.1), (12, 15), (106, 15)), -27.4, y)
    box = framed(shade(tile(STEEL_H.resize((1080, 48)), 172, 240, 150), [(0, 1.15), (0.06, 1), (0.9, 0.95), (1, 0.8)], False))
    b.put(bolt(box, (11, 11), (161, 11), (11, 229), (161, 229)), -29.2, -51.2)
    b.im.alpha_composite(seat(), corner)
    # 通訊器坐在接線盒上，線從盒子沿著頂梁走到後柱下去。
    b.cable([(-14, -117), (-30, -117), (-39, -116.6)] + bezier((-39, -116.6), (-42, -115), (-41, -104), (-36, -99)) + [(-34, -93)], 8, (46, 47, 52, 255))
    b.put(bolt(steel(52, 30, 80, 1.15), (38, 15)), -32.4, -91.5)
    for x in (-20, -29):
        b.put(steel(16, 22, 50, 1.2), x, -117)
    b.put(bolt(steel(190, 46, 260, 1.05), (12, 12), (178, 12)), -4, -116, 0.5, 1)
    b.save("gantry")


def arms():
    """兩側的夾臂。往裡伸的方向畫成向右，另一側翻面用。"""
    b = Board(464, 88, 408, 44)  # 伸縮樑：原點在吊座中間，裡面那一頭永遠藏在束環後面
    b.put(paint_h(464, 88, 60), -51, 0, 0, 0.5)
    ImageDraw.Draw(b.im).rounded_rectangle((443, 4, 459, 84), 3, fill=(74, 75, 78, 255), outline=INK, width=3)
    b.save("beam")
    b = Board(112, 296, 56, 64)  # 吊臂外管：原點在管子上緣，上面是鎖在樑上的吊座
    b.put(paint_v(60, 224, 40), 0, 0, 0.5, 0)
    b.put(steel(74, 28, 90, 1.15), 0, 26.3)
    b.plate([(-6.6, -7), (6.6, -7), (6.6, 0), (4.4, 4.5), (-4.4, 4.5), (-6.6, 0)], [(-4.8, -5), (4.8, -5), (-4.8, -1.4), (4.8, -1.4)])
    b.save("hang_outer")
    b = Board(56, 220, 28, 216)  # 中管、內管：原點在下緣
    b.put(steel(42, 216, 120, 1.0, True, 3), 0, 0, 0.5, 1)
    b.put(steel(50, 22, 60, 1.15), 0, -1.2)
    b.save("hang_mid")
    b = Board(28, 216, 14, 216)
    b.put(steel(28, 216, 200, 1.35, True, 3), 0, 0, 0.5, 1)
    b.save("hang_inner")
    b = Board(92, 104, 46, 52)  # 滑座：夾在內管最下面，夾臂的軸鎖在上面
    b.put(bolt(steel(92, 104, 140), (11, 12), (81, 12), (11, 92), (81, 92)), 0, 0)
    b.save("arm_block")
    b = Board(68, 68, 34, 34)
    b.put(ring(34), 0, 0)
    b.save("arm_axle")
    b = Board(212, 76, 0, 38)  # 夾臂外節：原點在軸上
    b.put(paint_h(208, 62, 130), 0, 0, 0, 0.5)
    b.put(steel(26, 76, 60, 1.15), 23, 0, 0, 0.5)
    b.save("arm_outer")
    b = Board(204, 52, 192, 26)  # 夾臂中節、內節：原點在外節伸出去的那一頭
    b.put(steel(200, 42, 20), 1.2, 0, 1, 0.5)
    b.put(steel(20, 52, 90, 1.15), 0, 0)
    b.save("arm_mid")
    b = Board(260, 118, 180, 59)
    b.put(steel(200, 28, 170, 1.35), 2.5, 0, 1, 0.5)
    b.put(steel(34, 118, 10), 1.5, 0, 0, 0.5)
    b.put(framed(shade(Image.new("RGBA", (34, 112), (52, 54, 60, 255)), [(0, 1.3), (0.3, 1), (1, 0.7)], False), 7), 5.1, 0, 0, 0.5)
    b.save("arm_inner")


def front():
    """前柱上的東西：掃描砲的滑軌和滑座、橫桿的軸承座、盾架的夾座；還有接線盒上的線頭。"""
    b = Board(76, 424, 38, 424)  # 滑軌：原點在下緣
    rail = steel(38, 400, 220, 1.25, True, 4)
    d = ImageDraw.Draw(rail)
    for y in range(26, 400, 58):
        d.ellipse((14, y - 5, 24, y + 5), fill=(40, 41, 45, 255))
    b.put(rail, 0, -51.5, 0.5, 0)
    for y in (-50, -19.5, -3):
        b.put(bolt(steel(76, 22, 40, 1.1), (11, 11), (65, 11)), 0, y)
    b.save("scan_rail")
    b = Board(112, 112, 56, 56)
    b.put(bolt(steel(112, 112, 300), (14, 14), (14, 98), (98, 14), (98, 98), r=6), 0, 0)
    b.save("scan_block")
    b = Board(168, 136, 120, 48)  # 軸承座：原點在橫桿的軸
    b.plate([(-14.5, 3), (-5, -5.5), (4.5, -5.5), (5.5, 0), (4.5, 5.2), (-4, 10.8), (-14.5, 10.8)], [(-12.4, 5), (-12.4, 8.8), (-5.5, 8.6)])
    b.save("bar_seat")
    b = Board(72, 46, 64, 23)  # 夾座：原點在盾架的掛耳邊，左半邊抱在柱子上
    b.put(bolt(steel(72, 46, 210, 1.05), (12, 12), (12, 34)), -3.5, 0)
    b.save("shield_shoe")
    b = Board(22, 18, 11, 18)
    b.put(steel(22, 18, 30, 1.2), 0, 0, 0.5, 1)
    b.save("gland")


if __name__ == "__main__":
    gantry()
    corner = GANTRY.width // 2, GANTRY.height
    seat().save(ART / "seat.png")
    print("seat origin", corner)
    arms()
    front()
