"""泵室集水槽牆上的大葉輪（NE-638）：殼的內側、會轉的葉輪、前面的環與護欄，三張疊起來。都沒有字。
python art_src/environment/pump_rotor/build.py  → art/environment/scene_props/film/pump_throat.png、pump_rotor.png、pump_ring.png
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[3] / "art/environment/scene_props/film"
OVER = 3
SIZE = 592          # 遊戲裡 148×148
C = SIZE * OVER / 2
LINE = (13, 16, 18)
STEEL = (70, 82, 84)
LIT = (138, 154, 154)
DARK = (34, 41, 44)
RUST = (122, 68, 40)


def u(value):
    return value * OVER * 4   # 遊戲單位 → 畫的像素


def at(radius, angle):
    return (C + u(radius) * math.cos(angle), C + u(radius) * math.sin(angle))


def disc(draw, radius, fill):
    draw.ellipse([C - u(radius), C - u(radius), C + u(radius), C + u(radius)], fill=fill)


def blank():
    image = Image.new("RGBA", (SIZE * OVER, SIZE * OVER), (0, 0, 0, 0))
    return image, ImageDraw.Draw(image)


def done(image, name):
    image.resize((SIZE, SIZE), Image.LANCZOS).save(OUT / name)


def throat():
    image, draw = blank()
    disc(draw, 66, LINE + (255,))
    for i in range(24):   # 越往裡越黑
        k = i / 23
        disc(draw, 64 - 34 * k, tuple(int(a * (1 - k) + b * k) for a, b in zip((38, 47, 50), (9, 12, 14))) + (255,))
    rng = random.Random(3)
    for i in range(14):   # 內壁的水痕
        a = i / 14 * math.tau + rng.uniform(-0.1, 0.1)
        draw.line([at(63, a), at(rng.uniform(48, 57), a + 0.04)], fill=(24, 30, 32, 255), width=int(u(0.7)))
    done(image, "pump_throat.png")


def blade(turn, grow=0.0):
    """一片彎的葉片：根部窄、外緣寬，往轉的方向彎。"""
    lead, trail = [], []
    for i in range(25):
        k = i / 24
        r = 13 + 46 * k
        lead.append(at(r + (grow if i == 24 else 0), turn + 0.75 * k ** 1.3 - grow / r))
        trail.append(at(r + (grow if i == 24 else 0), turn + 0.75 * k ** 1.3 + 0.42 + 0.22 * k + grow / r))
    first, last = turn + 0.75 - (grow / 59 if grow else 0), turn + 0.75 + 0.64 + (grow / 59 if grow else 0)
    tip = [at(59 + grow, first + (last - first) * i / 12) for i in range(13)]   # 葉尖跟著殼的弧度
    return lead, tip, trail


def rotor():
    image, draw = blank()
    count = 6
    for i in range(count):
        turn = i / count * math.tau
        lead, tip, trail = blade(turn, 1.0)
        draw.polygon(lead + tip + trail[::-1], fill=LINE + (255,))
        lead, tip, trail = blade(turn)
        draw.polygon(lead + tip + trail[::-1], fill=STEEL + (255,))
        middle = [((a[0] * 0.45 + b[0] * 0.55), (a[1] * 0.45 + b[1] * 0.55)) for a, b in zip(lead, trail)]
        draw.polygon(middle + tip[7:] + trail[::-1], fill=(48, 58, 61, 255))   # 葉片彎過去的背光面
        draw.line(lead[1:], fill=LIT + (255,), width=int(u(1.1)), joint="curve")
        if i == 1:   # 換過的一片，漆還是黃的，轉起來才看得出快慢
            lead, tip, trail = blade(turn)
            cut = 14
            draw.polygon(lead[cut:] + tip[:7] + middle[cut:][::-1], fill=(150, 116, 48, 255))
            for k in range(cut, 24, 3):   # 漆磨掉的地方
                draw.line([lead[k], ((lead[k][0] * 0.6 + middle[k][0] * 0.4), (lead[k][1] * 0.6 + middle[k][1] * 0.4))], fill=STEEL + (255,), width=int(u(1.3)))
            draw.line(lead[1:], fill=LIT + (255,), width=int(u(1.1)), joint="curve")
        rng = random.Random(40 + i)
        for _ in range(4):   # 刮痕與鏽
            k = rng.randint(8, 21)
            a, b = lead[k], trail[k]
            s = rng.uniform(0.15, 0.6)
            p = (a[0] + (b[0] - a[0]) * s, a[1] + (b[1] - a[1]) * s)
            q = (lead[k + 2][0] + (trail[k + 2][0] - lead[k + 2][0]) * s, lead[k + 2][1] + (trail[k + 2][1] - lead[k + 2][1]) * s)
            draw.line([p, q], fill=(RUST if rng.random() < 0.5 else DARK) + (255,), width=int(u(0.8)))
    disc(draw, 18.5, LINE + (255,))
    disc(draw, 17.5, DARK + (255,))
    disc(draw, 14.5, STEEL + (255,))
    for i in range(6):
        x, y = at(16, i / 6 * math.tau)
        draw.ellipse([x - u(1.1), y - u(1.1), x + u(1.1), y + u(1.1)], fill=LIT + (255,))
    disc(draw, 7.5, LINE + (255,))
    disc(draw, 6.5, (92, 104, 104, 255))
    done(image, "pump_rotor.png")


def ring():
    image, draw = blank()
    disc(draw, 73, LINE + (255,))
    disc(draw, 72, STEEL + (255,))
    # 上面受光、下面暗
    shade = Image.new("L", image.size, 0)
    ImageDraw.Draw(shade).ellipse([C - u(72), C - u(72) + u(9), C + u(72), C + u(72) + u(9)], fill=255)
    dark = Image.new("RGBA", image.size, (45, 54, 57, 255))
    disc_mask = Image.new("L", image.size, 0)
    ImageDraw.Draw(disc_mask).ellipse([C - u(72), C - u(72), C + u(72), C + u(72)], fill=255)
    image.paste(dark, (0, 0), ImageChops.multiply(shade, disc_mask))
    draw = ImageDraw.Draw(image)
    draw.arc([C - u(71), C - u(71), C + u(71), C + u(71)], 200, 330, fill=LIT + (255,), width=int(u(0.9)))
    for i in range(16):
        x, y = at(66.8, (i + 0.5) / 16 * math.tau)
        draw.ellipse([x - u(1.9), y - u(1.9), x + u(1.9), y + u(1.9)], fill=LINE + (255,))
        draw.ellipse([x - u(1.3), y - u(1.4), x + u(1.1), y + u(1.0)], fill=(104, 118, 118, 255))
    rng = random.Random(9)
    for i in range(9):   # 螺栓往下流的鏽水
        a = rng.uniform(0, math.tau)
        x, y = at(66.8, a)
        draw.line([(x, y), (x + u(rng.uniform(-0.4, 0.4)), y + u(rng.uniform(3, 5)))], fill=RUST + (255,), width=int(u(0.7)))
    # 中間挖空
    hole = Image.new("L", image.size, 255)
    ImageDraw.Draw(hole).ellipse([C - u(61), C - u(61), C + u(61), C + u(61)], fill=0)
    edge = Image.new("L", image.size, 0)
    ImageDraw.Draw(edge).ellipse([C - u(62.2), C - u(62.2), C + u(62.2), C + u(62.2)], fill=255)
    image.paste(Image.new("RGBA", image.size, LINE + (255,)), (0, 0), edge)
    image.putalpha(ImageChops.multiply(image.getchannel("A"), hole))
    draw = ImageDraw.Draw(image)
    for a in (math.radians(90), math.radians(210), math.radians(330)):   # 三根支架撐著軸承蓋
        side = a + math.pi / 2
        for wide, color in ((3.4, LINE), (2.5, (58, 68, 71)), (0.7, LIT)):
            off = -1.4 if color == LIT else 0.0
            p, q = at(8, a), at(63, a)
            dx, dy = u(off) * math.cos(side), u(off) * math.sin(side)
            draw.line([(p[0] + dx, p[1] + dy), (q[0] + dx, q[1] + dy)], fill=color + (255,), width=int(u(wide * 2 if color != LIT else wide)))
    disc(draw, 11, LINE + (255,))
    disc(draw, 10, (58, 68, 71, 255))
    draw.arc([C - u(9.4), C - u(9.4), C + u(9.4), C + u(9.4)], 190, 330, fill=LIT + (255,), width=int(u(0.9)))
    done(image, "pump_ring.png")


throat()
rotor()
ring()
