"""後門守衛（NE-682）：從矮桌的圖裡把辣椒瓶切出來拿在手上，桌上原本瓶子那一塊補成空的桌面；
脫了安全帽的頭用押運手的頭，往下補一截脖子（原圖的脖子畫在身體上）。
執行：python art_src/props/noodle_guard/build.py"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[3]
TABLE = ROOT / "art/environment/scene_props/dawn_noodle_stall/dawn_noodle_stall__noodle_bowls_table.png"
OUT = ROOT / "art/props/noodle_guard"
AT, SIZE = (560, 56), (140, 264)          # 桌面那一塊在原圖的位置，patch 直接貼回去
TABLE_BACK = 267                          # 桌面後緣的高度：以上是空氣，以下是桌面
BOTTLE = [(596, 64), (653, 64), (657, 70), (657, 100), (651, 107), (651, 140), (655, 152), (666, 172), (670, 188), (669, 270), (666, 300),
          (658, 309), (620, 312), (590, 306), (582, 296), (581, 210), (578, 190), (582, 172), (593, 152), (598, 140), (598, 107), (593, 100), (592, 70)]
BOWL = [(520, 190), (556, 200), (579, 207), (595, 220), (602, 231), (600, 243), (589, 257), (582, 271), (570, 290), (552, 312), (545, 322), (520, 322)]


def mask(points, size):
    big = Image.new("L", (size[0] * 4, size[1] * 4))
    ImageDraw.Draw(big).polygon([(x * 4, y * 4) for x, y in points], fill=255)
    return big.resize(size, Image.LANCZOS)


table = Image.open(TABLE).convert("RGBA")
bowl, whole = mask(BOWL, table.size), mask(BOTTLE, table.size)
bottle = Image.new("RGBA", table.size)
bottle.paste(table, (0, 0), whole)
# 被碗擋住的左下角：把右邊鏡射過來。
middle = 624
flipped = bottle.crop((middle, 0, middle * 2 - 560, table.height)).transpose(Image.FLIP_LEFT_RIGHT)
covered = Image.composite(bowl.filter(ImageFilter.MaxFilter(9)), Image.new("L", table.size), whole).crop((560, 0, middle, table.height)).point(lambda v: 255 if v > 8 else 0)
bottle.paste(flipped, (560, 0), covered)
bottle = bottle.crop((574, 60, 674, 316))

clean = table.copy()
pixels, keep = clean.load(), bowl.load()
for y in range(AT[1], AT[1] + SIZE[1]):
    for x in range(570, 696):
        if keep[x, y] > 127 or (y < 200 and x < 576):
            continue
        pixels[x, y] = (0, 0, 0, 0) if y < TABLE_BACK else table.getpixel((700 + (x - 570) % 50, y))
patch = clean.crop((*AT, AT[0] + SIZE[0], AT[1] + SIZE[1]))

ESCORT = ROOT / "art/characters/ch2_escort/parts"
HEAD_SIZE = (153, 215)


def head(name, skin, line):
    """頭的下緣接一截脖子；skin、line 是脖子與描邊的顏色（法線圖用平的）。"""
    big = Image.new("RGBA", (HEAD_SIZE[0] * 4, HEAD_SIZE[1] * 4))
    draw = ImageDraw.Draw(big)
    neck = [(12, 100), (14, 132), (8, 160), (6, 212), (84, 212), (82, 168), (92, 140), (90, 100)]
    draw.polygon([(x * 4, y * 4) for x, y in neck], fill=skin)
    if line:
        shade = [(40, 150), (92, 138), (82, 168), (84, 212), (60, 212), (58, 172)]
        draw.polygon([(x * 4, y * 4) for x, y in shade], fill=line[1])
        for side in (neck[:4], neck[4:]):
            draw.line([(x * 4, y * 4) for x, y in side], fill=line[0], width=12, joint="curve")
    out = big.resize(HEAD_SIZE, Image.LANCZOS)
    out.alpha_composite(Image.open(ESCORT / name).convert("RGBA"))
    return out


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    bottle.resize((50, 128), Image.LANCZOS).save(OUT / "chili.png")
    patch.save(OUT / "table_without_chili.png")
    head("head.png", (202, 138, 100, 255), ((20, 14, 12, 255), (150, 92, 62, 255))).save(OUT / "bare_head.png")
    head("head_n.png", (128, 128, 255, 255), None).save(OUT / "bare_head_n.png")
