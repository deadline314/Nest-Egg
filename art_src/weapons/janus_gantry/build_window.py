"""守門人的防護窗（NE-640）：原本的玻璃嵌進鋼框，框的四角有滑座，扣在兩根柱子的直軌上。輪子也從門架圖裁一顆出來轉。
鋼材都取自 art/weapons/janus_gantry/gantry.png，顏色和筆觸才會一樣。圖的密度：8 像素＝1 世界像素。
用法：python art_src/weapons/janus_gantry/build_window.py [預覽圖路徑]"""
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).parent
ART = HERE.parents[2] / "art/weapons/janus_gantry"
INK = (17, 18, 21, 255)
FRAME = (304, 384)  # 38 x 48 世界像素
BAR = 24
SHOE = (34, 46)  # 滑座
RAIL = (20, 640)
WHEELS = [102.5, 207.5, 398.0, 503.0]  # 四顆輪子在門架圖上的圓心
WHEEL_Y, WHEEL_R = 886.5, 38


def inner_glass(name: str) -> Image.Image:
    """拿掉玻璃自己的黑邊與四顆鎖點，剩一整片。"""
    im = np.array(Image.open(HERE / name).convert("RGBA"))
    h, w = im.shape[:2]
    mask = np.zeros((h, w), np.uint8)
    for x, y in ((30, 30), (w - 32, 30), (30, h - 30), (w - 32, h - 30)):
        cv2.circle(mask, (x, y), 17, 255, -1)
    rgb = cv2.inpaint(im[..., :3], mask, 5, cv2.INPAINT_TELEA)
    alpha = cv2.inpaint(im[..., 3], mask, 5, cv2.INPAINT_TELEA)
    out = np.dstack([rgb, alpha])[10:h - 10, 10:w - 10]
    size = (FRAME[0] - BAR * 2 + 8, FRAME[1] - BAR * 2 + 8)
    # 預乘透明再縮放，白色裂痕旁邊才不會帶出黑邊。
    f = out.astype(np.float32)
    f[..., :3] *= f[..., 3:] / 255.0
    f = cv2.resize(f, size, interpolation=cv2.INTER_CUBIC)
    a = np.clip(f[..., 3:], 0, 255)
    f = np.dstack([np.clip(f[..., :3] * 255.0 / np.maximum(a, 1.0), 0, 255), a])
    return Image.fromarray(f.astype(np.uint8))


def steel(length: int, thick: int, offset: int) -> Image.Image:
    """門架頂梁底下那條鋼，裁一段當材料。"""
    strip = Image.open(ART / "gantry.png").convert("RGBA").crop((30 + offset, 76, 30 + offset + length, 100))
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


def window(name: str) -> Image.Image:
    pad = SHOE[0] - 14
    im = Image.new("RGBA", (FRAME[0] + pad * 2, FRAME[1]))
    im.alpha_composite(inner_glass(name), (pad + BAR - 4, BAR - 4))
    w, h = FRAME
    for x, off in ((0, 40), (w - BAR, 150)):
        im.alpha_composite(boxed(steel(h, BAR, off)).rotate(90, expand=True), (pad + x, 0))
    for y, off in ((0, 20), (h - BAR, 210)):
        im.alpha_composite(boxed(steel(w, BAR, off)), (pad, y))
    d = ImageDraw.Draw(im)
    for x in (0, w - BAR):
        for y in (0, h - BAR):
            bolt(d, pad + x + BAR / 2, y + BAR / 2)
    # 滑座：四個，扣住直軌
    for y in (34, h - 34 - SHOE[1]):
        for x in (0, im.width - SHOE[0]):
            im.alpha_composite(boxed(steel(SHOE[0], SHOE[1], 300)), (x, y))
            bolt(d, x + SHOE[0] / 2, y + 13, 5)
            bolt(d, x + SHOE[0] / 2, y + SHOE[1] - 13, 5)
    # 下緣一支拉窗的把手，用底盤上那種橘色
    left = pad + w // 2 - 34
    d.rounded_rectangle((left, h - 19, left + 68, h - 6), 5, fill=(205, 108, 44, 255), outline=INK, width=3)
    d.line((left + 6, h - 15, left + 60, h - 15), fill=(232, 146, 82, 255), width=2)
    return im


def rail() -> Image.Image:
    """直軌：一條槽鋼，上中下三個夾座鎖在柱子上。"""
    im = Image.new("RGBA", (RAIL[0] + 16, RAIL[1]))
    im.alpha_composite(boxed(steel(540, RAIL[0], 0).resize((RAIL[1], RAIL[0]), Image.LANCZOS)).rotate(90, expand=True), (8, 0))
    d = ImageDraw.Draw(im)
    d.line((8 + RAIL[0] // 2, 6, 8 + RAIL[0] // 2, RAIL[1] - 7), fill=(28, 30, 34, 255), width=5)
    for y in (4, RAIL[1] // 2 - 14, RAIL[1] - 32):
        im.alpha_composite(boxed(steel(im.width, 28, 420)), (0, y))
        bolt(d, 9, y + 14, 5)
        bolt(d, im.width - 10, y + 14, 5)
    return im


def wheel() -> Image.Image:
    """裁一顆輪子，輪面加五顆螺帽，轉起來才看得出來。"""
    scale = 4
    side = WHEEL_R * 2 + 2
    x, y = WHEELS[0] - side / 2, WHEEL_Y - side / 2
    im = Image.open(ART / "gantry.png").convert("RGBA").transform((side, side), Image.AFFINE, (1, 0, x, 0, 1, y), Image.BICUBIC)
    cover = Image.new("L", (side * scale, side * scale))
    ImageDraw.Draw(cover).ellipse((scale, scale, side * scale - scale - 1, side * scale - scale - 1), fill=255)
    im.putalpha(cover.resize((side, side), Image.LANCZOS))
    d = ImageDraw.Draw(im)
    for i in range(5):
        a = np.pi * 2 * i / 5
        bolt(d, side / 2 + np.cos(a) * 23, side / 2 + np.sin(a) * 23, 4)
    return im


def main() -> None:
    for name, im in {"window": window("glass.png"), "window_cracked": window("glass_cracked.png"), "window_rail": rail(), "wheel": wheel()}.items():
        im.save(ART / f"{name}.png", optimize=True)
        print(name, im.size)
    if len(sys.argv) > 1:
        preview(Path(sys.argv[1]))


def preview(out: Path) -> None:
    im = Image.new("RGBA", (1900, 1150), (70, 76, 90, 255))
    for i, (glass, up) in enumerate((("window", 0), ("window_cracked", 14))):
        ox, oy = 420 + i * 900, 1090

        def put(n: str, at: tuple, grip: tuple = (0.5, 0.5)) -> None:
            p = Image.open(ART / f"{n}.png").convert("RGBA")
            im.alpha_composite(p, (int(ox + at[0] * 8 - p.width * grip[0]), int(oy + at[1] * 8 - p.height * grip[1])))

        put("gantry", (0, 0), (0.5, 1))
        for x in WHEELS:
            put("wheel", ((x - 304) / 8, (WHEEL_Y - 928) / 8))
        put("comm", (-6, -116), (0.5, 1))
        for x in (-20.5, 21.5):
            put("window_rail", (x, -60))
        put(glass, (0.5, -60 - up))
        put("weight", (-24, -88), (0.5, 0))
        put("hatch", (-29, -63), (0.5, 0))
        put("shield", (41, -4), (0.5, 1))
        put("bar", (30, -34), (0.051, 0.5))
        put("scanner", (29, -44), (0.128, 0.5))
    im.save(out)


if __name__ == "__main__":
    main()
