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
from PIL import Image, ImageDraw, ImageFilter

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
GALLERY_RAIL = 32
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


GLASS_EDGE = ROOT / "assets_src/generated/glass_edge"   # 吊台和橋墩的原畫，跟玻璃邊緣的桅杆、風向袋同一批


def glass_edge(name: str, rust: float = 1.0) -> Image.Image:
    """原畫：邊緣收乾淨，鐵的部分照夕陽調暖；rust＝鐵原本的顏色留幾成。"""
    pixels = np.asarray(Image.open(GLASS_EDGE / f"{name}.webp").convert("RGBA")).astype(np.float32) / 255
    colour, grey = pixels[..., :3], pixels[..., :3].mean(axis=2, keepdims=True)
    steel = pixels[..., :1] > pixels[..., 2:3] * 1.5
    colour = np.where(steel, colour * rust + grey * np.float32((1.06, 0.97, 0.90)) * (1 - rust), colour)
    alpha = np.clip((pixels[..., 3:] - 0.35) / 0.55, 0, 1)
    return Image.fromarray((np.concatenate([np.clip(colour, 0, 1), alpha], axis=2) * 255 + 0.5).astype(np.uint8), "RGBA")


def sunlit_top(sheet: Image.Image, y: float, left: float, right: float) -> Image.Image:
    """踩的那條線：一條乾淨的亮邊，吊台和橋墩一樣粗。"""
    ImageDraw.Draw(sheet).rectangle([left * PX, y * PX, right * PX, (y + 0.45) * PX], fill=(255, 238, 206, 255))
    return sheet


def glass_walk(size: tuple[int, int]) -> Image.Image:
    """吊掛步道的一片玻璃橋面（NE-708）：左端、中間兩顆螺栓、斷掉的右端；玻璃比原畫厚一點，扣環留在上面。"""
    raw, sheet, x = glass_edge("deck", 0.45), Image.new("RGBA", size), 0
    for left, right, width in ((133, 598, 23), (598, 909, 16), (909, 1428, 25)):
        for y0, y1, y, high in ((101, 203, 0, 5), (203, 233, 5, 2.6), (233, 384, 7.6, 7.4)):
            sheet.paste(cut(raw, (left, y0, right, y1), width, high), (x * PX, round(y * PX)))
        x += width
    return sunlit_top(sheet, 5, 0.3, 63.2)


def bridge_pier(size: tuple[int, int]) -> Image.Image:
    """斷橋的橋墩（NE-708）：玻璃地板、鋼架、水泥墩，水泥往下接到雲裡。"""
    raw = glass_edge("pier")
    top, joint, foot = 68, 580, 930   # 踩的那條線、水泥牆面開始的地方、原畫的底
    high = (joint - top) * 96 / 1130
    sheet = Image.new("RGBA", size)
    sheet.paste(cut(raw, (208, top, 1338, joint), 96, high), (0, 0))
    sheet.paste(cut(raw, (208, joint, 1338, foot), 96, size[1] / PX - high), (0, round(high * PX)))
    return sunlit_top(sheet, 0, 1.8, 94.2)


def prop(name: str) -> Image.Image:
    return Image.open(PROPS / name.split("__")[0] / f"{name}.png").convert("RGBA")


def levelled(image: Image.Image, drop: float, pivot: float = 0) -> Image.Image:
    """把歪著的東西扳平：從 pivot 那一欄起，每往右一個像素、往上移 drop 個像素。"""
    return image.transform(image.size, Image.AFFINE, (1, 0, 0, drop, 1, -drop * pivot), Image.BICUBIC)


TRAY = "abandoned_factory__fallen_cable_tray"
TRAY_RISE = 14   # 散開的電線比踩的那條線高出多少（世界像素）


def cable_tray(size: tuple[int, int]) -> Image.Image:
    """牆上的線槽（BG-167）：兩端有托架，中間取直的一段。"""
    raw, sheet, x = prop(TRAY), Image.new("RGBA", size), 0
    for left, width in ((5, 24), (110, 48), (525, 24)):
        sheet.paste(cut(raw, (left, -2, left + width * 4.05, -2 + 25 * 4.05), width, 25), (x * PX, 0))
        x += width
    return sheet


def cable_tray_fallen(size: tuple[int, int]) -> Image.Image:
    """斷掉垂下來的線槽：斷口照原圖，直的那一截蓋在散開的電線上面。扳平畫，斜度由遊戲給。"""
    raw, sheet, scale = prop(TRAY), Image.new("RGBA", size), 4.05
    left, top, high = 1024 - size[0] / PX * scale, 10 - TRAY_RISE * scale, size[1] / PX
    straight = raw.copy()
    straight.paste((0, 0, 0, 0), (608, 58, 640, raw.height))   # 歪掉那一截的頭，換成下面扳平的
    loose = levelled(raw, 0.31, 640)
    ImageDraw.Draw(loose).polygon([(0, 0), (690, 0), (634, 40), (0, 40)], fill=(0, 0, 0, 0))   # 電線從槽口斜著散出來，不要一刀切齊
    for picture, start, end, down in ((loose, 634, 1024, 28), (straight, left, 637, 0)):   # 先畫散開的，再蓋上直的
        part = cut(picture, (start, top + down, end, top + down + high * scale), (end - start) / scale, high)
        sheet.alpha_composite(part, (round((start - left) / scale * PX), 0))
    return sheet


def worn(image: Image.Image) -> Image.Image:
    """別的場景借來的機器太新太鮮豔：褪色、壓暗、偏暖，青色的燈和反光變成灰的（BG-167）。"""
    pixels = np.asarray(image).astype(np.float32)
    colour, grey = pixels[..., :3], pixels[..., :3].mean(axis=2, keepdims=True)
    cold = np.clip((pixels[..., 2:3] - pixels[..., :1]) / 40, 0, 1)
    faded = grey + (colour - grey) * (0.6 - 0.5 * cold)
    faded = np.where(faded > 110, 110 + (faded - 110) * 0.5, faded) * np.array([0.92, 0.86, 0.78])
    return Image.fromarray(np.dstack([faded.clip(0, 255), pixels[..., 3]]).astype(np.uint8), "RGBA")


def burst_pipe(size: tuple[int, int]) -> Image.Image:
    """爆開的大水管：左端從牆上的套管出來，兩個吊架掛著，右端是破口和彎頭。中間直管可以接長。"""
    raw = prop("abandoned_factory__burst_main_pipe")
    left, scale = 24, (848 + 24) / (size[0] / PX)
    sheet = Image.new("RGBA", (raw.width + left, raw.height + 40))
    y, big = 166, Image.new("RGBA", (sheet.width * 4, sheet.height * 4))   # 管子中心在第幾列；套管放大畫再縮，邊緣才平滑
    pen = ImageDraw.Draw(big)
    for x, around, tone in ((66, 66, INK), (66, 63, (58, 54, 50, 255)), (66, 56, (40, 38, 37, 255)), (66, 52, (12, 12, 14, 255))):
        pen.ellipse([4 * v for v in (x - around, y - around, x + around, y + around)], fill=tone)   # 牆上的套管：法蘭圈和黑洞
    for turn in range(8):
        at = np.array([66, y]) + 59 * np.array([np.cos(turn * np.pi / 4 + 0.4), np.sin(turn * np.pi / 4 + 0.4)])
        pen.ellipse((*(at * 4 - 16), *(at * 4 + 16)), fill=(88, 80, 72, 255), outline=INK, width=4)
    sheet = big.resize(sheet.size, Image.LANCZOS)
    pen = ImageDraw.Draw(sheet)
    pipe = Image.new("RGBA", sheet.size)
    pipe.paste(raw, (left, 0))
    clear = np.asarray(pipe).copy()
    columns, rows = np.arange(sheet.width)[None, :], np.arange(sheet.height)[:, None]
    clear[(columns < 66) & ((columns - 66) ** 2 + (rows - y) ** 2 > 48 ** 2)] = 0   # 左端轉進牆裡，看到的是圓的
    shade = np.clip((columns - 20) / 50, 0.25, 1.0)[..., None]
    clear[..., :3] = (clear[..., :3] * shade).astype(np.uint8)
    sheet.alpha_composite(Image.fromarray(clear, "RGBA"))
    steel = np.asarray(prop("abandoned_factory__collapsed_roof").crop((190, 48, 540, 64)).convert("L")).astype(np.float32)[..., None] * np.array([1.05, 0.98, 0.9])
    steel = Image.fromarray(steel.clip(0, 255).astype(np.uint8)).convert("RGBA")   # 吊架用屋頂鋼樑的鐵：畫法才一樣
    for x in (156, 600 + left):   # 吊架：牆上的托座、吊桿、包住管子的鐵箍
        rod = steel.rotate(90, expand=True)
        sheet.paste(rod.crop((3, 20, 11, 130)), (x - 4, 10))
        sheet.paste(steel.crop((40, 0, 74, 15)), (x - 17, 0))
        band = np.asarray(sheet.crop((x - 8, 115, x + 8, 218))).astype(np.float32)   # 鐵箍貼著管子的明暗
        grey = band[..., :3].mean(axis=2, keepdims=True) * np.array([0.98, 0.93, 0.86]) * 0.85
        sheet.paste(Image.fromarray(np.dstack([grey, np.full(band.shape[:2], 255.0)]).astype(np.uint8), "RGBA"), (x - 8, 115))
        for box in ((x - 5, 14, x + 4, 116), (x - 18, 0, x + 17, 15), (x - 9, 114, x + 8, 218)):
            pen.rectangle(box, outline=INK, width=2)
        for side in (-11, 10):
            pen.ellipse((x + side - 3, 4, x + side + 3, 10), fill=(96, 88, 78, 255), outline=INK)
    top = 121 - 32 * scale
    return cut(sheet, (0, top, sheet.width - 1, top + size[1] / PX * scale), size[0] / PX, size[1] / PX)


def floor_sweeper(size: tuple[int, int]) -> Image.Image:
    """駕駛式洗地車（BG-167）：車身上有一個像字又不是字的刮痕，用旁邊乾淨的鐵皮蓋掉。"""
    raw = keyed("floor_sweeper")
    patch = raw.crop((560, 597, 606, 629))
    mask = Image.new("L", patch.size)
    ImageDraw.Draw(mask).rectangle((5, 5, patch.width - 6, patch.height - 6), fill=255)
    raw.paste(patch, (608, 597), mask.filter(ImageFilter.GaussianBlur(2)))
    return cut(raw, (108, 157, 984, 704), size[0] / PX, size[1] / PX)


def gallery(size: tuple[int, int]) -> Image.Image:
    """二樓鋼走廊（BG-167）：左端焊在牆柱上，右端被屋頂撞斷。原圖的欄杆只到膝蓋，把橫桿之間的空隙拉高，桿子本身不變粗。"""
    raw, scale, deck, bent = keyed("gallery"), 1500 / (size[0] / PX), 388, 1364
    tall = round(GALLERY_RAIL * scale)
    rail = Image.new("RGBA", (raw.width, tall))
    gap = (tall - 14 - 14 - 46) // 2
    y = 0
    for top, bottom, high in ((263, 277, 14), (277, 307, gap), (307, 321, 14), (321, 342, tall - 74 - gap), (342, 388, 46)):
        rail.paste(raw.crop((0, top, bent, bottom)).resize((bent, high), Image.LANCZOS), (0, y))
        y += high
    rail.paste(raw.crop((bent, 263, raw.width, deck)).resize((raw.width - bent, tall), Image.LANCZOS), (bent, 0))
    sheet = Image.new("RGBA", size)
    sheet.paste(rail.crop((22, 0, 1522, tall)).resize((size[0], GALLERY_RAIL * PX), Image.LANCZOS), (0, 0))
    under = size[1] / PX - GALLERY_RAIL
    sheet.paste(cut(raw, (22, deck, 1522, deck + under * scale), size[0] / PX, under), (0, GALLERY_RAIL * PX))
    return sheet


def _pieces(mask: np.ndarray, least: int) -> np.ndarray:
    """只留面積夠大的連續塊。"""
    from scipy import ndimage
    labels, _ = ndimage.label(mask, np.ones((3, 3)))
    keep = np.bincount(labels.ravel()) >= least
    keep[0] = False
    return keep[labels]


ROOF_RISE = 26   # 後面的浪板比踩的那條線高出多少（世界像素）
ROOF_FALL = 96 / 208   # 遊戲把這張圖往右下斜多少


def _torn_sheet(wide: int, high: int, seed: int, tone: float) -> Image.Image:
    """一片撕破的浪板：料子取自撕開的浪板牆，四邊參差，撕開的邊翻出淺色的鐵。"""
    width, height = wide * 2, high * 2   # 畫兩倍大再縮，邊緣才不會一格一格
    dice = np.random.default_rng(seed)
    strip = prop("abandoned_factory__torn_sheet_wall").crop((62, 120, 152, 560)).convert("RGB").resize((180, 880), Image.LANCZOS)
    sheet = Image.new("RGB", (width, height))
    for x in range(0, width, strip.width):
        sheet.paste(strip.resize((strip.width, max(height, 880))), (x, 0))
    corners = []
    for start, end, bite in (((0, 0), (width, 0), 0.16), ((width, 0), (width, height), 0.12), ((width, height), (0, height), 0.3), ((0, height), (0, 0), 0.12)):
        steps = max(4, round(np.hypot(end[0] - start[0], end[1] - start[1]) / 52))
        inward = np.array([-(end[1] - start[1]), end[0] - start[0]]) / max(1, np.hypot(end[0] - start[0], end[1] - start[1]))
        for step in range(steps):
            at = np.array(start) + (np.array(end) - start) * (step + dice.uniform(-0.3, 0.3)) / steps
            corners.append(tuple(at + inward * min(width, height) * dice.uniform(0.02, bite)))
    mask = Image.new("L", sheet.size)
    ImageDraw.Draw(mask).polygon(corners, fill=255)
    whole = _pieces(np.asarray(mask.filter(ImageFilter.MinFilter(21))) > 0, width * height // 4)   # 去掉尖角外的碎片
    mask = Image.fromarray(whole.astype(np.uint8) * 255).filter(ImageFilter.MaxFilter(21))
    lit = np.asarray(sheet).astype(np.float32) * tone * 1.5
    inner = np.asarray(mask.filter(ImageFilter.MinFilter(15))) > 0
    rim = (np.asarray(mask) > 0) & ~inner & (np.asarray(Image.fromarray((dice.random((height // 48 + 1, width // 48 + 1)) * 255).astype(np.uint8)).resize(sheet.size)) > 95)
    lit[rim] = np.array([128, 124, 116]) * tone
    lit[(np.asarray(mask) > 0) & (np.asarray(mask.filter(ImageFilter.MinFilter(5))) == 0)] = 14
    return Image.fromarray(np.dstack([lit.clip(0, 255), np.asarray(mask)]).astype(np.uint8), "RGBA").resize((wide, high), Image.LANCZOS)


def fallen_roof(size: tuple[int, int]) -> Image.Image:
    """塌下來的一片屋頂：前面是踩的鋼樑和桁架，後面帶著一大片撕破的浪板和破布，落地那頭壓著碎塊。圖是平的，斜度由遊戲給。"""
    pixels = np.asarray(levelled(prop("abandoned_factory__collapsed_roof"), -0.03)).copy()
    red, blue, light = pixels[..., 0].astype(int), pixels[..., 2].astype(int), pixels[..., :3].max(axis=2)
    sky = Image.fromarray(((blue - red > 1) & (light < 75)).astype(np.uint8) * 255)
    sky = _pieces(np.asarray(sky.filter(ImageFilter.MedianFilter(5)).filter(ImageFilter.MaxFilter(3))) > 0, 500)
    pixels[sky] = 0
    pixels[~_pieces(pixels[..., 3] > 40, 900)] = 0   # 天空拿掉以後剩下的碎點
    frame, scale = Image.fromarray(pixels, "RGBA"), 1020 / (size[0] / PX)
    line = round(ROOF_RISE * scale)   # 踩的那條線在第幾列
    sheet = Image.new("RGBA", (1020, round(size[1] / PX * scale)))
    for x, y, width, height, turn, seed, tone in ((20, -70, 300, 270, 3, 4, 0.62), (520, -96, 330, 250, -4, 9, 0.6), (270, -118, 330, 330, -2, 2, 0.85), (740, -40, 230, 130, 5, 7, 0.8)):
        panel = _torn_sheet(width, height, seed, tone).rotate(turn, Image.BICUBIC, expand=True)
        sheet.alpha_composite(panel, (x, max(0, line + y)))
    for box, x, y, wide in (((258, 88, 350, 345), 146, 30, 0.72), ((680, 95, 842, 345), 540, 26, 0.8), ((360, 60, 430, 170), 420, 34, 1.3)):   # 跟上面破洞同一種布
        flap = frame.crop(box).transpose(Image.FLIP_LEFT_RIGHT)
        sheet.alpha_composite(flap.resize((round(flap.width * wide), round(flap.height * wide))), (x, line + y))
    sheet.alpha_composite(frame.crop((0, 35, 1020, 35 + sheet.height - line)), (0, line))
    sheet.alpha_composite(frame.crop((0, 20, 1020, 35)), (0, line - 15))
    heap = prop("abandoned_factory__fallen_beam_rubble").crop((0, 40, 1024, 252)).resize((450, 130), Image.LANCZOS)   # 碎塊堆在落地的那頭前面，不高過踩的那條線
    tall = Image.new("RGBA", (heap.width, heap.height + 210))
    tall.paste(heap, (0, 210))
    tall, x = levelled(tall, ROOF_FALL), 1020 - heap.width
    at = round(line + heap.width * ROOF_FALL) - tall.height + 4
    over = max(0, line + 14 - at)
    sheet.alpha_composite(tall.crop((0, over, tall.width, tall.height)), (x, at + over))
    return sheet.resize(size, Image.LANCZOS)


CUTTERS = {"gallery": gallery, "boiler_tank": whole("boiler_tank", (67, 158, 1243, 578)), "floor_sweeper": floor_sweeper,
           "cable_tray": cable_tray, "cable_tray_fallen": cable_tray_fallen, "burst_pipe": burst_pipe, "fallen_roof": fallen_roof,
           "cable_reel": lambda size: worn(cut(prop("broadcast_outside__cable_reel"), (-14, 0, 270, 240), size[0] / PX, size[1] / PX)),
           "generator": lambda size: worn(cut(prop("broadcast_roof__generator_unit"), (0, 0, 451, 360), size[0] / PX, size[1] / PX)),
           "glass_walk": glass_walk, "bridge_pier": bridge_pier, "steel_stair": stair_tile(32), "steel_landing": stair_tile(16), "roof_edge": roof_edge, "freezer": freezer, "rice_sacks": rice_sacks, "bike_shed": bike_shed, "wood_floor": wood_floor, "hoist_beam": hoist_beam, "range_hood": range_hood,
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
