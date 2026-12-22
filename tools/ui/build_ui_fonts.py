"""NE-555：把下載回來的開放授權原始字型做成遊戲用的六個字檔。

用法（專案根目錄）：
    python tools/ui/build_ui_fonts.py <原始字型資料夾> [--out <輸出資料夾>]
原始字型資料夾要有 SOURCES 列出的檔案；下載網址與 SHA-256 記在 design/20-campaign-experience/FONT_REFRESH.md。

做的事：只留遊戲用到的字與常用字、改成自己的字族名稱、統一行高（換字不動版面）、
補上原檔缺的常用字與任務符號、標題字改成斜切角並放寬字距、把畫成橫線的點改回點、讀數的數字等寬。
常用字已收錄，平常新增台詞不必重跑；tools/ui/font_coverage.py 列出缺字時才重跑。
"""

import argparse
import subprocess
from pathlib import Path

from fontTools import subset
from fontTools.misc.bezierTools import cubicPointAtT
from fontTools.misc.transform import Offset
from fontTools.pens.filterPen import FilterPen
from fontTools.pens.t2CharStringPen import T2CharStringPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

from sign_dots import draw_with_dots

ROOT = Path(__file__).resolve().parents[2]
FONT_DIR = ROOT / "art/fonts"
LEGACY_FALLBACK = FONT_DIR / "NotoSansTC-Regular-subset.ttf"
TEXT_SUFFIXES = {".gd", ".json", ".tres", ".tscn"}
# 章號、分隔與數字：標題一定會用到，不管目前的文字裡有沒有。
BASE_TEXT = "第章完序終一二三四五六七八九十百零〇・（）()　：:-—0123456789"

# 行高（em）：漢字字型與換字前的內文相同，拉丁字型與換字前的讀數相同，版面不會因為換字移動。
CJK_METRICS = (0.88, 0.12)
LATIN_METRICS = (1.025, 0.275)
TITLE_TRACKING = 0.04  # 標題字原本貼得很緊，小字級會黏在一起
DIGITS = "0123456789"
# 標題字的圓角改成斜切（和介面的斜切角、讀數字型一致）：短弧拉成一條斜邊，長弧分成幾段。
CHAMFER_MAX = 130  # 一條斜邊最長（字型單位，字高 1000）
# 任務與地圖用到、原檔沒有的符號：每個符號是幾個多邊形，畫在 1000 高的字框裡。
SYMBOLS = {
    "✓": (800, [[(110, 380), (185, 455), (320, 320), (615, 670), (690, 605), (325, 175)]]),
    "━": (900, [[(60, 335), (60, 425), (840, 425), (840, 335)]]),
    "┉": (900, [[(x, 335), (x, 425), (x + 130, 425), (x + 130, 335)] for x in (60, 277, 493, 710)]),
}

# 標題字的句號：原字型的圈太小，又放在字框正中，看起來像「・」；改成左下角的切角小環。
FULL_STOP = (70, -60, 200, 48, 56)  # 左、下、邊長、筆畫寬、切角

# 標題字畫得認不出來的字：不收，交給內文字型顯示。
SIGN_UNREADABLE = frozenset(map(ord, "夕"))

SOURCES = {
    "text_tc": "GlowSansTC-Condensed-Book.otf",
    "text_jp": "GlowSansJ-Condensed-Book.otf",
    "sign_tc": "WD-XLLubrifontTC-Regular.otf",
    "sign_jp": "WD-XLLubrifontJPN-Regular.otf",
    "tech_bold": "ChakraPetch-SemiBold.ttf",
    "tech_medium": "ChakraPetch-Medium.ttf",
}
# (來源, 字族, 樣式, 行高, 檔名)
OUTPUTS = (
    ("text_tc", "Nest Egg Text TC", "Regular", CJK_METRICS, "NestEggTextTC-Regular.otf"),
    ("text_jp", "Nest Egg Text JP", "Regular", CJK_METRICS, "NestEggTextJP-Regular.otf"),
    ("sign_tc", "Nest Egg Sign TC", "Regular", CJK_METRICS, "NestEggSignTC-Regular.otf"),
    ("sign_jp", "Nest Egg Sign JP", "Regular", CJK_METRICS, "NestEggSignJP-Regular.otf"),
    ("tech_bold", "Nest Egg Tech", "SemiBold", LATIN_METRICS, "NestEggTech-SemiBold.ttf"),
    ("tech_medium", "Nest Egg Tech", "Medium", LATIN_METRICS, "NestEggTech-Medium.ttf"),
)


def corpus() -> set[int]:
    """遊戲程式與資料裡的所有字，加上舊後備字型的收錄範圍與鍵盤符號。"""
    with TTFont(LEGACY_FALLBACK, lazy=True) as legacy:
        codepoints = set(legacy.getBestCmap())
    codepoints.update(range(0x20, 0x100))
    codepoints.update(map(ord, BASE_TEXT))
    paths = subprocess.check_output(
        ["git", "ls-files", "-z", "autoload", "core", "data", "game", "scenes", "ui"], cwd=ROOT,
    ).decode("utf-8").split("\0")
    for path in map(Path, paths):
        if path.suffix in TEXT_SUFFIXES:
            codepoints.update(map(ord, (ROOT / path).read_text(encoding="utf-8")))
    return codepoints


def common_han(language: str) -> set[int]:
    """標準常用字：繁中是 Big5 第一級 5401 字，日文是 JIS 第一水準 2965 字，日文內文再加第二水準 3390 字。

    新寫的台詞才不會缺字；日文台詞常用到第二水準的字（嗅、茹），所以內文收全。
    """
    codec, leads, trails = {
        "tc": ("big5", range(0xA4, 0xC7), (*range(0x40, 0x7F), *range(0xA1, 0xFF))),
        "jp": ("euc_jp", range(0xB0, 0xD0), range(0xA1, 0xFF)),
        "text_jp": ("euc_jp", range(0xB0, 0xF5), range(0xA1, 0xFF)),
    }[language]
    found = {bytes((lead, trail)).decode(codec, "ignore") for lead in leads for trail in trails}
    return {ord(char) for char in found if len(char) == 1 and is_han(ord(char))}


def is_han(code: int) -> bool:
    return 0x3400 <= code <= 0x9FFF


def set_metrics(font: TTFont, metrics: tuple[float, float]) -> None:
    em = font["head"].unitsPerEm
    ascent, descent = (round(value * em) for value in metrics)
    hhea, os2 = font["hhea"], font["OS/2"]
    hhea.ascent, hhea.descent, hhea.lineGap = ascent, -descent, 0
    os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = ascent, -descent, 0
    os2.usWinAscent, os2.usWinDescent = ascent, descent


def rename(font: TTFont, family: str, style: str) -> None:
    """修改過的字型改用自己的名稱；著作權與授權欄位原樣保留。"""
    postscript = "%s-%s" % (family.replace(" ", ""), style)
    names = {1: family, 2: style, 3: postscript, 4: f"{family} {style}", 6: postscript,
             16: family, 17: style, 25: family.replace(" ", "")}
    for record in font["name"].names:
        if record.nameID in names:
            record.string = names[record.nameID].encode(record.getEncoding())
    if "CFF " in font:
        cff = font["CFF "].cff
        cff.fontNames[0] = postscript
        cff.topDictIndex[0].FullName = f"{family} {style}"
        cff.topDictIndex[0].FamilyName = family


class ChamferPen(FilterPen):
    """把曲線換成直線段；直線原樣保留。"""

    def moveTo(self, point):
        self.current = point
        self._outPen.moveTo(point)

    def lineTo(self, point):
        self.current = point
        self._outPen.lineTo(point)

    def curveTo(self, *points):
        start, (first, second, end) = self.current, points
        length = ((end[0] - start[0]) ** 2 + (end[1] - start[1]) ** 2) ** 0.5
        steps = min(4, 1 + int(length // CHAMFER_MAX))
        for step in range(1, steps + 1):
            self.lineTo(end if step == steps else cubicPointAtT(start, first, second, end, step / steps))


def redraw(font: TTFont, glyph: str, draw, shift: float, advance: int) -> None:
    """用 draw(筆) 重畫 font 既有的字形欄位（CFF）。"""
    top = font["CFF "].cff.topDictIndex[0]
    if hasattr(top, "FDArray"):
        private = top.FDArray[top.FDSelect[font.getGlyphID(glyph)]].Private
    else:
        private = top.Private
    # CFF 的字寬存成與 nominalWidthX 的差。
    pen = T2CharStringPen(advance - private.nominalWidthX, None)
    draw(TransformPen(pen, Offset(shift, 0)))
    top.CharStrings[glyph] = pen.getCharString(private=private, globalSubrs=top.CharStrings.globalSubrs)
    font["hmtx"][glyph] = (advance, font["hmtx"][glyph][1])


def unicode_tables(font: TTFont) -> list:
    return [table for table in font["cmap"].tables if table.isUnicode() and table.format != 14]


def spare_glyphs(font: TTFont, wanted: set[int]):
    """遊戲沒用到的漢字的字形欄位，可以拿來放別的字。"""
    cmap = font.getBestCmap()
    used = {cmap[code] for code in wanted if code in cmap}
    return iter(sorted({cmap[code] for code in cmap if is_han(code)} - used))


def remap(font: TTFont, code: int, glyph: str) -> None:
    for table in unicode_tables(font):
        for old in [key for key, name in table.cmap.items() if name == glyph]:
            del table.cmap[old]
        table.cmap[code] = glyph


def fill_missing(font: TTFont, donor: TTFont, wanted: set[int]) -> str:
    """繁中原檔缺 值、告、清 等常用字；從同一家族的日文版補回來。"""
    cmap, donor_cmap, outlines = font.getBestCmap(), donor.getBestCmap(), donor.getGlyphSet()
    missing = sorted(code for code in wanted if is_han(code) and code not in cmap and code in donor_cmap)
    spare = spare_glyphs(font, wanted)
    for code in missing:
        glyph, source_glyph = next(spare), donor_cmap[code]
        redraw(font, glyph, outlines[source_glyph].draw, 0, donor["hmtx"][source_glyph][0])
        remap(font, code, glyph)
    return "".join(map(chr, missing))


def draw_symbols(font: TTFont, wanted: set[int]) -> None:
    cmap, spare = font.getBestCmap(), spare_glyphs(font, wanted)
    for symbol, (advance, polygons) in SYMBOLS.items():
        if ord(symbol) in cmap:
            continue

        def draw(pen, shapes=polygons) -> None:
            for shape in shapes:
                pen.moveTo(shape[0])
                for point in shape[1:]:
                    pen.lineTo(point)
                pen.closePath()

        glyph = next(spare)
        redraw(font, glyph, draw, 0, advance)
        remap(font, ord(symbol), glyph)


def alias(font: TTFont, code: int, like: int) -> None:
    """讓 code 用 like 的字形。"""
    for table in unicode_tables(font):
        if like in table.cmap:
            table.cmap[code] = table.cmap[like]


def cut_sign_glyphs(font: TTFont, source: Path, tracking: float) -> int:
    """標題字：圓角改斜切，左右各放寬一半的字距，畫成橫線的點改回點；回傳改了幾個字。"""
    extra = round(tracking * font["head"].unitsPerEm)
    with TTFont(source) as original:
        outlines = original.getGlyphSet()
        chars = {glyph: chr(code) for code, glyph in sorted(font.getBestCmap().items(), reverse=True)}
        dotted = []
        for glyph, char in sorted(chars.items()):
            advance = font["hmtx"][glyph][0]
            if not advance:
                continue

            def draw(pen, name=glyph, letter=char) -> None:
                if not is_han(ord(letter)):
                    outlines[name].draw(ChamferPen(pen))
                elif draw_with_dots(letter, outlines[name], ChamferPen(pen)):
                    dotted.append(letter)

            redraw(font, glyph, draw, extra / 2, advance + extra)
    return len(dotted)


def cut_ring(pen, left: float, bottom: float, side: float, stroke: float, cut: float) -> None:
    """切角方環：外框一圈，孔反向畫一圈。"""
    for inset, corner, step in ((0, cut, 1), (stroke, cut * 0.45, -1)):
        low_x, low_y, high_x, high_y = left + inset, bottom + inset, left + side - inset, bottom + side - inset
        points = [(low_x, low_y + corner), (low_x, high_y - corner), (low_x + corner, high_y), (high_x - corner, high_y),
                  (high_x, high_y - corner), (high_x, low_y + corner), (high_x - corner, low_y), (low_x + corner, low_y)][::step]
        pen.moveTo(points[0])
        for point in points[1:]:
            pen.lineTo(point)
        pen.closePath()


def seat_punctuation(font: TTFont, corner_font: TTFont) -> None:
    """標題字的句號、逗號、頓號都放左下；corner_font 是標點本來就在左下的日文版。"""
    cmap, corner_cmap, outlines = font.getBestCmap(), corner_font.getBestCmap(), corner_font.getGlyphSet()
    for mark in "，、":
        glyph = cmap[ord(mark)]
        redraw(font, glyph, outlines[corner_cmap[ord(mark)]].draw, 0, font["hmtx"][glyph][0])
    stop = cmap[ord("。")]
    redraw(font, stop, lambda pen: cut_ring(pen, *FULL_STOP), 0, font["hmtx"][stop][0])


def fix_digit_width(font: TTFont) -> None:
    """數字置中在同一個字寬裡，讀數跳動時不會左右晃（glyf）。"""
    cmap, hmtx, glyf = font.getBestCmap(), font["hmtx"], font["glyf"]
    width = max(hmtx[cmap[ord(digit)]][0] for digit in DIGITS)
    for digit in DIGITS:
        glyph = cmap[ord(digit)]
        advance, bearing = hmtx[glyph]
        shift = (width - advance) // 2
        glyf[glyph].coordinates.translate((shift, 0))
        glyf[glyph].recalcBounds(glyf)
        hmtx[glyph] = (width, bearing + shift)


def export(font: TTFont, destination: Path, codepoints: set[int]) -> None:
    options = subset.Options()
    options.name_IDs = ["*"]
    options.name_legacy = True
    options.name_languages = ["*"]
    # 只留字距與標記定位；其他字形替換會把「6/24」的斜線換成全形。
    options.layout_features = ["kern", "mark", "mkmk"]
    options.drop_tables += ["vhea", "vmtx", "VORG", "DSIG"]
    exporter = subset.Subsetter(options=options)
    exporter.populate(unicodes=codepoints)
    exporter.subset(font)
    font.save(destination)
    print("%s  %d 字  %.2f MB" % (destination.name, len(font.getBestCmap()), destination.stat().st_size / 1048576))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("source_dir", type=Path)
    parser.add_argument("--out", type=Path, default=FONT_DIR)
    config = parser.parse_args()
    paths = {key: config.source_dir / name for key, name in SOURCES.items()}
    absent = [path.name for path in paths.values() if not path.is_file()]
    if absent:
        parser.error("原始字型資料夾 %s 缺少：%s" % (config.source_dir, ", ".join(absent)))
    config.out.mkdir(parents=True, exist_ok=True)
    fonts = {key: TTFont(path, recalcTimestamp=False) for key, path in paths.items()}
    game_text = corpus()
    wanted = {language: game_text | common_han(language) for language in ("tc", "jp")}

    print("繁中內文從日文版補字：" + fill_missing(fonts["text_tc"], fonts["text_jp"], wanted["tc"]))
    for key in ("sign_tc", "sign_jp"):
        print("%s 補回點的字：%d" % (key, cut_sign_glyphs(fonts[key], paths[key], TITLE_TRACKING)))
        alias(fonts[key], 0x301C, 0xFF5E)  # 〜 與 ～ 同形
    for key in ("sign_jp", "sign_tc"):
        seat_punctuation(fonts[key], fonts["sign_jp"])
    for key in ("text_tc", "text_jp"):
        draw_symbols(fonts[key], wanted[key[-2:]])
    for key in ("text_tc", "text_jp", "sign_tc", "sign_jp"):
        alias(fonts[key], 0xFF0F, 0x2F)  # 「12／∞」的全形斜線用半形的，數字才不會被撐開
    for key in ("tech_bold", "tech_medium"):
        fix_digit_width(fonts[key])
    wanted["text_jp"] = game_text | common_han("text_jp")
    for key, family, style, metrics, name in OUTPUTS:
        set_metrics(fonts[key], metrics)
        rename(fonts[key], family, style)
        codepoints = wanted.get(key, wanted.get(key[-2:], game_text))
        export(fonts[key], config.out / name, codepoints - SIGN_UNREADABLE if key.startswith("sign") else codepoints)


if __name__ == "__main__":
    main()
