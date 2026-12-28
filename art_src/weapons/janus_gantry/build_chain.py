"""守門人拉橫桿的鏈條（NE-692）：橫桿那頭往上繞過頂梁下的滑輪，另一頭吊著配重。還有他手邊的拉桿。輪子也從門架圖裁一顆出來轉。
鋼材都取自旁邊的 gantry_source.png，顏色和筆觸才會一樣。圖的密度：8 像素＝1 世界像素。
用法：python art_src/weapons/janus_gantry/build_chain.py"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).parent
ART = HERE.parents[2] / "art/weapons/janus_gantry"
INK = (17, 18, 21, 255)
WHEELS = [102.5, 207.5, 398.0, 503.0]  # 四顆輪子在門架圖上的圓心
WHEEL_Y, WHEEL_R = 886.5, 38
SCALE = 4
LINK = 26  # 一節鏈條的間距；兩節一循環，程式用同一個數字捲動（JanusGantry.CHAIN_LOOP）
CHAIN = (22, 640)


def steel(length: int, thick: int, offset: int) -> Image.Image:
    """門架頂梁底下那條鋼，裁一段當材料。"""
    strip = Image.open(HERE / "gantry_source.png").convert("RGBA").crop((30 + offset, 76, 30 + offset + length, 100))
    return strip.resize((length, thick), Image.LANCZOS)


def boxed(part: Image.Image, light: int = 70) -> Image.Image:
    """外面一圈黑線，上緣一條亮邊。"""
    d = ImageDraw.Draw(part)
    w, h = part.size
    d.line((3, 4, w - 4, 4), fill=(150, 146, 138, 255), width=2)
    d.rectangle((0, 0, w - 1, h - 1), outline=INK, width=3)
    return part


def bolt(d: ImageDraw.ImageDraw, x: float, y: float, r: int = 6) -> None:
    d.ellipse((x - r, y - r, x + r, y + r), fill=(126, 124, 118, 255), outline=INK, width=2)
    d.line((x - r + 3, y + 1, x + r - 3, y - 1), fill=(48, 49, 52, 255), width=2)


def chain() -> Image.Image:
    """一長條鏈條：正面的一節是扁環、側面的一節是一根，一節扣著一節。"""
    w, h = CHAIN[0] * SCALE, (CHAIN[1] + LINK * 2) * SCALE
    im = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(im)
    s = SCALE
    for i in range(-1, h // (LINK * s) + 2):
        y = i * LINK * s
        if i % 2:  # 側面
            d.rounded_rectangle((w / 2 - 4 * s, y - 6 * s, w / 2 + 4 * s, y + (LINK + 6) * s), 4 * s, fill=(92, 92, 92, 255), outline=INK, width=2 * s)
            d.line((w / 2 - 1 * s, y + 1 * s, w / 2 - 1 * s, y + (LINK - 2) * s), fill=(150, 146, 138, 255), width=s)
    for i in range(-1, h // (LINK * s) + 2):
        y = i * LINK * s
        if i % 2 == 0:  # 正面的環，蓋在側面那節上
            box = (1 * s, y - 5 * s, w - 1 * s, y + (LINK + 5) * s)
            d.rounded_rectangle(box, 9 * s, outline=INK, width=8 * s)
            inner = (box[0] + 2 * s, box[1] + 2 * s, box[2] - 2 * s, box[3] - 2 * s)
            d.rounded_rectangle(inner, 8 * s, outline=(112, 110, 106, 255), width=4 * s)
            d.arc((inner[0], inner[1], inner[2], inner[1] + 14 * s), 180, 300, fill=(168, 163, 152, 255), width=2 * s)
            d.line((inner[2] - 2 * s, y + 4 * s, inner[2] - 2 * s, y + (LINK - 6) * s), fill=(110, 78, 56, 255), width=s)  # 銹
    return im.resize((CHAIN[0], CHAIN[1] + LINK * 2), Image.LANCZOS)


def hanger() -> Image.Image:
    """滑輪的吊架：兩片鋼板從頂梁垂下來，夾著輪軸。"""
    im = Image.new("RGBA", (40, 76))
    im.alpha_composite(boxed(steel(40, 16, 260)), (0, 0))
    im.alpha_composite(boxed(steel(66, 18, 120)).rotate(90, expand=True), (11, 10))
    d = ImageDraw.Draw(im)
    bolt(d, 7, 8, 4)
    bolt(d, 32, 8, 4)
    bolt(d, 20, 62, 7)
    return im


def lever() -> Image.Image:
    """手邊的拉桿：底座、一根桿子、磨亮的握把。"""
    im = Image.new("RGBA", (40, 248))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((14, 30, 26, 240), 5, fill=(84, 85, 88, 255), outline=INK, width=3)
    d.line((18, 40, 18, 230), fill=(138, 136, 130, 255), width=2)
    d.rounded_rectangle((9, 2, 31, 50), 9, fill=(38, 39, 43, 255), outline=INK, width=3)
    d.line((15, 10, 15, 42), fill=(92, 92, 96, 255), width=3)
    im.alpha_composite(boxed(steel(40, 26, 330)), (0, 222))
    bolt(d, 20, 235, 6)
    return im


def wheel() -> Image.Image:
    """裁一顆輪子，輪面加五顆螺帽，轉起來才看得出來。"""
    scale = 4
    side = WHEEL_R * 2 + 2
    x, y = WHEELS[0] - side / 2, WHEEL_Y - side / 2
    im = Image.open(HERE / "gantry_source.png").convert("RGBA").transform((side, side), Image.AFFINE, (1, 0, x, 0, 1, y), Image.BICUBIC)
    cover = Image.new("L", (side * scale, side * scale))
    ImageDraw.Draw(cover).ellipse((scale, scale, side * scale - scale - 1, side * scale - scale - 1), fill=255)
    im.putalpha(cover.resize((side, side), Image.LANCZOS))
    d = ImageDraw.Draw(im)
    for i in range(5):
        a = np.pi * 2 * i / 5
        bolt(d, side / 2 + np.cos(a) * 23, side / 2 + np.sin(a) * 23, 4)
    return im


def main() -> None:
    for name, im in {"chain": chain(), "pulley_hanger": hanger(), "lever": lever(), "wheel": wheel()}.items():
        im.save(ART / f"{name}.png", optimize=True)
        print(name, im.size)


if __name__ == "__main__":
    main()
