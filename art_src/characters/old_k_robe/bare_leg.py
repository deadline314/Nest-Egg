"""睡袍底下的腿（NE-530）：光著的小腿、舊拖鞋。貼圖像素，1 像素 = 0.05 世界像素；膚色照老 K 的手。

由 build.py 呼叫；單獨執行會把兩張圖存到指定的資料夾看。
"""
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 4                                         # 先畫大四倍再縮
LINE, SKIN, SHADE, DEEP = (28, 18, 14), (206, 153, 113), (158, 110, 76), (122, 80, 55)
LEATHER, LEATHER_SHADE, LEATHER_LIGHT, SOLE = (92, 62, 42), (62, 40, 28), (122, 86, 58), (48, 38, 32)
SHIN = 242.2                                  # 膝到腳踝的骨長
KNEE = (62.0, 20.0)
SHIN_SIZE, FOOT_SIZE = (124, 288), (172, 112)
ANKLE = (48.0, 34.0)                          # 腳那張圖上的腳踝；鞋底在它下面 77 像素，和靴子一樣高


def curve(points, steps=14):
    """通過每一點的平滑曲線（Catmull-Rom）。"""
    p = np.array([points[0], *points, points[-1]], float)
    t = np.linspace(0, 1, steps, endpoint=False)[:, None]
    out = [0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3) for a, b, c, d in zip(p, p[1:], p[2:], p[3:])]
    return np.vstack([*out, p[-1:]])


class Sheet:
    def __init__(self, size):
        self.size, self.image = size, Image.new("RGBA", (size[0] * S, size[1] * S))
        self.rng = np.random.default_rng(530)

    def mask(self, points, blur=0.0):
        m = Image.new("L", self.image.size)
        ImageDraw.Draw(m).polygon([tuple(q * S) for q in points], fill=255)
        return m.filter(ImageFilter.GaussianBlur(blur * S)) if blur else m

    def fill(self, points, colour, inside=None, blur=0.0):
        m = self.mask(points, blur)
        if inside is not None:
            m = Image.fromarray(np.minimum(np.array(m), np.array(self.mask(inside))))
        self.image.alpha_composite(Image.merge("RGBA", [*(Image.new("L", m.size, c) for c in colour), m]))

    def line(self, points, width=3.2, colour=LINE, taper=True):
        """手畫的線：粗細慢慢變，兩端收細。"""
        d, n = ImageDraw.Draw(self.image), len(points)
        wobble = np.interp(np.arange(n), np.linspace(0, n - 1, 7), self.rng.uniform(0.8, 1.15, 7))
        dense = np.linspace(0, n - 1, n * 6)
        for at in dense:
            x, y = (np.interp(at, np.arange(n), points[:, i]) * S for i in (0, 1))
            r = width * S / 2 * np.interp(at, np.arange(n), wobble) * (min(1.0, 0.25 + 5 * min(at, n - 1 - at) / n) if taper else 1.0)
            d.ellipse((x - r, y - r, x + r, y + r), fill=(*colour, 255))

    def done(self):
        p = np.array(self.image).astype(float)
        p[..., :3] *= p[..., 3:] / 255
        small = np.stack([np.array(Image.fromarray(p[..., i].astype("float32")).resize(self.size, Image.BOX)) for i in range(4)], -1)
        small[..., :3] /= np.maximum(small[..., 3:] / 255, 1e-3)
        return Image.fromarray(np.clip(np.round(small), 0, 255).astype("uint8"))


def shin() -> Image.Image:
    s, (kx, ky) = Sheet(SHIN_SIZE), KNEE
    back = curve([(kx - 38, 4), (kx - 37, ky + 22), (kx - 42, ky + 58), (kx - 43, ky + 88), (kx - 37, ky + 124), (kx - 29, ky + 162), (kx - 24, ky + 200), (kx - 23, ky + 236), (kx - 25, ky + 262)])
    front = curve([(kx + 36, 4), (kx + 40, ky + 10), (kx + 34, ky + 32), (kx + 31, ky + 64), (kx + 28, ky + 110), (kx + 24, ky + 160), (kx + 21, ky + 204), (kx + 21, ky + 236), (kx + 25, ky + 262)])
    body = np.vstack([back, front[::-1]])
    s.fill(body, SKIN)
    inner = curve([(kx - 14, 4), (kx - 12, ky + 34), (kx - 18, ky + 78), (kx - 16, ky + 120), (kx - 11, ky + 170), (kx - 8, ky + 262)])
    s.fill(np.vstack([back, inner[::-1]]), SHADE, body)
    s.fill(np.vstack([back, (back + (9, 0))[::-1]]), DEEP, body, blur=1.2)
    s.fill(np.array([(0, 0), (124, 0), (124, 40), (90, 34), (50, 38), (0, 48)], float), SHADE, body, blur=5)        # 袍子底下的影子
    s.line(back), s.line(front)
    s.line(curve([(kx + 25, ky + 26), (kx + 14, ky + 33), (kx + 3, ky + 29)]), 2.0, DEEP)                           # 膝蓋骨下緣
    s.line(curve([(kx + 17, ky + 54), (kx + 15, ky + 100), (kx + 11, ky + 150)]), 1.7, SHADE)                       # 脛骨
    s.line(curve([(kx - 24, ky + 112), (kx - 14, ky + 138), (kx - 12, ky + 170)]), 2.0, DEEP)                       # 小腿肚
    s.line(curve([(kx - 16, ky + 196), (kx - 14, ky + 222), (kx - 16, ky + 244)]), 1.8, DEEP)                       # 腳筋
    for _ in range(24):                                                                                             # 稀疏的腿毛
        x, y = s.rng.uniform(kx - 26, kx + 20), s.rng.uniform(ky + 50, ky + 186)
        s.line(np.array([(x, y), (x + s.rng.uniform(-3, 1), y + s.rng.uniform(5, 8))]), 0.9, DEEP)
    return s.done()


def foot() -> Image.Image:
    s, (ax, ay) = Sheet(FOOT_SIZE), ANKLE
    ground = ay + 77.0
    skin = curve([(ax - 24, 2), (ax - 25, ay), (ax - 32, ay + 28), (ax - 35, ay + 48), (ax - 30, ay + 64), (ax - 8, ay + 68), (ax + 40, ay + 66), (ax + 84, ay + 64),
                  (ax + 78, ay + 44), (ax + 56, ay + 28), (ax + 36, ay + 13), (ax + 24, ay - 6), (ax + 21, 2)])
    s.fill(skin, SKIN)
    s.fill(curve([(ax - 26, 0), (ax - 38, ay + 40), (ax - 30, ay + 72), (ax + 60, ay + 72), (ax + 30, ay + 54), (ax - 4, ay + 46), (ax - 9, ay + 16), (ax - 8, 0)]), SHADE, skin)
    s.line(skin)
    s.line(curve([(ax - 7, ay - 5), (ax + 4, ay - 9), (ax + 11, ay), (ax + 6, ay + 10), (ax - 4, ay + 8)]), 2.0, DEEP)                 # 踝骨
    s.line(curve([(ax + 30, ay + 18), (ax + 42, ay + 31), (ax + 48, ay + 42)]), 1.6, SHADE)
    sole = curve([(ax - 42, ay + 62), (ax - 43, ay + 72), (ax - 36, ground - 1), (ax + 30, ground), (ax + 100, ground - 1), (ax + 114, ground - 8), (ax + 112, ay + 62), (ax + 40, ay + 64), (ax - 42, ay + 62)])
    s.fill(sole, SOLE)
    s.line(sole, 2.6, taper=False)
    upper = curve([(ax + 34, ay + 66), (ax + 35, ay + 44), (ax + 41, ay + 22), (ax + 50, ay + 14), (ax + 72, ay + 19), (ax + 95, ay + 30), (ax + 110, ay + 46), (ax + 113, ay + 63), (ax + 70, ay + 67), (ax + 34, ay + 66)])
    s.fill(upper, LEATHER)
    s.fill(curve([(ax + 30, ay + 70), (ax + 36, ay + 50), (ax + 70, ay + 53), (ax + 116, ay + 58), (ax + 116, ay + 72)]), LEATHER_SHADE, upper)
    s.fill(curve([(ax + 56, ay + 19), (ax + 76, ay + 25), (ax + 95, ay + 37), (ax + 80, ay + 34), (ax + 58, ay + 26)]), LEATHER_LIGHT, upper, blur=1.5)
    s.line(upper, 3.0, taper=False)
    s.line(curve([(ax + 41, ay + 64), (ax + 42, ay + 45), (ax + 48, ay + 26), (ax + 54, ay + 20)]), 1.4, LEATHER_LIGHT)                 # 滾邊
    for bend in (70, 82):                                                                                                               # 穿久的折痕
        s.line(curve([(ax + bend, ay + 27 + (bend - 70) * .6), (ax + bend + 2, ay + 40), (ax + bend - 2, ay + 52)]), 1.6, LEATHER_SHADE)
    s.line(curve([(ax - 36, ay + 70), (ax + 30, ay + 71), (ax + 106, ay + 69)]), 1.3, LEATHER)
    return s.done()


if __name__ == "__main__":
    for name, image in (("leg_lower", shin()), ("foot", foot())):
        image.save(f"{sys.argv[1]}/{name}.png")
