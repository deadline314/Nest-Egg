"""Draw the plaza broadcast board and the public sheet of scene 6.07 (NE-568).

Codes, numbers and marks only; every word on the board (title, column names, totals) is written by the game in the
player's language (tools/story/ch6_broadcast_result.py). The three pages are the ledger's batch 17
(build_ch4_ledger_insert.py), five rows each: a ticked box is a field that was read out, an empty one is a field
its owner has not agreed to make public. A page that did not go on air is never drawn.

Outputs
- close-ups (1280x720): the board with 0-3 pages lit; the pinned sheet with the column guide and the aired pages
- level overlays (harbor_plaza scene pack): dark panes, page 1 and pages 2-3 for the plaza screen; the column guide and the
  same pages for the wooden notice board. They cover the made-up writing in the two existing textures.

Usage: python tools/assets/build_ch6_broadcast_insert.py
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

import insert_paper
import texture_import

ROOT = Path(__file__).resolve().parents[2]
sys.path.append(str(ROOT / "tools/story"))
import ch6_broadcast_pages as layout  # noqa: E402
from ch6_broadcast_pages import ALL, FEE, PAGES, PAID, ROWS  # noqa: E402

OUT = ROOT / "art/environment/scene_props/ch6_broadcast"
PACK = ROOT / "art/environment/scene_props/harbor_plaza"
FONT = ROOT / "assets_src/fonts/IBMPlexMono-Medium.ttf"
W, H = insert_paper.W, insert_paper.H

PANE = (3, 8, 20)
EDGE = (46, 66, 92)
BAR = (8, 40, 92)
LIT = (190, 232, 255)
# 現有廣場大螢幕的面板（harbor_plaza__plaza_screen.png 698×504 裡的位置）；面板整面蓋住原圖，三頁等寬
SCREEN_PANEL = (85, 43, 608, 380)


def _font(size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONT), size)


def _mark(draw: ImageDraw.ImageDraw, x: float, y: float, size: float, public: bool, ink, line: int) -> None:
    """One field: a ticked box is public, an empty box is not. The same on the screen and on paper; a solid bar
    on white paper would read as blacked out, the opposite of what it means."""
    draw.rectangle((x, y - size / 2, x + size, y + size / 2), outline=tuple(round(c * 0.6) for c in ink) if sum(ink) > 380 else ink, width=line)
    if public:
        draw.line(((x + size * 0.16, y - size * 0.06), (x + size * 0.44, y + size * 0.26), (x + size * 1.04, y - size * 0.62)),
                  fill=ink, width=max(2, round(size * 0.24)), joint="curve")


def _marks(draw: ImageDraw.ImageDraw, x: float, y: float, step: float, size: float, fields, ink, line: int) -> None:
    for column, public in enumerate(fields):
        _mark(draw, x + column * step, y, size, public, ink, line)


def draw_page(draw: ImageDraw.ImageDraw, box, page: int, ink=LIT, heads: str = "numbers") -> None:
    """一頁五筆：編號和三格。heads：numbers＝①②③ 欄頭（公共稿，對照表就在旁邊）、names＝留給遊戲寫欄名（廣播牌近景）、none＝沒有欄頭。"""
    left, top, right, bottom = box
    width = right - left
    size = max(9, round(width * 0.105))
    rows_top = top + (bottom - top) * {"numbers": 0.2, "names": 0.15, "none": 0.08}[heads]
    row_step = (bottom - rows_top) / ROWS
    at, step = (layout.MARK_X, layout.MARK_STEP) if heads == "names" else (0.46, 0.18)
    marks_x, step, mark = left + width * at, width * step, width * layout.MARK_SIZE
    if heads == "numbers":
        for column in range(3):
            cx, cy, r = marks_x + column * step + mark / 2, top + (rows_top - top) * 0.52, width * 0.055
            draw.ellipse((cx - r, cy - r, cx + r, cy + r), outline=ink, width=2)
            draw.text((cx, cy), str(column + 1), font=_font(round(r * 1.35)), fill=ink, anchor="mm")
    if heads != "none":
        draw.line((left + width * 0.07, rows_top, right - width * (0.02 if heads == "names" else 0.07), rows_top), fill=tuple(c // 2 for c in ink), width=2)
    for row, fields in enumerate(PAGES[page]):
        y = rows_top + row_step * (row + 0.5)
        draw.text((left + width * 0.08, y), f"17-{page * ROWS + row + 1:02d}", font=_font(size), fill=ink, anchor="lm")
        _marks(draw, marks_x, y, step, mark, fields, ink, max(1, round(width / 160)))


def board(lit: int) -> Image.Image:
    """廣播牌近景：標題列、三格面板（只亮播出去的前 lit 頁）、底下寫總數的一條。"""
    image = Image.new("RGB", (W, H), (9, 11, 18))
    draw = ImageDraw.Draw(image)
    for y, tone in ((0, 30), (4, 17), (24, 12), (H - 40, 20), (H - 36, 12)):   # 牌框的鋼樑
        draw.rectangle((0, y, W, y + 40), fill=(tone, tone + 3, tone + 10))
    frame = layout.BOARD
    draw.rectangle((frame[0] - 8, frame[1] - 8, frame[2] + 8, frame[3] + 8), fill=(24, 30, 44))
    draw.rectangle(frame, fill=PANE)
    glow = Image.new("RGB", (W, H), (0, 0, 0))
    glow_draw = ImageDraw.Draw(glow)
    for i in range(lit):
        left, right = layout.pane(i)
        glow_draw.rectangle((left + 3, layout.TITLE_BOTTOM + 2, right - 3, layout.BAR_TOP - 4), fill=(7, 22, 40))
        draw_page(glow_draw, layout.page_box(i), i, heads="names")
    glow_draw.rectangle((frame[0], layout.BAR_TOP, frame[2], frame[3]), fill=BAR)
    image = ImageChops.add(image, glow)
    image = ImageChops.add(image, glow.filter(ImageFilter.GaussianBlur(9)).point(lambda v: v * 2 // 5))
    draw = ImageDraw.Draw(image)
    for i in (1, 2):
        x = layout.pane(i)[0]
        draw.line((x, layout.TITLE_BOTTOM, x, layout.BAR_TOP - 2), fill=EDGE, width=4)
    draw.line((frame[0], layout.TITLE_BOTTOM, frame[2], layout.TITLE_BOTTOM), fill=EDGE, width=4)
    lines = Image.new("L", (W, H), 255)   # LED 的橫向網格，很淡
    line_draw = ImageDraw.Draw(lines)
    for y in range(frame[1], frame[3], 4):
        line_draw.line((frame[0], y, frame[2], y), fill=214)
    return Image.composite(image, Image.new("RGB", (W, H), (0, 0, 0)), lines)


INK = (44, 42, 52)
PAPER = (222, 214, 190)


def _icon(draw: ImageDraw.ImageDraw, column: int, cx: float, cy: float, r: float) -> None:
    """欄位畫成圖：① 一個人、② 錢、③ 一個人替另一個人付。"""
    def person(x, y, s):
        draw.ellipse((x - s * 0.34, y - s, x + s * 0.34, y - s * 0.32), fill=INK)
        draw.pieslice((x - s * 0.62, y - s * 0.2, x + s * 0.62, y + s * 1.5), 180, 360, fill=INK)
    def coin(x, y, s):
        draw.ellipse((x - s, y - s, x + s, y + s), outline=INK, width=4)
        draw.text((x, y), "¥", font=_font(round(s * 1.3)), fill=INK, anchor="mm")
    if column == 0:
        person(cx, cy, r)
    elif column == 1:
        coin(cx, cy, r * 0.8)
    else:
        person(cx - r * 0.95, cy, r * 0.8)
        draw.line((cx - r * 0.2, cy, cx + r * 0.3, cy), fill=INK, width=4)
        draw.polygon(((cx + r * 0.52, cy), (cx + r * 0.24, cy - 9), (cx + r * 0.24, cy + 9)), fill=INK)
        coin(cx + r * 1.1, cy, r * 0.5)


def _pin(image: Image.Image, sheet: Image.Image, at: tuple[int, int], angle: float) -> None:
    turned = sheet.convert("RGBA").rotate(angle, expand=True, resample=Image.BICUBIC)
    shadow = Image.new("L", (W, H), 0)
    shadow.paste(turned.getchannel("A").point(lambda v: v * 130 // 255), (at[0] + 7, at[1] + 9))
    image.paste((4, 8, 8), mask=shadow.filter(ImageFilter.GaussianBlur(8)))
    image.paste(turned, at, turned)
    draw = ImageDraw.Draw(image)
    cx = at[0] + turned.width // 2
    draw.ellipse((cx - 9, at[1] + 10, cx + 9, at[1] + 28), fill=(150, 44, 40))
    draw.ellipse((cx - 5, at[1] + 12, cx + 1, at[1] + 18), fill=(214, 120, 110))


def _guide() -> Image.Image:
    sheet = Image.new("RGB", (430, 420), PAPER)
    draw = ImageDraw.Draw(sheet)
    for column in range(3):
        cx = 78 + column * 134
        draw.ellipse((cx - 23, 42, cx + 23, 88), outline=INK, width=4)
        draw.text((cx, 65), str(column + 1), font=_font(30), fill=INK, anchor="mm")
        _icon(draw, column, cx, 142, 34)
    draw.line((20, 198, 410, 198), fill=INK, width=4)
    for row, fields in enumerate((ALL, PAID, FEE)):
        y = 240 + row * 58
        for column, public in enumerate(fields):
            cx = 78 + column * 134
            _mark(draw, cx - 18, y, 36, public, INK, 3)
        draw.line((20, y + 29, 410, y + 29), fill=(178, 170, 146), width=2)
    return sheet


def _page_sheet(page: int, size: tuple[int, int]) -> Image.Image:
    sheet = Image.new("RGB", size, PAPER)
    draw_page(ImageDraw.Draw(sheet), (14, 34, size[0] - 14, size[1] - 14), page, ink=INK)
    return sheet


def public_sheet(aired: int) -> Image.Image:
    """釘在公告欄上的公共稿：左邊是欄位對照，右邊只釘播出去的頁。"""
    image = Image.new("RGB", (W, H), (30, 50, 48))
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, 0, W, 26), fill=(52, 32, 22))
    draw.rectangle((0, H - 60, W, H), fill=(52, 32, 22))
    _pin(image, _guide(), (30, 44), 0.6)
    size = (246, 330)
    spots = {1: (((330, 400), (560, 52), -1.0),),
             3: ((size, (478, 50), -1.2), (size, (736, 66), 0.9), (size, (996, 48), -0.7))}
    for page, (size, at, angle) in enumerate(spots.get(aired, ())):
        _pin(image, _page_sheet(page, size), at, angle)
    image = Image.composite(image, Image.new("RGB", (W, H), (0, 0, 0)), insert_paper.paper_grain(68))
    return insert_paper.lamp(image, center=(420, -80), color=(226, 232, 238), ambient=(96, 100, 128), floor=165)


# 木製公告欄的板面（harbor_plaza__notice_board_plaza.png 262×336 裡的位置）；原本貼的紙整面換成公共稿
NOTICE_PANEL = (26, 47, 240, 200)
NOTICE_SCALE = 2


def notice_overlays() -> dict[str, Image.Image]:
    """疊在現有木製公告欄上：整面板子與欄位對照、第一頁、第二三頁（同一個範圍，各自透明）。"""
    size = tuple((NOTICE_PANEL[i + 2] - NOTICE_PANEL[i]) * NOTICE_SCALE for i in (0, 1))
    felt = Image.new("RGB", size, (47, 62, 54))
    ImageDraw.Draw(felt).rectangle((0, 0, size[0], 20), fill=(28, 42, 44))   # 屋簷的影子
    base = Image.composite(felt, Image.new("RGB", size, (0, 0, 0)), insert_paper.paper_grain(68).resize(size)).convert("RGBA")

    def pin(image: Image.Image, sheet: Image.Image, at: tuple[int, int], angle: float) -> None:
        turned = sheet.convert("RGBA").rotate(angle, expand=True, resample=Image.BICUBIC)
        shade = Image.new("RGBA", turned.size, (12, 18, 18, 255))
        image.paste(shade, (at[0] + 3, at[1] + 4), turned)
        image.paste(turned, at, turned)
        cx = at[0] + turned.width // 2
        ImageDraw.Draw(image).ellipse((cx - 5, at[1] + 3, cx + 5, at[1] + 13), fill=(150, 44, 40, 255))

    guide = _guide().resize((190, 186), Image.LANCZOS)
    pin(base, guide, (10, 50), 1.0)
    out = {"notice_sheet": base, "notice_page_1": Image.new("RGBA", size), "notice_pages_2_3": Image.new("RGBA", size)}
    for page, (name, at, angle) in enumerate((("notice_page_1", (208, 34), -1.5), ("notice_pages_2_3", (316, 44), 1.2),
                                              ("notice_pages_2_3", (262, 164), -0.8))):
        pin(out[name], _page_sheet(page, (204, 260)).resize((98, 124), Image.LANCZOS), at, angle)
    return out


def level_overlays() -> dict[str, Image.Image]:
    """疊在現有廣場大螢幕上的面板：熄著的三格、第一頁、第二三頁（合起來是原圖面板的大小）。"""
    left, top, right, bottom = SCREEN_PANEL
    size = (right - left, bottom - top)
    edges = [round(size[0] * i / 3) for i in range(4)]
    dark = Image.new("RGB", size, PANE)
    for x in edges[1:3]:
        ImageDraw.Draw(dark).line((x, 0, x, size[1]), fill=EDGE, width=3)
    out = {"screen_panes": dark}
    for name, pages in (("screen_page_1", (0,)), ("screen_pages_2_3", (1, 2))):
        box = (edges[pages[0]], edges[pages[-1] + 1])
        image = Image.new("RGB", (box[1] - box[0], size[1]), (7, 22, 40))
        draw = ImageDraw.Draw(image)
        for page in pages:
            draw_page(draw, (edges[page] - box[0] + 6, 6, edges[page + 1] - box[0] - 6, size[1] - 6), page, heads="none")
            if page:
                draw.line((edges[page] - box[0], 0, edges[page] - box[0], size[1]), fill=EDGE, width=3)
        out[name] = image
    return out


def main() -> int:
    if not FONT.exists():
        print(f"missing font {FONT.relative_to(ROOT).as_posix()}", file=sys.stderr)
        return 1
    OUT.mkdir(parents=True, exist_ok=True)
    for lit in range(4):
        board(lit).save(OUT / f"ch6_broadcast__board_{lit}.png")
    for aired in (0, 1, 3):
        public_sheet(aired).save(OUT / f"ch6_broadcast__sheet_{aired}.png")
    for name, image in notice_overlays().items():
        image.save(PACK / f"harbor_plaza__{name}.png")
        Image.new("RGB", image.size, (128, 128, 255)).save(PACK / f"harbor_plaza__{name}_n.png")
    for name, image in level_overlays().items():
        image.save(PACK / f"harbor_plaza__{name}.png")
        Image.new("RGB", image.size, (128, 128, 255)).save(PACK / f"harbor_plaza__{name}_n.png")   # 平的玻璃面
        if name != "screen_panes":   # 發光層：只有字和格子
            image.point(lambda v: 0 if v < 60 else v).save(PACK / f"harbor_plaza__{name}_glow.png")
    print(f"wrote {OUT.relative_to(ROOT).as_posix()} and {PACK.relative_to(ROOT).as_posix()}/harbor_plaza__screen_*")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
