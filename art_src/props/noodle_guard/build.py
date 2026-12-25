"""後門守衛（NE-682）：從矮桌的圖裡把辣椒瓶切出來拿在手上，桌上原本瓶子那一塊補成空的桌面；
脫了安全帽的頭用押運手的頭；脖子另外一張，掛在身上不跟著頭轉（NE-702），下緣是工作服裡面的立領。
執行：python art_src/props/noodle_guard/build.py"""
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter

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


def neck(skin, line, cloth):
    """脖子與立領；line 是（描邊、陰影、領子的描邊），法線圖用平的。"""
    big = Image.new("RGBA", (HEAD_SIZE[0] * 4, HEAD_SIZE[1] * 4))
    draw = ImageDraw.Draw(big)
    four = lambda points: [(x * 4, y * 4) for x, y in points]
    back, front = [(32, 92), (24, 108), (18, 122), (14, 142), (9, 166), (4, 188)], [(92, 200), (87, 184), (90, 160), (96, 136)]
    draw.polygon(four([*back, *front, (80, 92)]), fill=skin)
    collar = [(1, 172), (14, 170), (46, 180), (78, 192), (97, 190), (100, 214), (-2, 214)]
    if line:
        draw.polygon(four([(58, 114), (96, 136), (90, 160), (87, 184), (92, 200), (65, 192), (61, 166), (56, 146), (55, 130)]), fill=line[1])
        for side in (back, front):
            draw.line(four(side), fill=line[0], width=12, joint="curve")
    draw.polygon(four(collar), fill=cloth)
    if line:
        draw.line(four([(44, 192), (74, 204), (97, 202)]), fill=line[2], width=7, joint="curve")
        draw.line(four([(1, 214), *collar[:5], (100, 214)]), fill=line[0], width=11, joint="curve")
    return big.resize(HEAD_SIZE, Image.LANCZOS)


def head(name):
    """押運手的頭，髮際以下、下顎後面那塊脖子不要。"""
    out = Image.new("RGBA", HEAD_SIZE)
    out.alpha_composite(Image.open(ESCORT / name).convert("RGBA"))
    kept = mask([(0, 0), (153, 0), (153, 215), (104, 215), (100, 163), (82, 157), (75.5, 152.5), (70.5, 142), (64.5, 131), (60.5, 119), (58, 114.5), (52, 114.5), (47, 110.5), (41, 103), (37, 99), (28.5, 108.5), (21, 116.5), (14, 117), (0, 117)], HEAD_SIZE)
    out.putalpha(ImageChops.multiply(out.getchannel("A"), kept))
    return out


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    bottle.resize((50, 128), Image.LANCZOS).save(OUT / "chili.png")
    patch.save(OUT / "table_without_chili.png")
    head("head.png").save(OUT / "bare_head.png")
    head("head_n.png").save(OUT / "bare_head_n.png")
    neck((201, 144, 109, 255), ((20, 14, 12, 255), (150, 92, 62, 255), (52, 58, 70, 255)), (74, 82, 97, 255)).save(OUT / "bare_neck.png")
    neck((128, 128, 255, 255), None, (128, 128, 255, 255)).save(OUT / "bare_neck_n.png")
