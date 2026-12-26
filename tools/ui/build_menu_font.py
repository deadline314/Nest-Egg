"""主選單選項的字（NE-674）：把 Noto Sans TC 最粗的字重壓窄、削角、邊緣弄得不齊，和手繪的標題同一種刀法。

用法（專案根目錄）：python tools/ui/build_menu_font.py [--source <NotoSansTC-VF.ttf>] [--check <預覽圖>]
來源是 Windows 內附的 NotoSansTC-VF.ttf（SIL OFL 1.1，授權全文在 art/fonts/OFL-NotoSansTC.txt）；只留主選單用到的字，改名 Nest Egg Menu。
選單多了新的字要重跑；沒跑時缺的字會用內文字型顯示。
"""

import argparse
import math
import re
from pathlib import Path

import numpy as np
from fontTools import subset
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "art/fonts/NestEggMenu-Black.ttf"
MENU = ROOT / "ui/main_menu.gd"
WIDTH = 0.86        # 橫向壓窄多少
CUT = (16, 30)      # 削掉的角多大（字框 1000）
ROUGH = 3.2         # 邊緣起伏
STEP = 62           # 長邊每隔多少加一個點


# 來源只有正體字形，日文的「図」照同樣粗細自己畫（字框 1000，y 往上；每一筆順時針）。
DRAWN = {"図": [
    [(78, 838), (922, 838), (922, 738), (78, 738)], [(78, 30), (922, 30), (922, -72), (78, -72)],
    [(78, 838), (186, 838), (186, -84), (78, -84)], [(814, 838), (922, 838), (922, -84), (814, -84)],
    [(262, 640), (346, 676), (398, 552), (312, 516)], [(424, 664), (510, 692), (552, 566), (464, 538)],
    [(652, 690), (756, 668), (690, 480), (572, 306), (430, 176), (292, 92), (224, 172), (360, 254), (490, 370), (590, 522)],
    [(282, 424), (352, 498), (556, 352), (776, 176), (702, 88), (490, 268)],
]}


def menu_text() -> str:
    source = MENU.read_text(encoding="utf-8")
    copy = source[source.index("const COPY"):source.index("}", source.index("const COPY"))]
    keys = ("resume", "start", "codex", "settings", "quit")
    words = "".join("".join(re.findall(r'"([^"]*)"', line.split(":", 1)[1])) for line in copy.splitlines() if re.match(r'\s*"(%s)":' % "|".join(keys), line))
    return "".join(sorted(set(words) | set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz 0123456789・ー")))


def flatten(glyph_set, name):
    pen = DecomposingRecordingPen(glyph_set)
    glyph_set[name].draw(pen)
    contours, now = [], []
    for command, points in pen.value:
        if command == "moveTo":
            now = [points[0]]
        elif command == "lineTo":
            now.append(points[0])
        elif command == "qCurveTo":
            start = now[-1]
            offs = list(points[:-1])
            for i, control in enumerate(offs):
                end = points[-1] if i == len(offs) - 1 else tuple((np.array(control) + np.array(offs[i + 1])) / 2)
                for t in (0.25, 0.5, 0.75, 1.0):
                    now.append(tuple((1 - t) ** 2 * np.array(start) + 2 * t * (1 - t) * np.array(control) + t * t * np.array(end)))
                start = end
        elif command in ("closePath", "endPath"):
            if len(now) > 2:
                contours.append([np.array(p, float) for p in now])
    return contours


def carve(points, rng):
    """直角削掉一小塊（外角才削），長邊加點再微微推開。"""
    points = [p for i, p in enumerate(points) if np.hypot(*(p - points[i - 1])) > 0.5]
    n, out = len(points), []
    for i in range(n):
        a, p, b = points[i - 1], points[i], points[(i + 1) % n]
        u, v = a - p, b - p
        lu, lv = np.hypot(*u), np.hypot(*v)
        turn = (p - a)[0] * (b - p)[1] - (p - a)[1] * (b - p)[0]
        corner = abs(np.dot(u, v) / (lu * lv)) < 0.5
        if corner and turn < 0 and min(lu, lv) > 44 and rng.random() < 0.8:   # TrueType 外框順時針，外角是右轉
            cut = min(rng.uniform(*CUT), min(lu, lv) * 0.42)
            out += [p + u / lu * cut, p + v / lv * cut * rng.uniform(0.6, 1.2)]
        else:
            out.append(p)
    dense = []
    for i, p in enumerate(out):
        q = out[(i + 1) % len(out)]
        length = np.hypot(*(q - p))
        dense.append(p)
        count = int(length // STEP)
        normal = np.array([(q - p)[1], -(q - p)[0]]) / max(length, 1e-6)
        for k in range(1, count + 1):
            dense.append(p + (q - p) * (k / (count + 1)) + normal * rng.normal(0, ROUGH))
    return dense


def build(source: Path) -> TTFont:
    font = TTFont(source)
    options = subset.Options()
    options.layout_features = []
    options.name_IDs = ["*"]
    options.notdef_outline = True
    picker = subset.Subsetter(options)
    picker.populate(text=menu_text())
    picker.subset(font)
    font = instancer.instantiateVariableFont(font, {"wght": 900})
    for tag in ("STAT", "HVAR", "MVAR", "gasp", "fpgm", "prep", "cvt ", "vhea", "vmtx", "BASE", "GPOS", "GSUB", "GDEF"):
        if tag in font:
            del font[tag]
    for letter, strokes in DRAWN.items():
        name = "uni%04X" % ord(letter)
        pen = TTGlyphPen(None)
        for stroke in strokes:
            pen.moveTo(stroke[0])
            for point in stroke[1:]:
                pen.lineTo(point)
            pen.closePath()
        font.setGlyphOrder(font.getGlyphOrder() + ([] if name in font.getGlyphOrder() else [name]))
        font["glyf"][name] = pen.glyph()
        font["hmtx"].metrics[name] = (1000, 0)
        for table in font["cmap"].tables:
            if table.isUnicode():
                table.cmap[ord(letter)] = name
    glyphs, metrics = font.getGlyphSet(), font["hmtx"].metrics
    made = {}
    for index, name in enumerate(font.getGlyphOrder()):
        rng = np.random.default_rng(674 + index)
        pen = TTGlyphPen(None)
        for contour in flatten(glyphs, name):
            contour = [np.array([p[0] * WIDTH, p[1]]) for p in contour]
            shape = [tuple(int(round(c)) for c in p) for p in carve(contour, rng)]
            pen.moveTo(shape[0])
            for p in shape[1:]:
                pen.lineTo(p)
            pen.closePath()
        made[name] = pen.glyph()
    for name, glyph in made.items():
        font["glyf"][name] = glyph
        glyph.recalcBounds(font["glyf"])
        metrics[name] = (int(math.ceil(metrics[name][0] * WIDTH)), getattr(glyph, "xMin", 0))
    for record in list(font["name"].names):
        text = {1: "Nest Egg Menu", 2: "Regular", 3: "NestEggMenu-Black;674", 4: "Nest Egg Menu Black", 6: "NestEggMenu-Black", 16: "Nest Egg Menu", 17: "Black"}.get(record.nameID)
        if text:
            record.string = text
        elif record.nameID not in (0, 13, 14):
            font["name"].removeNames(nameID=record.nameID)
    return font


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--source", type=Path, default=Path("C:/Windows/Fonts/NotoSansTC-VF.ttf"))
    parser.add_argument("--check", type=Path)
    args = parser.parse_args()
    build(args.source).save(OUT)
    print(OUT.stat().st_size, "bytes")
    if args.check:
        from PIL import Image, ImageDraw, ImageFont
        shot = Image.open(args.check.parent / "well.png").convert("RGB").resize((1920, 1080))
        title = Image.open(args.check.parent / "title.png").convert("RGBA")
        title = title.resize((720, round(582 * 720 / 1086)))
        shot.paste(title, (100, 60), title)
        draw = ImageDraw.Draw(shot)
        for column, words in enumerate([["繼續", "新遊戲", "圖鑑", "設定", "離開"], ["つづきから", "最初から", "図鑑", "設定", "終了"], ["Continue", "New game", "Codex", "Settings", "Quit"]]):
            for row, word in enumerate(words):
                draw.text((150 + column * 330, 440 + row * 78), word, font=ImageFont.truetype(str(OUT), 62 if row == 0 else 50), fill=(238, 232, 212) if row == 0 else (150, 158, 156))
        shot.crop((0, 0, 1300, 900)).save(args.check)


if __name__ == "__main__":
    main()
