"""凜坐著看的本子（NE-683）：128×160，斜斜朝著她攤開，鏡頭看到的是黑封面、書脊和一點頁邊；和闔上的那張同一本（紅色鬆緊帶、角泡過水）。
python art_src/environment/pawnshop_kitchen/paint_notebook_reading.py → rin_notebook/rin_notebook__reading.png"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[3] / "art/environment/scene_props/rin_notebook/rin_notebook__reading.png"
W, H, S = 128, 160, 8
SPINE = np.array([62.0, 146.0])                       # 書脊下端：手托在這裡
UP, OUT_EDGE = np.array([58.0, -112.0]), np.array([-46.0, -22.0])   # 書脊往上、書脊往翻開的那一邊
PAGES = np.array([-7.0, -1.6])                       # 頁邊的厚度，朝她那一側
at = lambda u, v, p=0.0: tuple((SPINE + UP * u + OUT_EDGE * v + PAGES * p) * S)


def layer(): i = Image.new("RGBA", (W * S, H * S)); return i, ImageDraw.Draw(i)


def inside(img, shape):
    m = Image.new("L", img.size); ImageDraw.Draw(m).polygon(shape, fill=255)
    a = np.asarray(img).copy(); a[..., 3] = (a[..., 3] * (np.asarray(m) / 255.0)).astype(np.uint8); return Image.fromarray(a)


img, d = layer()
# 另一半攤在後面，只露出上緣一條頁和封面
d.polygon([at(1, 0), at(1.05, .1), at(1.075, 1.02, 1.1), at(1, 1)], fill=(20, 21, 27, 255))
d.polygon([at(1, .06), at(1.03, .16), at(1.05, .98, .9), at(1, 1, .9)], fill=(196, 188, 166, 255))
# 頁邊：一疊紙，微微外弓
bow = [at(u, 1, 1 + .28 * np.sin(np.pi * u)) for u in np.linspace(.015, .985, 24)]
d.polygon([at(.985, .96)] + bow[::-1] + [at(.015, .96)], fill=(214, 206, 184, 255))
for k in (.3, .55, .8):
    d.line([at(u, 1, k * (1 + .28 * np.sin(np.pi * u))) for u in np.linspace(.03, .97, 24)], fill=(158, 148, 128, 255), width=round(.7 * S))
d.line(bow, fill=(120, 110, 94, 255), width=round(1.1 * S))
# 封面：上緣受光、靠書脊暗；角磨圓
cover = [at(0, .05), at(0, .94), at(.03, 1.0), at(.965, 1.0), at(1, .93), at(1, .05), at(.985, 0), at(.015, 0)]
d.polygon(cover, fill=(33, 34, 42, 255))
shade, e = layer()
e.polygon([at(0, 0), at(1, 0), at(1, .3), at(0, .3)], fill=(10, 10, 14, 170)); e.polygon([at(.55, .45), at(1, .45), at(1, 1), at(.55, 1)], fill=(92, 94, 106, 95))
img = Image.alpha_composite(img, inside(shade.filter(ImageFilter.GaussianBlur(5 * S)), cover))
stain, e = layer(); e.ellipse([*(np.array(at(.12, .8)) - 17 * S), *(np.array(at(.12, .8)) + 17 * S)], fill=(92, 80, 68, 120))
img = Image.alpha_composite(img, inside(stain.filter(ImageFilter.GaussianBlur(4 * S)), cover)); d = ImageDraw.Draw(img)
d.line([at(.01, .13), at(.99, .13)], fill=(58, 59, 68, 255), width=round(1.3 * S))                  # 書脊的摺痕
d.line([at(.0, .8), at(1, .8)], fill=(132, 30, 36, 255), width=round(3 * S))                       # 紅色鬆緊帶
d.line([at(.03, 1), at(.965, 1), at(1, .93), at(1, .05)], fill=(96, 97, 108, 255), width=round(1.4 * S), joint="curve")   # 封面邊的反光
d.line([at(.985, 0), at(.015, 0), at(0, .05), at(0, .94)], fill=(12, 12, 16, 255), width=round(1.8 * S), joint="curve")
for u, v in ((.955, .9), (.05, .93)):                                                               # 磨白的角
    x, y = at(u, v); d.ellipse([x - 1.6 * S, y - 1.3 * S, x + 1.6 * S, y + 1.3 * S], fill=(84, 78, 72, 255))
# 她的拇指壓在頁緣上：下半截被托著書脊的那隻手蓋住（手的圖層在本子前面）
thumb = [np.array(p) * S for p in ((17, 122), (21, 106), (28, 88), (34, 77), (40, 69))]
for grow, tone in ((7.2, (58, 32, 26, 255)), (6.0, (222, 160, 124, 255))):
    for a, b in zip(thumb, thumb[1:]):
        for t in np.linspace(0, 1, 24):
            x, y = a + (b - a) * t; r = grow * S * (1 - .012 * max(0, 104 - y / S) * .55); d.ellipse([x - r, y - r, x + r, y + r], fill=tone)
shade, e = layer()
for a, b in zip(thumb, thumb[1:]):
    e.line([tuple(a + np.array([4.2, 2.4]) * S), tuple(b + np.array([4.2, 2.4]) * S)], fill=(150, 88, 66, 200), width=3 * S)
img = Image.alpha_composite(img, shade.filter(ImageFilter.GaussianBlur(1.1 * S))); d = ImageDraw.Draw(img)
d.line([(36 * S, 68.5 * S), (39.5 * S, 65.5 * S), (43 * S, 67 * S)], fill=(244, 200, 172, 255), width=round(1.4 * S), joint="curve")   # 指甲的光
img.resize((W, H), Image.LANCZOS).save(OUT); print(OUT)
