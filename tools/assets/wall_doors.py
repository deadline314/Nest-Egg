"""跟著牆做的門（BG-165）：倉庫的門板就是那面牆的橫板包上角鐵；阿梨家的後門是舊木門；夜裡拉下來的鐵捲門。

用法：python tools/assets/wall_doors.py
跑完印出 door_looks.json、shut_doors.json 要填的門洞。
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from depth_normals import depth_normal_map
from old_iron_door import PARTS, calm, flat_around, opening, repainted, set_in_wall, weathered

ART = PARTS.parents[1]
COMMON = PARTS.parent / "common"
SIDING = ART / "materials/hangar_wall_body.png"
SIDING_SCALE = 8.42 / 4.0     # 門的圖每世界像素 8.42 點，牆的圖 4 點
WINDOW = (54, 66, 152, 170)   # 鐵門板上的小窗、把手（貼圖點）
HANDLE = (168, 196, 220, 272)
SHUTTER = (352, 592)          # 鐵捲門：44 x 74 世界像素
HOLE = (40, 92, 312, 580)


def siding_leaf():
    base = calm(repainted(Image.open(PARTS / "door_parts__steel_leaf.png").convert("RGBA"), (1.0, 1.0, 0.92), 0.12), 0.42)
    wall = Image.open(SIDING).convert("RGB")
    wall = wall.resize([round(v * SIDING_SCALE) for v in wall.size], Image.LANCZOS)
    leaf = wall.crop((90, 30, 90 + base.width, 30 + base.height)).convert("RGBA")
    draw = ImageDraw.Draw(leaf)
    w, h = leaf.size
    ink, iron, lit = (20, 20, 21), (58, 57, 54), (104, 102, 96)
    for x0, y0, x1, y1 in ((0, 0, w, 16), (0, h - 34, w, h), (0, 0, 15, h), (w - 15, 0, w, h)):   # 四邊的角鐵，底下是踢板
        draw.rectangle([x0, y0, x1 - 1, y1 - 1], fill=iron)
    draw.rectangle([0, 0, w - 1, h - 1], outline=ink, width=3)
    draw.rectangle([15, 16, w - 16, h - 35], outline=ink, width=2)
    draw.line([(4, 4), (w - 5, 4)], lit, 2)
    draw.line([(4, 4), (4, h - 5)], lit, 2)
    draw.line([(4, h - 32), (w - 5, h - 32)], lit, 2)
    for y in (9, h - 18):
        for x in range(26, w - 20, 42):
            draw.ellipse([x - 3, y - 3, x + 3, y + 3], ink)
            draw.ellipse([x - 2, y - 3, x + 1, y], lit)
    leaf = weathered(leaf, 0.22, 0.95)
    for box in (WINDOW, HANDLE):
        leaf.paste(repainted(base.crop(box), (1.0, 0.98, 0.94), 0.3), box[:2])
    return leaf


def save(image, name, folder=PARTS):
    image.save(folder / f"{name}.png", optimize=True)


def normal_of(image):
    return Image.fromarray((np.clip(depth_normal_map(np.asarray(image.convert("RGBA")).astype(np.float32) / 255.0), 0, 1) * 255).astype(np.uint8))


def shutter():
    """拉下來的鐵捲門：上面一個捲筒箱、兩側軌道、一片片往下鋪的門簾。"""
    w, h = SHUTTER
    x0, y0, x1, y1 = HOLE
    rng = np.random.default_rng(165)
    ink, steel, lit, dark = (22, 24, 28), (112, 117, 122), (176, 182, 188), (66, 70, 76)
    curtain = Image.new("RGBA", (x1 - x0, y1 - y0), steel + (255,))
    draw = ImageDraw.Draw(curtain)
    for y in range(0, y1 - y0, 21):
        tone = int(rng.integers(-5, 6))
        draw.rectangle([0, y, x1, y + 20], tuple(c + tone for c in steel))
        draw.rectangle([0, y + 13, x1, y + 17], tuple(c + tone for c in dark))
        draw.rectangle([0, y + 18, x1, y + 20], ink)
        draw.line([(0, y + 1), (x1, y + 1)], lit, 2)
    foot = y1 - y0 - 30
    draw.rectangle([0, foot, x1, y1 - y0], dark)
    draw.line([(0, foot), (x1, foot)], ink, 3)
    draw.line([(0, foot + 4), (x1, foot + 4)], lit, 2)
    cx = (x1 - x0) // 2
    draw.rounded_rectangle([cx - 30, foot + 9, cx + 30, foot + 21], 5, fill=ink)
    draw.rounded_rectangle([cx - 24, foot + 11, cx + 24, foot + 16], 2, fill=lit)
    curtain = weathered(curtain, 0.1, 0.97)
    frame = Image.new("RGBA", SHUTTER, (0, 0, 0, 0))
    draw = ImageDraw.Draw(frame)
    for left, right in ((x0 - 24, x0), (x1, x1 + 24)):   # 軌道
        draw.rectangle([left, 80, right, h - 1], ink)
        draw.rectangle([left + 3, 80, right - 3, h - 4], steel)
        draw.rectangle([left + 13, 80, right - 6, h - 4], dark)
        draw.line([(left + 4, 80), (left + 4, h - 6)], lit, 2)
        for y in (150, 330, 510):
            draw.ellipse([left + 6, y, left + 12, y + 6], ink)
    draw.polygon([(6, 8), (w - 7, 8), (w - 1, 18), (w - 1, 78), (w - 14, 92), (13, 92), (0, 78), (0, 18)], ink)   # 捲筒箱
    draw.polygon([(9, 12), (w - 10, 12), (w - 5, 20), (w - 5, 60), (4, 60), (4, 20)], steel)
    draw.polygon([(4, 60), (w - 5, 60), (w - 5, 76), (w - 16, 88), (15, 88), (4, 76)], dark)
    draw.line([(10, 14), (w - 11, 14)], lit, 3)
    for x in (22, w - 28):
        for y in (28, 48):
            draw.ellipse([x, y, x + 7, y + 7], ink)
    draw.rectangle([x0 - 24, y1, x1 + 24, h - 1], ink)   # 門檻
    draw.rectangle([x0 - 22, y1 + 3, x1 + 22, h - 3], dark)
    frame = weathered(frame, 0.12, 0.96)
    shade = Image.new("RGBA", frame.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(shade)
    draw.rectangle([x0, y0, x1, y0 + 12], (6, 7, 10, 210))
    draw.rectangle([x0, y0, x0 + 4, y1], (6, 7, 10, 150))
    draw.rectangle([x1 - 5, y0, x1, y1], (6, 7, 10, 150))
    shade = shade.filter(ImageFilter.GaussianBlur(4))
    frame.paste((0, 0, 0, 0), HOLE)
    frame.paste(shade.crop(HOLE), HOLE[:2])
    whole = Image.new("RGBA", SHUTTER, (0, 0, 0, 0))
    whole.paste(curtain, HOLE[:2])
    whole = Image.alpha_composite(whole, frame)
    for name, part in (("", whole), ("_frame", frame), ("_curtain", curtain)):
        save(part, f"common__closed_shutter{name}", COMMON)
        save(normal_of(part), f"common__closed_shutter{name}_n", COMMON)
    print("closed_shutter opening", [round(v / SHUTTER[i % 2], 4) for i, v in enumerate(HOLE)])


if __name__ == "__main__":
    steel = Image.open(PARTS / "door_parts__steel_frame.png").convert("RGBA")
    steel_n = flat_around(Image.open(PARTS / "door_parts__steel_frame_n.png"))
    whole = set_in_wall(weathered(repainted(steel, (1.0, 0.98, 0.93), 0.1), 0.15, 0.96), (0.25, 0.245, 0.235))
    save(whole, "door_parts__siding_frame")
    save(steel_n, "door_parts__siding_frame_n")
    opening("siding", steel, whole, (0.1187, 0.0574, 0.8406, 0.9471))
    leaf = siding_leaf()
    save(leaf, "door_parts__siding_leaf")
    save(normal_of(leaf), "door_parts__siding_leaf_n")
    # 阿梨家的後門：屋裡過梁是磚的顏色，外面是水泥的顏色
    wood = Image.open(PARTS / "door_parts__wood_frame.png").convert("RGBA")
    save(calm(Image.open(PARTS / "door_parts__wood_leaf.png"), 0.34), "door_parts__home_leaf")
    Image.open(PARTS / "door_parts__wood_leaf_n.png").save(PARTS / "door_parts__home_leaf_n.png", optimize=True)
    for name, beam in (("home_in", (0.235, 0.165, 0.14)), ("home_out", (0.15, 0.165, 0.165))):
        whole = set_in_wall(calm(wood, 0.3), beam)
        save(whole, f"door_parts__{name}_frame")
        save(flat_around(Image.open(PARTS / "door_parts__wood_frame_n.png")), f"door_parts__{name}_frame_n")
        opening(name, wood, whole, (0.1437, 0.1118, 0.8438, 0.9529))
    shutter()
