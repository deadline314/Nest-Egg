"""街道短片的卡車、三個小攤和撞壞的零件（NE-638）：縮到遊戲用的大小（世界的四倍），招牌寫字，零件排成一張圖。
零件在圖上的位置寫回 data/area_films/ch1_street.json 的 crash.parts。執行：python art_src/environment/street_crash/build.py"""
import json
import re
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
OUT = ROOT / "art/environment/scene_props/street_crash"
FILM = ROOT / "data/area_films/ch1_street.json"
FONT = ROOT / "art/fonts/NestEggTextTC-Regular.otf"
STALL = 4 / 14                        # 攤子一世界像素畫了 14 點
SIGN = (268, 8, 763, 140)             # 修電器那一攤的燈箱
WORDS = "修理電器"
# 名稱: (pieces.json 第幾塊, 每一點是世界的幾像素)
PARTS = {"umbrella": (0, 0.082), "tarp": (2, 0.1), "roof": (3, 0.078), "counter": (6, 0.092), "steamers": (7, 0.1), "radio": (8, 0.052), "stool": (10, 0.06),
         "screen": (12, 0.06), "top": (16, 0.062), "shoe_a": (17, 0.046), "shoe_b": (18, 0.04), "shoe_c": (19, 0.04), "pipe": (5, 0.11), "pipe_b": (15, 0.1),
         "plank_a": (20, 0.062), "plank_b": (22, 0.062), "plank_c": (24, 0.062), "plank_d": (25, 0.062), "chips": (21, 0.06), "chips_b": (23, 0.05)}


def load(name: str) -> Image.Image:
    return Image.open(HERE / f"{name}.png").convert("RGBA")


def shrink(image: Image.Image, by: float) -> Image.Image:
    """先乘上透明度再縮，邊緣才不會帶到背景的顏色。"""
    size = (max(1, round(image.width * by)), max(1, round(image.height * by)))
    return image.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


def write_sign(stall: Image.Image) -> None:
    pen = ImageDraw.Draw(stall)
    font = ImageFont.truetype(str(FONT), 92)
    middle = ((SIGN[0] + SIGN[2]) / 2, (SIGN[1] + SIGN[3]) / 2)
    pen.text(middle, WORDS, font=font, fill=(150, 34, 30, 255), anchor="mm")


def wheel(stall: Image.Image) -> Image.Image:
    """車輪拆下來：輻條中間是後面的木板，挖空。"""
    cx, cy, rim = 540, 746, 124
    cut = np.array(stall.crop((cx - rim, cy - rim, cx + rim, cy + rim)))
    y, x = np.mgrid[-rim:rim, -rim:rim]
    far = np.hypot(x, y)
    rgb = cut[..., :3].astype(int)
    brown = (rgb[..., 0] - rgb[..., 2] > 14) & (far < 102) & (far > 20)
    cut[brown | (far > rim - 1)] = 0
    return Image.fromarray(cut, "RGBA")


def cart(stall: Image.Image, box: tuple, *others: tuple) -> Image.Image:
    """檯面以下的推車，整台翻倒用。others：把手、旁邊的凳子佔的地方，拿掉。"""
    stall = stall.copy()
    for other in others:
        ImageDraw.Draw(stall).rectangle(other, fill=(0, 0, 0, 0))
    return stall.crop(box)


def gas(stall: Image.Image) -> Image.Image:
    bottle = stall.crop((17, 560, 155, 858))
    pen = ImageDraw.Draw(bottle)
    pen.polygon([(138, 0), (108, 26), (108, 48), (138, 74)], fill=(0, 0, 0, 0))   # 瓦斯管與後面的攤子
    pen.rectangle((0, 0, 138, 15), fill=(0, 0, 0, 0))                            # 檯面的木邊
    pen.polygon([(138, 238), (124, 262), (118, 298), (138, 298)], fill=(0, 0, 0, 0))          # 塑膠凳的腳
    return bottle


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    shrink(load("truck"), 0.4).save(OUT / "truck.png")
    repair, bun = load("stall_repair"), load("stall_bun")
    write_sign(repair)
    for name, image in {"stall_repair": repair, "stall_bun": bun, "stall_shoe": load("stall_shoe")}.items():
        shrink(image, STALL).save(OUT / f"{name}.png")
    sheet, boxes = load("pieces"), json.loads((HERE / "pieces.json").read_text("utf8"))
    cuts = {name: shrink(sheet.crop((x, y, x + w, y + h)), size * 4) for name, (i, size) in PARTS.items() for x, y, w, h in [boxes[i]]}
    cuts["sign"] = shrink(repair.crop(SIGN), STALL)
    cuts["wheel"] = shrink(wheel(bun), STALL)
    cuts["cart_repair"] = shrink(cart(repair, (63, 566, 898, 920), (884, 601, 920, 920)), STALL)
    cuts["cart_shoe"] = shrink(cart(load("stall_shoe"), (12, 520, 706, 810), (661, 552, 810, 810), (640, 744, 810, 810)), STALL)
    cuts["gas"] = shrink(gas(bun), STALL)
    atlas, parts, x, y, row = Image.new("RGBA", (760, 1200)), {}, 2, 2, 0
    for name, cut in sorted(cuts.items(), key=lambda item: -item[1].height):
        if x + cut.width + 2 > atlas.width:
            x, y, row = 2, y + row + 4, 0
        atlas.paste(cut, (x, y))
        parts[name] = [x, y, cut.width, cut.height]
        x, row = x + cut.width + 4, max(row, cut.height)
    atlas.crop((0, 0, atlas.width, y + row + 2)).save(OUT / "pieces.png")
    film = json.loads(FILM.read_text("utf8"))
    film["crash"]["parts"] = parts
    lines = re.sub(r"\[\s*([^\[\]{}]*?)\s*\]", lambda row: "[" + re.sub(r"\s*\n\s*", " ", row[1]) + "]", json.dumps(film, ensure_ascii=False, indent=1))
    FILM.write_text(lines + "\n", "utf8", newline="\n")


if __name__ == "__main__":
    main()
