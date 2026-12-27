"""把一整張的鐵捲門擺設拆成會動的零件：門框（捲門那塊挖空）、一整片門簾；另外畫一把掛鎖。遊戲裡 ShutDoor 用這幾張。

用法：python tools/assets/shop_shutter.py
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

SCENES = Path(__file__).resolve().parents[2] / "art/environment/scene_props"
SHUTTER = SCENES / "anchor_phone_booth/anchor_phone_booth__shutter_graffiti.png"
HOLE = (90, 62, 353, 379)          # 門簾在擺設圖上的範圍（貼圖點）
LOCK = (198, 352, 242, 379)        # 圖上原本畫死的鎖頭，用旁邊同一段底桿蓋掉
STORE_ROOM = (52, 69, 365, 473)    # 倉間圖裡，門框裡面的範圍


def padlock(path):
    """舊鋼掛鎖：鎖環、鎖身、鑰匙孔；四倍大畫完再縮。"""
    k = 4
    art = Image.new("RGBA", (64 * k, 96 * k), (0, 0, 0, 0))
    draw = ImageDraw.Draw(art)
    ink, steel, lit, dark = (16, 18, 24), (112, 118, 126), (176, 184, 190), (66, 70, 80)
    for width, color in ((17, ink), (10, steel)):
        draw.arc([(32 - 19 - width / 2) * k, (8 - 0) * k, (32 + 19 + width / 2) * k, (62 + width) * k], 180, 360, color, width * k)
    for x in (13, 51):
        draw.rectangle([(x - 8.5) * k, 36 * k, (x + 8.5) * k, 52 * k], ink)
        draw.rectangle([(x - 5) * k, 36 * k, (x + 5) * k, 52 * k], steel)
    draw.arc([10 * k, 11 * k, 54 * k, 64 * k], 190, 262, lit, 3 * k)
    draw.rounded_rectangle([3 * k, 43 * k, 61 * k, 94 * k], 8 * k, ink)
    draw.rounded_rectangle([6 * k, 46 * k, 58 * k, 91 * k], 6 * k, steel)
    draw.polygon([(44 * k, 46 * k), (58 * k, 50 * k), (58 * k, 88 * k), (54 * k, 91 * k), (38 * k, 91 * k)], dark)
    draw.line([(9 * k, 49 * k), (42 * k, 49 * k)], lit, 3 * k)
    for x, y, r in ((14, 80, 6), (21, 85, 5), (12, 72, 3), (48, 56, 4)):   # 鏽
        draw.ellipse([(x - r) * k, (y - r * 0.8) * k, (x + r) * k, (y + r * 0.8) * k], (112, 62, 38))
    draw.ellipse([26 * k, 59 * k, 38 * k, 71 * k], ink)
    draw.polygon([(30 * k, 68 * k), (34 * k, 68 * k), (37 * k, 82 * k), (27 * k, 82 * k)], ink)
    art.resize((64, 96), Image.LANCZOS).save(path, optimize=True)


def pull_handle(curtain, x, y):
    """往上抬的把手：兩個螺絲座夾一根彎鐵條。"""
    draw = ImageDraw.Draw(curtain)
    draw.rounded_rectangle([x - 23, y - 3, x + 23, y + 8], 5, (12, 13, 20, 200))
    for side in (-19, 19):
        draw.rounded_rectangle([x + side - 6, y - 8, x + side + 6, y + 5], 3, (70, 74, 88), (14, 15, 22))
    draw.rounded_rectangle([x - 20, y - 4, x + 20, y + 3], 3, (128, 134, 146), (14, 15, 22))
    draw.line([(x - 16, y - 2), (x + 16, y - 2)], (186, 192, 200), 1)


def split(suffix):
    image = Image.open(SHUTTER.with_name(SHUTTER.stem + suffix + ".png")).convert("RGBA")
    width = LOCK[2] - LOCK[0]
    image.paste(image.crop((LOCK[0] - width - 8, LOCK[1], LOCK[0] - 8, LOCK[3])), LOCK[:2])
    curtain = image.crop(HOLE)
    if not suffix:
        pull_handle(curtain, 272 - HOLE[0], 329 - HOLE[1])
    curtain.save(SHUTTER.with_name(f"anchor_phone_booth__shutter_curtain{suffix}.png"), optimize=True)
    if suffix == "_n":
        image.save(SHUTTER.with_name("anchor_phone_booth__shutter_frame_n.png"), optimize=True)
        return
    # 門洞：上緣捲箱往下、兩側軌道往裡各一道陰影，簾子看起來是從後面下來的
    shade = Image.new("RGBA", image.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(shade)
    x0, y0, x1, y1 = HOLE
    draw.rectangle([x0, y0, x1, y0 + 10], (6, 7, 12, 200))
    draw.rectangle([x0, y0, x0 + 4, y1], (6, 7, 12, 150))
    draw.rectangle([x1 - 5, y0, x1, y1], (6, 7, 12, 150))
    shade = shade.filter(ImageFilter.GaussianBlur(3))
    image.paste((0, 0, 0, 0), HOLE)
    image.paste(shade.crop(HOLE), HOLE[:2])
    image.save(SHUTTER.with_name("anchor_phone_booth__shutter_frame.png"), optimize=True)


if __name__ == "__main__":
    split("")
    split("_n")
    room = SCENES / "door_parts/door_parts__store_view.png"
    whole = Image.open(room)
    if whole.width > 400:
        whole.crop(STORE_ROOM).save(room, optimize=True)
        room.with_name("door_parts__store_view_n.png").unlink(missing_ok=True)   # 自己帶光，不用法線
    padlock(SCENES / "door_parts/door_parts__padlock.png")
    size = Image.open(SHUTTER).size
    print("opening", [round(v / size[i % 2], 4) for i, v in enumerate(HOLE)])
