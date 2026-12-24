"""湯勺與粥面的貼圖（NE-664）。單位是世界像素，原點在勺口中心；勺口水平時柄往左後方抬 REST 度。
python art_src/minigames/meal_round/paint_ladle.py  → art/minigames/meal_round/ladle.png、porridge.png"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

PX, SS = 14, 8           # 每世界像素幾個圖像素；先畫大再縮
BOX = (-12.6, -3.6, 1.9, 2.0)   # 圖的範圍，遊戲裡的 LADLE_BOX 要一樣
OUT = Path(__file__).resolve().parents[3] / "art/minigames/meal_round"
LINE, DARK, MID, LIGHT, WORN = (30, 32, 36), (86, 89, 90), (136, 139, 137), (184, 187, 181), (214, 215, 206)
K = PX * SS
W, H = round((BOX[2] - BOX[0]) * K), round((BOX[3] - BOX[1]) * K)
at = lambda pts: [((x - BOX[0]) * K, (y - BOX[1]) * K) for x, y in pts]


def bezier(p, n=40):
    t = np.linspace(0, 1, n)[:, None]; p = np.array(p, float)
    return (1 - t)**3 * p[0] + 3 * t * (1 - t)**2 * p[1] + 3 * t * t * (1 - t) * p[2] + t**3 * p[3]


def ribbon(path, width, lo=-1.0, hi=1.0):
    d = np.gradient(path, axis=0); n = np.stack([-d[:, 1], d[:, 0]], 1) / np.linalg.norm(d, axis=1)[:, None]
    w = np.broadcast_to(width, len(path))[:, None] / 2
    return np.concatenate([path + n * w * lo, (path + n * w * hi)[::-1]])


img = Image.new("RGBA", (W, H)); d = ImageDraw.Draw(img)
rng = np.random.default_rng(664)
RX, RY, DEEP = 1.4, .46, 1.6
ang = np.linspace(0, np.pi, 60)
cup = np.stack([np.cos(ang) * RX, np.sin(ang)**.8 * DEEP], 1)
# 柄：從勺口左緣往上彎，再往左後方斜上去，尾端捲成掛勾
stem = np.concatenate([bezier([(-1.25, .3), (-1.75, -.3), (-2.0, -.72), (-3.1, -.84)]), bezier([(-3.1, -.84), (-5.8, -1.1), (-8.4, -1.7), (-10.9, -1.95)])[1:]])
hook = bezier([(-10.9, -1.95), (-12.4, -2.1), (-12.4, -3.2), (-11.4, -2.95)])
s = np.linspace(0, 1, len(stem)); wide = (.5 + .28 * np.clip((s - .45) / .2, 0, 1)) * np.sqrt(np.clip((1 - s) / .035, .25, 1))   # 尾端收圓
d.line(at(hook), fill=LINE, width=int(.5 * K), joint="curve"); d.line(at(hook), fill=MID, width=int(.32 * K), joint="curve"); d.line(at(hook + [.03, -.06]), fill=LIGHT, width=int(.1 * K))
d.polygon(at(ribbon(stem, np.maximum(wide + .18, .5))), fill=LINE)
d.polygon(at(ribbon(stem, wide)), fill=MID)
d.polygon(at(ribbon(stem, wide, -1.0, -.35)), fill=DARK)      # 下側的厚度
d.polygon(at(ribbon(stem, wide, .25, .8)), fill=LIGHT)        # 上緣吃光
grip = (s > .58) & (s < .95); fade = np.sin(np.clip((s[grip] - .58) / .37, 0, 1) * np.pi)**.6
d.polygon(at(ribbon(stem[grip] + np.stack([0 * fade, -.12 * wide[grip]], 1), wide[grip] * .8 * fade + .01)), fill=WORN)   # 手握的地方磨亮
for _ in range(16):
    i = rng.integers(int(len(s) * .62), int(len(s) * .9)); o = rng.uniform(-.2, .7) * wide[i] / 2
    d.line(at([stem[i] + (0, -o), stem[min(i + rng.integers(2, 6), len(s) - 1)] + (0, -o)]), fill=(168, 170, 164), width=int(.05 * K))
# 勺身：外框、暗底、兩道反光
body = Image.new("RGBA", (W, H)); b = ImageDraw.Draw(body)
b.polygon(at(cup), fill=MID)
def streak(x0, x1, tone, foot=.97):   # 直的反光，順著勺身往下收窄（和鍋子一樣）
    t = np.linspace(0, 1, 30); side = lambda x: np.stack([x * np.sqrt(1 - (t * foot)**2.6), t * DEEP * foot], 1)
    b.polygon(at(np.concatenate([side(x0), side(x1)[::-1]])), fill=tone)
for x0, x1, tone, foot in ((-1, -.64, DARK, .97), (-.53, -.33, LIGHT, .8), (-.29, -.22, WORN, .6), (.42, .64, LIGHT, .86), (.68, .76, WORN, .7), (.86, 1, DARK, .97)):
    streak(x0 * RX, x1 * RX, tone, foot)
b.polygon(at([(x, y) for x, y in cup if y > .73 * DEEP] + [(0, .84 * DEEP)]), fill=DARK)
for _ in range(12):
    x, y = rng.uniform(-.9, .9), rng.uniform(.55, 1.2); b.line(at([(x, y), (x + rng.uniform(.15, .5), y + rng.uniform(-.1, .1))]), fill=(108, 110, 110), width=int(.045 * K))
keep = Image.new("L", (W, H)); ImageDraw.Draw(keep).polygon(at(cup), fill=255)
d.line(at(np.concatenate([cup, cup[:1]])), fill=LINE, width=int(.2 * K), joint="curve")
img.paste(body, (0, 0), keep); d = ImageDraw.Draw(img)
# 勺口：看得到內壁，前緣一圈亮邊
ell = lambda rx, ry, y=0.0, a=0.0, z=2 * np.pi: np.stack([np.cos(np.linspace(a, z, 60)) * rx, np.sin(np.linspace(a, z, 60)) * ry + y], 1)
d.polygon(at(ell(RX + .1, RY + .1)), fill=LINE); d.polygon(at(ell(RX, RY)), fill=LIGHT)
d.polygon(at(ell(RX - .14, RY - .1)), fill=(58, 61, 64)); d.polygon(at(np.concatenate([ell(RX - .14, RY - .1, 0, np.pi, 2 * np.pi), ell(RX - .25, .02, -.05, 2 * np.pi, np.pi)])), fill=(98, 101, 101))
d.line(at(ell(RX - .05, RY - .04, 0, .25, 1.5)), fill=WORN, width=int(.12 * K))
img.resize((W // SS, H // SS), Image.LANCZOS).save(OUT / "ladle.png")

# 粥面：濃稠的皺紋、米粒、小氣泡；四邊接得起來
N = 256
def noise(cells):
    g = np.tile(rng.random((cells, cells)), (3, 3))
    return np.asarray(Image.fromarray((g * 255).astype(np.uint8)).resize((N * 3, N * 3), Image.BICUBIC)).astype(float)[N:2 * N, N:2 * N] / 255
n = noise(5) * .55 + noise(11) * .3 + noise(23) * .15
base = np.array([200, 190, 160.0]); tone = np.where(n > .56, 1.05, np.where(n < .43, .93, 1.0))
por = Image.fromarray((base * tone[..., None]).clip(0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)); q = ImageDraw.Draw(por)
por = por.resize((N * 4, N * 4), Image.BICUBIC); q = ImageDraw.Draw(por)
for _ in range(300):   # 米粒：短短胖胖、兩頭圓，下緣一道暗
    x, y = rng.uniform(6, N - 6, 2) * 4; a = rng.uniform(0, np.pi); u = np.array([np.cos(a), np.sin(a)]) * rng.uniform(5, 9)
    for off, tone in ((4, (166, 153, 121)), (0, (221, 213, 190))):
        for t in np.linspace(-1, 1, 9):
            r = 7 * (1 - .35 * t * t); q.ellipse([x + u[0] * t - r, y + u[1] * t - r + off, x + u[0] * t + r, y + u[1] * t + r + off], fill=tone)
por = por.resize((N, N), Image.LANCZOS); q = ImageDraw.Draw(por)
for _ in range(14):
    x, y = rng.integers(8, N - 8, 2); r = rng.uniform(2, 4); q.ellipse([x - r, y - r, x + r, y + r], outline=(140, 122, 90)); q.arc([x - r + 1, y - r + 1, x + r - 1, y + r - 1], 190, 290, fill=(232, 222, 196))
por.save(OUT / "porridge.png")
