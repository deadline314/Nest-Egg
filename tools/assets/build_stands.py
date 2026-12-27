#!/usr/bin/env python3
"""站得上去的東西（BG-163）：把畫好的圖裁成 data/environment/stands.json 寫的尺寸，左端、中間、右端排成一條，並做法線。

    python tools/assets/build_stands.py [種類 ...]

畫好的圖放 assets_src/generated/stands/<種類>.png（一張）或 <種類>_left／_mid／_right.png（可以接長的）。還沒有圖的種類用這支畫的暫代。
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import depth_normals

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets_src/generated/stands"
OUT = ROOT / "art/environment/stands"
PROPS = ROOT / "art/environment/scene_props"
PX = 8
INK, STEEL, DARK, RUST = (20, 21, 26), (70, 76, 84), (42, 47, 55), (104, 60, 40)
CONCRETE, WOOD, BRICK, CLOTH = (92, 94, 98), (92, 76, 64), (92, 60, 52), (66, 78, 76)


def keyed(name: str, solid=0) -> Image.Image:
    """素色背景的原圖去背：離背景色越遠越實。solid＝第幾列以上，東西本身有跟背景一樣淺的地方（米袋），沒跟外面連在一起的都算實的。"""
    image = np.asarray(Image.open(SOURCE / f"{name}_raw.png").convert("RGB")).astype(np.float32)
    away = np.abs(image - image[4, 4]).max(axis=2)
    alpha = np.clip((away - 14.0) / 60.0, 0.0, 1.0)[..., None]
    if solid:
        outside = Image.fromarray((away < 40.0).astype(np.uint8) * 255).copy()
        ImageDraw.floodfill(outside, (0, 0), 128)
        alpha[:solid] = np.where(np.asarray(outside)[:solid, :, None] == 128, alpha[:solid], 1.0)
    colour = np.where(alpha > 0.02, (image - image[4, 4] * (1.0 - alpha)) / np.maximum(alpha, 0.02), 0.0)
    return Image.fromarray(np.concatenate([np.clip(colour, 0, 255), alpha * 255.0], axis=2).astype(np.uint8), "RGBA")


def cut(raw: Image.Image, box: tuple[float, float, float, float], width: float, height: float) -> Image.Image:
    """原圖的一塊（左、上、右、下，原圖像素）縮成 width × height 世界像素。"""
    return raw.crop([round(v) for v in box]).resize((round(width * PX), round(height * PX)), Image.LANCZOS)


def mirrored(half: Image.Image, middle: Image.Image) -> Image.Image:
    """左端、中間、鏡射的右端排成一條。"""
    sheet = Image.new("RGBA", (half.width * 2 + middle.width, half.height))
    sheet.paste(half, (0, 0)), sheet.paste(middle, (half.width, 0))
    sheet.paste(half.transpose(Image.FLIP_LEFT_RIGHT), (half.width + middle.width, 0))
    return sheet


RAIL = 26   # 欄杆多高（世界像素）
DECK = 362  # 後陽台原圖裡踩的那條線在第幾列


def balcony(size: tuple[int, int]) -> Image.Image:
    """後陽台：兩端取原圖左端，中間取欄杆直的一段，樓板壓薄，托座移到兩端底下。"""
    raw = keyed("balcony")

    def column(x: float, width: int) -> Image.Image:
        part = Image.new("RGBA", (width * PX, size[1]))
        part.alpha_composite(cut(raw, (x, 220, x + width * 7.5, DECK), width, RAIL))
        part.alpha_composite(cut(raw, (x, DECK, x + width * 7.5, DECK + 92), width, 9), (0, RAIL * PX))
        return part

    left = Image.new("RGBA", (24 * PX, size[1]))
    left.alpha_composite(cut(raw, (221, 446, 221 + 105, 504), 14, 7), (5 * PX, (RAIL + 8) * PX))
    left.alpha_composite(column(54, 24))
    return mirrored(left, column(420, 16))


def escape(size: tuple[int, int]) -> Image.Image:
    """逃生梯平台：斜撐與鋼格板是一張圖，欄杆借後陽台那張（同一種鏽鐵）。"""
    raw, rail = keyed("escape_no_rail"), keyed("balcony")

    def column(x: float, rail_x: float, width: int) -> Image.Image:
        part = Image.new("RGBA", (width * PX, size[1]))
        part.alpha_composite(cut(rail, (rail_x, 220, rail_x + width * 7.5, DECK - 14), width, RAIL))
        part.alpha_composite(cut(raw, (x, 216, x + width * 12, 216 + 20 * 12), width, 20), (0, RAIL * PX))
        return part

    return mirrored(column(119, 110, 24), column(600, 420, 8))


def tarp(size: tuple[int, int]) -> Image.Image:
    """帆布大棚：整張剛好是一座棚的寬。"""
    return cut(keyed("tarp"), (14, 119, 1523, 119 + 20 * 13.47), size[0] / PX, 20)


def pipe_rack(size: tuple[int, int]) -> Image.Image:
    """水管架：整張裁進來，吊架的頂比鋼格板高一個像素。"""
    return cut(keyed("pipe_rack"), (38, 170, 1506, 170 + 17 * 11.47), size[0] / PX, 17)


def whole(name: str, box: tuple[int, int, int, int]):
    """整件一張圖：把 box 這一塊縮成整件的大小。"""
    return lambda size: cut(keyed(name), box, size[0] / PX, size[1] / PX)


def stacked(width: int, *parts: Image.Image) -> Image.Image:
    """一塊一塊往下排。"""
    sheet, y = Image.new("RGBA", (width, sum(part.height for part in parts))), 0
    for part in parts:
        sheet.paste(part, (0, y))
        y += part.height
    return sheet


def freezer(size: tuple[int, int]) -> Image.Image:
    """營業用冰箱：同一台並排兩台，右邊那台鏡射，把手在中間。"""
    one = cut(keyed("freezer"), (199, 68, 588, 1027), 16, size[1] / PX).transpose(Image.FLIP_LEFT_RIGHT)
    return mirrored(one, Image.new("RGBA", (0, size[1])))


def rice_sacks(size: tuple[int, int]) -> Image.Image:
    """米袋堆：原圖三排寬，取左邊一排半和最右邊收尾的地方。"""
    raw, sheet = keyed("rice_sacks", solid=800), Image.new("RGBA", size)
    sheet.paste(cut(raw, (13, 311, 354, 933), 26.5, 48), (0, 0))
    sheet.paste(cut(raw, (680, 311, 752, 933), 5.5, 48), (round(26.5 * PX), 0))
    return Image.fromarray((np.asarray(sheet) * np.array([0.6, 0.6, 0.58, 1.0])).astype(np.uint8), "RGBA")   # 原圖的米袋是全白的，暗廚房裡太跳


def bike_shed(size: tuple[int, int]) -> Image.Image:
    """鐵皮車棚：棚頂和柱腳照原圖，中間的柱子拉長到這裡要的高度。"""
    raw, wide = keyed("bike_shed"), size[0] / PX
    return stacked(size[0], cut(raw, (21, 256, 1388, 392), wide, 11), cut(raw, (21, 392, 1388, 640), wide, 47), cut(raw, (21, 640, 1388, 703), wide, 6))


def wood_floor(size: tuple[int, int]) -> Image.Image:
    """斷掉的木樓板：兩端斷口照原圖，中間取直的一段；底下兩個鎖在牆上的托架，跟逃生梯同一款。"""
    raw, sheet, x = keyed("wood_floor", solid=512), Image.new("RGBA", size), 0
    brace = cut(keyed("escape_no_rail"), (148, 250, 416, 456), 26, 20)
    for left in (6, size[0] // PX - 32):
        sheet.alpha_composite(brace, (left * PX, 12 * PX))
    for left, width in ((62, 16), (420, 48), (1476 - 232, 16)):
        plank = np.asarray(cut(raw, (left, 154, left + width * 14.5, 154 + 18 * 14.5), width, 18)).copy()
        plank[12 * PX:, :, :3] //= 2   # 掉下來的灰泥原圖是白的
        sheet.alpha_composite(Image.fromarray(plank, "RGBA"), (x * PX, 0))
        x += width
    return sheet


def hoist_beam(size: tuple[int, int]) -> Image.Image:
    """吊貨鐵樑：滑輪在第 40 像素，貨箱掛在它底下。"""
    sheet = Image.new("RGBA", size)
    sheet.paste(cut(keyed("hoist_beam"), (65, 199, 1104, 395), 43, 8.5), (0, 0))
    return sheet


def range_hood(size: tuple[int, int]) -> Image.Image:
    """整座罩子照原圖；站的是下層那塊寬的平頂，後面的斜板和風管往上接到樓板。"""
    raw, sheet, scale = keyed("hood"), Image.new("RGBA", size), size[0] / PX / 1016.0
    body = cut(raw, (38, 82, 1054, 742), size[0] / PX, 660 * scale)
    duct = cut(raw, (38, 86, 1054, 300), size[0] / PX, 214 * scale)
    y = size[1] - 4 * PX - body.height   # 寬的平頂（原圖 490 那一條）對到站的高度，罩口離格子底還有 4
    while y > -duct.height:   # 風管往上接
        sheet.alpha_composite(duct.crop((0, max(0, -y), duct.width, duct.height)), (0, max(0, y)))
        y -= duct.height
    sheet.alpha_composite(body, (0, size[1] - 4 * PX - body.height))
    return sheet


def stair_tile(post_every: int):
    """鋼樓梯和樓梯平台的一段：扶手（上下兩道橫桿、每段一根立柱）和底下的槽鋼，跟逃生梯平台同一批原圖。斜著放的時候由遊戲把它順著斜度錯開。"""
    def draw(size: tuple[int, int]) -> Image.Image:
        steel, rail, sheet = keyed("escape_no_rail"), keyed("balcony"), Image.new("RGBA", size)
        wide = size[0] / PX
        for x in range(0, round(wide), post_every):
            sheet.alpha_composite(cut(rail, (124, 226, 138, 350), 2.2, RAIL + 1), (x * PX + 4, 0))
        for y in (0, RAIL // 2):
            sheet.alpha_composite(cut(rail, (150, 220, 150 + wide * 9, 230), wide, 1.7), (0, y * PX))
        sheet.alpha_composite(cut(steel, (470, 217, 470 + wide * 12, 283), wide, size[1] // PX - RAIL), (0, RAIL * PX))
        return sheet
    return draw


def roof_edge(size: tuple[int, int]) -> Image.Image:
    """屋頂女兒牆的壓頂：後陽台樓板的水泥邊。"""
    return cut(keyed("balcony"), (60, DECK, 60 + size[0] / PX * 9, DECK + 66), size[0] / PX, size[1] / PX)


def glass_walk(size: tuple[int, int]) -> Image.Image:
    """吊掛步道的一片玻璃橋面（NE-708）：兩端是扯斷的鋼樑和裂開的玻璃，中間是厚玻璃配橫樑；最上面一條受光的亮邊看得出能踩。"""
    sheet = Image.new("RGBA", size)
    draw = ImageDraw.Draw(sheet)
    w, h = size[0] / PX, size[1] / PX
    glass, glass_deep, edge, steel, steel_lit = (126, 168, 178, 150), (58, 92, 106, 176), (255, 226, 186, 255), (64, 70, 78, 255), (150, 146, 140, 255)

    def poly(points, fill, line=0.5):
        points = [(x * PX, y * PX) for x, y in points]
        draw.polygon(points, fill=fill)
        if line:
            draw.line(points + points[:1], fill=INK + (255,), width=round(line * PX), joint="curve")

    left, right = 2.6, w - 2.8
    poly([(left + 1.2, 2), (right - 0.4, 2), (right + 1.0, 4.4), (right - 0.8, 6.6), (left - 0.6, 6.6), (left - 1.6, 4.8)], glass)
    poly([(left - 0.6, 5.0), (right - 0.2, 5.0), (right - 0.8, 6.6), (left - 0.6, 6.6)], glass_deep, 0)
    for x in np.arange(6.0, w - 4.0, 12.0):   # 玻璃裡斜斜的反光
        poly([(x, 2.6), (x + 3.0, 2.6), (x + 1.2, 6.2), (x - 1.8, 6.2)], (226, 232, 226, 70), 0)
    poly([(left - 2.4, 7.0), (right + 2.8, 7.0), (right + 1.4, 8.6), (right + 2.2, 10.4), (left - 1.4, 10.4), (left - 2.8, 9.0)], steel)
    poly([(left - 1.6, 7.3), (right + 1.8, 7.3), (right + 1.4, 8.2), (left - 1.9, 8.2)], steel_lit, 0)
    for x in np.arange(left + 2.0, right, 12.0):
        poly([(x, 6.2), (x + 2.0, 6.2), (x + 2.0, 11.4), (x, 11.4)], steel, 0.4)
    draw.line([((left + 1.2) * PX, 2 * PX), ((right - 0.4) * PX, 2 * PX)], fill=edge, width=round(1.1 * PX))
    for x, way in ((left + 0.4, 1), (right - 0.2, -1)):   # 裂口的紋路
        draw.line([(x * PX, 4.2 * PX), ((x + way * 3.0) * PX, 3.2 * PX), ((x + way * 4.2) * PX, 5.2 * PX)], fill=(236, 240, 236, 190), width=3)
        draw.line([((x + way * 3.0) * PX, 3.2 * PX), ((x + way * 6.4) * PX, 2.6 * PX)], fill=(236, 240, 236, 150), width=3)
    return sheet


CUTTERS = {"glass_walk": glass_walk, "steel_stair": stair_tile(32), "steel_landing": stair_tile(16), "roof_edge": roof_edge, "freezer": freezer, "rice_sacks": rice_sacks, "bike_shed": bike_shed, "wood_floor": wood_floor, "hoist_beam": hoist_beam, "range_hood": range_hood,
           "ac_two": whole("ac_two", (88, 90, 688, 1026)), "door_canopy": whole("door_canopy", (52, 123, 1295, 483)),
           "switch_box": whole("switch_box", (136, 169, 824, 974)), "retaining_wall": whole("retaining_wall", (12, 415, 890, 817)),
           "balcony": balcony, "escape": escape, "tarp": tarp, "pipe_rack": pipe_rack,
           "dumpster": whole("dumpster", (84, 163, 1070, 763)), "ac_bracket": whole("ac_bracket", (128, 162, 774, 786))}


def painted(name: str, widths: list[int], height: int) -> Image.Image | None:
    if name in CUTTERS:
        return CUTTERS[name]((sum(widths) * PX, height * PX))
    single = SOURCE / f"{name}.png"
    if single.exists():
        return Image.open(single).convert("RGBA").resize((sum(widths) * PX, height * PX), Image.LANCZOS)
    sheet, x = Image.new("RGBA", (sum(widths) * PX, height * PX)), 0
    for part, width in zip(("left", "mid", "right"), widths):
        path = SOURCE / f"{name}_{part}.png"
        if width and not path.exists():
            return None
        if width:
            sheet.paste(Image.open(path).convert("RGBA").resize((width * PX, height * PX), Image.LANCZOS), (x * PX, 0))
        x += width
    return sheet


def placeholder(name: str, cut: list[int], height: int) -> Image.Image:
    width = sum(cut)
    image = Image.new("RGBA", (width * PX, height * PX))
    pen = ImageDraw.Draw(image)

    def box(x, y, w, h, tone, edge=0.5):
        if edge:
            pen.rectangle([x * PX, y * PX, (x + w) * PX - 1, (y + h) * PX - 1], fill=INK)
        pen.rectangle([(x + edge) * PX, (y + edge) * PX, (x + w - edge) * PX - 1, (y + h - edge) * PX - 1], fill=tone)

    def bar(points, tone, thick):
        pen.line([(x * PX, y * PX) for x, y in points], fill=INK, width=round((thick + 1) * PX))
        pen.line([(x * PX, y * PX) for x, y in points], fill=tone, width=round(thick * PX))

    if name == "floor_grate":
        box(0, 0, width, height, STEEL)
        for x in range(2, width, 4):
            box(x, 2, 1.5, height - 4, INK, 0)
    elif name == "exhaust_box":
        box(0, 0, 32, 48, STEEL)
        for x in range(4, 28, 3):
            box(x, 5, 1.2, 20, INK, 0)
        for y in (30, 36, 42):
            box(3, y, 26, 2, DARK, 0)
    elif name == "locker":
        body, grain = (58, 74, 78), np.random.default_rng(3)
        box(0, 0, 32, 48, body), box(0, 0, 32, 3, STEEL), box(0, 46, 32, 2, DARK, 0)
        for left in (1.5, 16.5):   # 兩扇門：門縫、百葉、受光的左緣
            box(left, 4, 14, 41, tuple(int(c * 0.9) for c in body)), box(left + 0.8, 5, 0.6, 39, STEEL, 0)
            for y in (8, 11, 14):
                box(left + 3, y, 8, 1, INK, 0)
        box(12.5, 24, 2, 5, STEEL), box(17.5, 24, 2, 5, STEEL), box(14.2, 26, 3.6, 4, RUST)
        flood = Image.new("RGBA", image.size)   # 淹過水的水線：越往下泥越厚，上緣高低不平
        mud, line = ImageDraw.Draw(flood), 34 + np.convolve(grain.normal(0, 3, width * PX + 24), np.ones(25) / 25, "valid") * 2
        for x in range(4, width * PX - 4):
            mud.line([(x, line[x] * PX), (x, 46 * PX)], fill=(72, 60, 48, 150))
            mud.line([(x, line[x] * PX + 40), (x, 46 * PX)], fill=(58, 48, 40, 205))
            mud.line([(x, line[x] * PX), (x, line[x] * PX + 4)], fill=(96, 84, 66, 200))
        image.alpha_composite(flood)
        box(15.6, 4, 0.8, 42, INK, 0)
    elif name == "valve_box":
        box(0, 0, 32, 48, (74, 70, 64)), box(0, 0, 32, 3, STEEL)
        pen.ellipse([6 * PX, 12 * PX, 26 * PX, 32 * PX], outline=INK, width=5 * PX)
        pen.ellipse([7 * PX, 13 * PX, 25 * PX, 31 * PX], outline=RUST, width=3 * PX)
        box(9, 40, 6, 8, RUST), box(18, 40, 6, 8, RUST)
    elif name == "roof_hatch":   # 蓋住的活板門：左右兩個厚門框、中間一塊壓紋鐵板、一個拉環和兩個鉸鏈
        box(0, 0, width, height, DARK), box(0, 0, width, 2.5, STEEL)
        box(3, 3.5, width - 6, height - 5, (56, 60, 66))
        for x in range(6, width - 6, 3):
            box(x, 6 + x % 2 * 2, 1.4, 0.7, STEEL, 0)
        for x in (4, width - 9):
            box(x, 1, 5, 4, RUST), box(x + 2, 2.2, 1, 1, INK, 0)
        box(width / 2 - 3, 5, 6, 3.5, INK, 0), box(width / 2 - 2, 6, 4, 1.2, STEEL, 0)
    return image


def build(name: str, kind: dict) -> None:
    height = kind["height"] + kind.get("rise", 0)
    image = painted(name, kind["cut"], height)
    note = "" if image else "（暫代）"
    image = image or placeholder(name, kind["cut"], height)
    OUT.mkdir(parents=True, exist_ok=True)
    image.save(OUT / f"{name}.png")
    normal = depth_normals.depth_normal_map(np.asarray(image).astype(np.float32) / 255.0, "flat", round_px=5.0)
    Image.fromarray((normal * 255.0 + 0.5).astype(np.uint8), "RGBA").save(OUT / f"{name}_n.png")
    print(f"art/environment/stands/{name}.png{note}")


if __name__ == "__main__":
    KINDS = json.loads((ROOT / "data/environment/stands.json").read_text(encoding="utf-8"))["kinds"]
    for wanted in sys.argv[1:] or KINDS:
        build(wanted, KINDS[wanted])
