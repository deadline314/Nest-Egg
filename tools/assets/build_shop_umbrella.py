"""當鋪傘桶裡那把黑傘（NE-635）：把傘桶圖裡最左邊的黑傘拿掉，另外畫一把一樣大的彎柄黑傘。

老K要從桶子裡抽出來拿在手上：傘畫在桶子後面，桶子的木條和別的傘自然擋在它前面。
用法：python tools/assets/build_shop_umbrella.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

PROPS = Path(__file__).resolve().parents[2] / "art/environment/scene_props"
STAND = PROPS / "harbor_street/harbor_street__umbrella_stand.png"
OUT = PROPS / "shop_umbrella"
SIZE = (96, 480)
SS = 4
INK, CLOTH, FOLD, LIT, EDGE = (7, 8, 11), (31, 33, 39), (18, 19, 24), (58, 63, 73), (150, 163, 176)


# 桶子左半邊的木條（傘桶圖的像素）：黑傘在它們後面，拿掉黑傘時要留著
WOOD = [[(10, 88), (17, 88), (23.5, 224), (16.5, 224)], [(21, 88), (29, 88), (38, 224), (31, 224)], [(11, 137), (48, 138), (48, 148), (12, 147)]]


def stand_without_black() -> Image.Image:
    pixels = np.array(Image.open(STAND).convert("RGBA")).astype(int)
    height, width = pixels.shape[:2]
    y, x = np.mgrid[0:height, 0:width]
    r, g, b = pixels[..., 0], pixels[..., 1], pixels[..., 2]
    red = (r > 40) & (r > g * 1.35) & (r > b * 1.2) & (pixels[..., 3] > 60)
    keep = np.array(Image.fromarray((red * 255).astype("uint8")).filter(ImageFilter.MaxFilter(3))) > 0  # 紅傘連同自己的黑邊
    wood = Image.new("L", (width, height))
    draw = ImageDraw.Draw(wood)
    for bar in WOOD:
        draw.polygon(bar, fill=255)
    keep |= np.array(wood) > 0
    above = (y < 81) & (x < 27)
    between = (y >= 90) & (y < 222) & (x < 47)
    pixels[(above | between) & ~keep, 3] = 0
    return Image.fromarray(pixels.astype("uint8"), "RGBA")


def curve(points: list, steps: int = 40) -> list:
    """穿過每個點的平滑線。"""
    p = [points[0], *points, points[-1]]
    out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = (np.array(p[i + k], float) for k in (-1, 0, 1, 2))
        for t in np.linspace(0, 1, steps, endpoint=False):
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    return [*out, tuple(points[-1])]


def umbrella() -> Image.Image:
    image = Image.new("RGBA", (SIZE[0] * SS, SIZE[1] * SS))
    draw = ImageDraw.Draw(image)

    def at(points):
        return [(px * SS, py * SS) for px, py in points]

    def stroke(points, width, color, taper=1.0):
        line = curve(points)
        for i, (px, py) in enumerate(line):
            w = width * (1 + (taper - 1) * i / len(line)) * (1 + 0.04 * np.sin(i * 0.11)) / 2
            draw.ellipse([(px - w) * SS, (py - w) * SS, (px + w) * SS, (py + w) * SS], fill=color)

    def shape(points, color, sharp=True):
        draw.polygon(at(points if sharp else curve(points)), fill=color)

    stroke([(48, 440), (48.5, 474)], 6, INK, 0.7)          # 傘尖的金屬頭
    stroke([(47.6, 446), (47.8, 470)], 2.4, (120, 126, 134), 0.6)
    # 收攏的傘布：上寬下窄，上緣是一片一片的折角
    outline = [(43, 100), (34, 103), (27, 112), (14, 131), (18, 146), (27, 168), (33, 206), (36, 250), (40, 320), (43.4, 390), (45, 447),
               (51, 447), (54.6, 384), (59.6, 306), (64, 240), (67, 196), (74, 164), (82, 142), (78, 128), (67, 109), (56, 100)]
    shape(outline, INK)
    shape([(43, 103), (35, 106), (29, 114), (17, 131.6), (20.6, 145), (29.6, 167), (35.4, 206), (38.6, 250), (42.2, 320), (45, 390), (46.4, 442),
           (49.6, 442), (52.4, 384), (57.2, 306), (61.4, 240), (64.4, 195), (71.4, 162), (79, 142), (75.6, 130), (65, 111), (55, 103)], CLOTH)
    # 一片一片疊起來的折：每片上緣有一個尖角，往下收到綁帶
    shape([(57, 104), (65, 111), (75.6, 130), (79, 142), (71.4, 162), (64.4, 195), (61, 236), (58.4, 200), (60, 164), (64, 140), (59, 122)], FOLD)
    shape([(52, 104), (57, 118), (62, 139), (57.6, 166), (55.4, 204), (54, 250), (51.6, 204), (51, 160), (52.6, 132)], (41, 44, 52))
    shape([(44, 105), (47, 128), (45.4, 160), (47, 204), (48.6, 262), (50, 204), (50.4, 160), (51.6, 130), (49, 106)], FOLD)
    shape([(37, 107), (40, 124), (33.6, 142), (37, 168), (40.8, 206), (43.4, 250), (41.4, 200), (41, 166), (44, 134), (42, 106)], LIT)
    shape([(29, 115), (31, 126), (22, 142), (30, 163), (34.6, 190), (33.6, 160), (30.6, 144), (36, 126), (34, 108)], (45, 49, 57))
    # 綁帶以下收成一根，只剩幾道長折
    shape([(53, 236), (61, 240), (57, 306), (52.2, 384), (49.6, 438), (50.4, 384), (52, 306)], FOLD)
    shape([(39.6, 236), (43, 238), (45, 306), (47, 390), (45.6, 390), (42.6, 316)], LIT)
    for line, width in (([(57, 104), (62.6, 126), (64, 140), (60, 164), (58, 206), (55.6, 262)], 1.6), ([(49, 104), (52, 130), (50.6, 160), (50.2, 206), (49.4, 300), (48.6, 400)], 1.7),
                        ([(37, 106), (40.6, 124), (33.4, 142), (37, 170), (41, 210)], 1.6), ([(29, 114), (31.4, 126), (21.6, 143)], 1.3)):
        stroke(line, width, INK, 0.45)
    stroke([(17.4, 132), (20.4, 145), (29.2, 167), (34.8, 204)], 1.4, EDGE, 0.35)   # 左邊吃到店裡的燈
    stroke([(33, 142), (39.4, 125)], 1.1, (112, 122, 134), 0.5)
    # 綁帶和扣子
    shape([(32.4, 213), (48, 219), (66.4, 210), (66, 220), (48, 229), (33.4, 223)], INK)
    shape([(34, 216), (48, 221.4), (65, 213.4), (64.6, 218.4), (48, 226.4), (34.4, 220.8)], (47, 50, 58))
    draw.ellipse([44.6 * SS, 220.4 * SS, 48.8 * SS, 224.8 * SS], fill=(126, 132, 140))
    # 傘骨的小頭
    for px, py, tip in ((34, 108, (31, 97)), (42, 104, (40.6, 92)), (55, 103, (57, 92)), (63, 109, (67, 98))):
        stroke([(px, py), tip], 4.2, INK, 0.9)
        stroke([(px, py), tip], 1.7, (104, 109, 117), 0.8)
    # 傘桿和彎柄
    stroke([(48, 104), (48, 84)], 8, INK)
    stroke([(47.4, 102), (47.4, 84)], 3.4, (126, 133, 142))
    crook = [(48, 86), (47.6, 62), (47.4, 38), (50, 22), (60, 12.4), (72, 14), (79.6, 24), (79.4, 37)]
    stroke(crook, 15, INK, 0.94)
    stroke(crook, 11.4, (36, 37, 42), 0.92)
    stroke([(44.8, 84), (44.2, 62), (44, 38), (47, 20.6), (58.6, 9.8), (71, 11)], 3.2, (88, 94, 103), 0.7)
    stroke([(43.8, 70), (43.4, 40), (46.4, 21), (56, 11.4)], 1.4, (186, 197, 208), 0.6)
    stroke([(40.6, 86), (55, 87)], 5.4, INK)
    stroke([(42, 86), (53.6, 86.8)], 2.4, (116, 122, 131))
    return image.resize(SIZE, Image.LANCZOS)


def normal_of(image: Image.Image) -> Image.Image:
    """和其他道具一樣的法線：剪影鼓起來，加一點筆觸的起伏。"""
    pixels = np.array(image).astype(float)
    solid = pixels[..., 3] / 255
    height = np.array(Image.fromarray((solid * 255).astype("uint8")).filter(ImageFilter.GaussianBlur(7))).astype(float) / 255 * solid * 9
    height += pixels[..., :3].mean(axis=2) / 255 * 1.5 * solid
    dy, dx = np.gradient(height)
    vector = np.dstack([-dx, dy, np.ones_like(dx)])
    vector /= np.linalg.norm(vector, axis=2, keepdims=True)
    return Image.fromarray(np.dstack([(vector * 0.5 + 0.5) * 255, pixels[..., 3]]).astype("uint8"), "RGBA")


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    stand = stand_without_black()
    stand.save(OUT / "shop_umbrella__stand.png")
    lit = np.array(Image.open(STAND.with_name(STAND.stem + "_n.png")).convert("RGBA"))
    lit[..., 3] = np.array(stand)[..., 3]
    Image.fromarray(lit, "RGBA").save(OUT / "shop_umbrella__stand_n.png")
    black = umbrella()
    black.save(OUT / "shop_umbrella__black.png")
    normal_of(black).save(OUT / "shop_umbrella__black_n.png")
