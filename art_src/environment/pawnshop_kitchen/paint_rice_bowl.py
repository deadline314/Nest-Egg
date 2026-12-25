"""晚飯的飯碗（NE-683）：同一個碗四種份量，飯愈吃愈少。畫布 112×84，碗口寬 112（和 meal_bowl.png 同一個碗、兩倍細）。
python art_src/environment/pawnshop_kitchen/paint_rice_bowl.py → pawnshop_kitchen_contacts/rice_bowl_{full,half,low,empty}.png"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[3] / "art/environment/scene_props/pawnshop_kitchen_contacts"
W, H, S = 112, 84, 8
RIM, DIP, FOOT = 40, 6.5, 80            # 碗口中線、碗口橢圓的半高、碗底
INK = (22, 26, 30, 255)
xy = lambda pts: [(x * S, y * S) for x, y in pts]
ring = lambda rx, ry, a, b, cx=56, cy=RIM, n=60: [(cx + rx * np.cos(t), cy + ry * np.sin(t)) for t in np.linspace(a, b, n)]
body = ring(54, DIP, np.pi, 0) + [(107, 52), (97, 64), (82, 73), (76, 75), (75, FOOT), (37, FOOT), (36, 75), (30, 73), (15, 64), (5, 52)]


def layer(): i = Image.new("RGBA", (W * S, H * S)); return i, ImageDraw.Draw(i)


def inside(img, shape):   # 只留在 shape 裡的部分
    m = Image.new("L", img.size); ImageDraw.Draw(m).polygon(xy(shape), fill=255)
    a = np.asarray(img).copy(); a[..., 3] = (a[..., 3] * (np.asarray(m) / 255.0)).astype(np.uint8); return Image.fromarray(a)


def rice(height, spread, seed=5):
    """一堆飯：height 高出碗口多少，spread 飯堆半寬。"""
    img, d = layer(); rng = np.random.default_rng(seed)
    t = np.linspace(np.pi, 0, 40)
    top = [(56 + spread * np.cos(a), RIM + 1.5 - (height + 1.5) * np.sin(a) ** .8 + .7 * np.sin(a * 9)) for a in t]
    low = ring(spread, DIP - 1.2, 0, np.pi)
    d.polygon(xy(top + low), fill=(206, 200, 186, 255))
    shade, e = layer(); e.polygon(xy([(x + 9, y + 5) for x, y in top] + low), fill=(150, 146, 142, 120)); img = Image.alpha_composite(img, inside(shade.filter(ImageFilter.GaussianBlur(2.5 * S)), top + low))
    grains, g = layer()
    for _ in range(int(9 * spread)):
        x, y, a = rng.uniform(56 - spread, 56 + spread), rng.uniform(RIM - height, RIM + DIP), rng.uniform(0, np.pi)
        tone = int(rng.integers(-34, 30)); v = (218 + tone, 212 + tone, 198 + tone, 235)
        dx, dy = 1.7 * np.cos(a), 1.0 * np.sin(a)
        g.line(xy([(x - dx, y - dy), (x + dx, y + dy)]), fill=tuple(min(248, c) for c in v), width=round(1.5 * S))
    img = Image.alpha_composite(img, inside(grains, top + low)); d = ImageDraw.Draw(img)
    for k in range(int(spread / 8)):            # 切得很小、還是看得到的紅蘿蔔
        x = 56 + rng.uniform(-.7, .7) * spread; y = RIM + 1 - (height * .75) * np.sqrt(max(0, 1 - ((x - 56) / spread) ** 2)) + rng.uniform(0, 3)
        c = [(x - 2, y - .6), (x + .8, y - 1.7), (x + 2.2, y + .2), (x - .4, y + 1.5)]
        d.polygon(xy(c), fill=(206, 104, 40, 255)); d.line(xy(c[:2]), fill=(236, 150, 80, 255), width=S // 2)
    d.line(xy(top), fill=INK, width=round(1.1 * S), joint="curve")
    return img


def bowl(height, spread):
    back, d = layer()
    d.polygon(xy(ring(54, DIP, 0, 2 * np.pi)), fill=(86, 104, 112, 255))
    d.polygon(xy(ring(50, DIP - 1.6, 0, 2 * np.pi)), fill=(58, 70, 78, 255))
    if spread:
        back = Image.alpha_composite(back, rice(height, spread))
    front, d = layer()
    d.polygon(xy(body), fill=(126, 146, 154, 255))
    tone, e = layer()
    e.polygon(xy([(70, 40), (112, 40), (112, 84), (62, 84), (84, 66)]), fill=(66, 82, 94, 190))
    e.polygon(xy([(14, 50), (24, 50), (40, 70), (34, 70)]), fill=(176, 194, 198, 150))
    front = Image.alpha_composite(front, inside(tone.filter(ImageFilter.GaussianBlur(3 * S)), body)); d = ImageDraw.Draw(front)
    for dy, w, c in ((5.5, 1.6, (52, 84, 116, 255)), (8.6, .7, (52, 84, 116, 200))):   # 碗口下面兩道青線
        d.line(xy(ring(54 - dy * .45, DIP, np.pi - .1, .1, cy=RIM + dy)), fill=c, width=round(w * S))
    d.line(xy([(37, 75.5), (75, 75.5)]), fill=(50, 62, 70, 255), width=S)
    d.line(xy(body + body[:1]), fill=INK, width=round(1.4 * S), joint="curve")
    d.line(xy(ring(53, DIP - .4, np.pi - .12, .5)), fill=(196, 210, 212, 255), width=round(1.2 * S))
    out = Image.alpha_composite(back, front); d = ImageDraw.Draw(out)
    if not (spread and height > 3):
        d.line(xy(ring(54, DIP, np.pi, 2 * np.pi)), fill=INK, width=round(1.2 * S))
    return out.resize((W, H), Image.LANCZOS)


if __name__ == "__main__":
    for name, args in dict(full=(17, 47), half=(6, 44), low=(0.5, 32), empty=(0, 0)).items():
        bowl(*args).save(OUT / f"rice_bowl_{name}.png")
    bite, d = layer(); rng = np.random.default_rng(3)      # 筷子尖上的一口飯
    for x, y, r in ((50, 41, 5.5), (56, 39, 6), (62, 41.5, 5)):
        d.ellipse([(x - r) * S, (y - r * .75) * S, (x + r) * S, (y + r * .75) * S], fill=(206, 200, 186, 255), outline=INK, width=S)
    for _ in range(26):
        x, y, tone = rng.uniform(47, 65), rng.uniform(37, 44), int(rng.integers(-30, 26))
        d.line(xy([(x - 1.4, y), (x + 1.4, y + rng.uniform(-.8, .8))]), fill=(214 + tone, 208 + tone, 194 + tone, 255), width=round(1.4 * S))
    bite.crop((42 * S, 31 * S, 70 * S, 49 * S)).resize((28, 18), Image.LANCZOS).save(OUT / "rice_bite.png")
