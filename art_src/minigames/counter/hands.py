"""櫃台上的手（NE-614）：把畫好的三張手轉成手臂直直往下，袖子往下接著畫到伸出畫面，縮成遊戲用的大小。

用法：python art_src/minigames/counter/hands.py <放原圖的資料夾>
三張原圖同一個手腕位置，出來也是：換圖時手不會跳。手指、手腕在圖上的位置寫在 game/minigames/counter/counter_hand.gd。
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[3] / "art/minigames/counter"
TURN = 20.0        # 原圖的手臂往左下斜這麼多度
SCALE = 0.5
LENGTH = 1300      # 出來的圖多高
INK = (9, 12, 24, 255)
# 接出去那段袖子的皺褶：(離接縫多遠, 起點與終點在袖寬的幾成, 往下垂多少, 粗細, 亮的還是暗的)
FOLDS = [(18, .06, .62, 34, 5, 0), (30, .10, .55, 34, 9, 1), (92, .95, .40, 46, 5, 0), (108, .90, .46, 44, 10, 1), (170, .03, .52, 30, 4, 0),
         (236, .97, .55, 52, 5, 0), (252, .93, .60, 48, 9, 1), (318, .04, .70, 44, 5, 0), (334, .09, .60, 42, 10, 1), (430, .96, .35, 56, 5, 0),
         (520, .05, .58, 40, 5, 0), (610, .95, .45, 50, 5, 0)]


def build(source, name):
    image = Image.open(source / f"{name}.png").convert("RGBa").rotate(TURN, Image.BICUBIC, expand=True)
    image = image.resize((round(image.width * SCALE), round(image.height * SCALE)), Image.LANCZOS)
    px = np.array(image.convert("RGBA"))
    solid = px[..., 3] > 128
    # 轉過以後下緣是斜的：袖子右邊那條輪廓線走到哪裡，就從哪裡往下接。
    edge = [np.nonzero(row)[0][-1] if row.any() else 0 for row in solid]
    last = int(np.argmax(edge)) - 6
    left, right = np.nonzero(solid[last])[0][[0, -1]]
    cloth = px[last - 6:last, left + 8:right - 8, :3].mean((0, 1))
    canvas = Image.new("RGBA", (image.width * 2, LENGTH * 2))
    draw = ImageDraw.Draw(canvas)
    rows = range(last - 2, LENGTH, 6)
    wave = lambda y, side: 3.2 * np.sin(y / (71.0 - side * 14) + side * 2.1) + 1.6 * np.sin(y / (23.0 + side * 6) + side)
    ease = lambda y: min(1.0, (y - last + 2) / 60.0)
    lefts = [(left - 7 * ease(y) + wave(y, 0) * ease(y), y) for y in rows]
    rights = [(right + 7 * ease(y) + wave(y, 1) * ease(y), y) for y in rows]
    twice = lambda points: [(x * 2, y * 2) for x, y in points]
    draw.polygon(twice(lefts + rights[::-1]), fill=tuple(int(c) for c in cloth) + (255,))
    shade = Image.new("RGBA", canvas.size)
    soft = ImageDraw.Draw(shade)
    soft.line(twice([(x - 14, y) for x, y in rights]), fill=(4, 7, 18, 130), width=60)
    soft.line(twice([(x + 34, y) for x, y in lefts]), fill=(70, 80, 112, 60), width=36)
    for down, start, end, drop, width, light in FOLDS:
        a, b = left + (right - left) * start, left + (right - left) * end
        curve = [(a + (b - a) * t, last + down + drop * (t ** 1.6) + 10 * np.sin(np.pi * t)) for t in np.linspace(0, 1, 24)]
        for i in range(len(curve) - 1):   # 筆從粗收到細
            thick = max(1, round(width * 2 * (1 - i / len(curve)) ** 0.8))
            soft.line(twice(curve[i:i + 2]), fill=(82, 92, 124, 80) if light else (6, 9, 22, 190), width=thick)
    shade = shade.filter(ImageFilter.GaussianBlur(2.2))
    inside = canvas.getchannel("A")
    canvas = Image.alpha_composite(canvas, shade)
    canvas.putalpha(inside)
    draw = ImageDraw.Draw(canvas)
    for line in (lefts, rights):
        draw.line(twice(line), fill=INK, width=4, joint="curve")
    out = canvas.resize((image.width, LENGTH), Image.LANCZOS)
    top = np.zeros((LENGTH, image.width, 4), "uint8")
    top[:last] = px[:last]
    # 接縫：原圖最後十列慢慢淡出，下面的布接上來。
    for i in range(10):
        top[last - 1 - i, :, 3] = (top[last - 1 - i, :, 3] * (i + 1) / 11).astype("uint8")
    under = np.array(out)
    under[last - 10:last] = under[last]
    under[last - 10:last, :, 3] = np.minimum(under[last - 10:last, :, 3], px[last - 10:last, :, 3])
    under[:last - 10] = 0
    return Image.alpha_composite(Image.fromarray(under), Image.fromarray(top))


def main():
    source = Path(sys.argv[1])
    made = {name: build(source, name) for name in ("hand_open", "hand_grip", "hand_press")}
    boxes = [image.getbbox() for image in made.values()]
    box = (min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), LENGTH)
    for name, image in made.items():
        image.crop(box).save(OUT / f"{name}.png", optimize=True)
        print(name, image.crop(box).size)


main()
