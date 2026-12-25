"""晚飯桌上的兩盤菜愈吃愈少（NE-683）：從 table.png 取出每盤的菜，縮小後放回盤子中間，露出盤底；桌子其他地方一個像素都不動。
python art_src/environment/pawnshop_kitchen/paint_table_dishes.py → pawnshop_kitchen_contacts/table_{less,little}.png 與各自的 _n.png"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[3] / "art/environment/scene_props/pawnshop_kitchen_contacts"
S = 8
# 每盤：菜的範圍（x0, y0, x1, y1）、盤底橢圓（中心 x, y、半寬、半高）；座標是 table.png 的像素
DISHES = (dict(food=(144, 40, 171, 52), plate=(156.5, 49.2, 15.0, 2.5)), dict(food=(170, 40, 221, 52), plate=(196.5, 49.0, 24.5, 2.6)))
CARD = (177, 32, 189, 47)                 # 菜名牌立在兩盤後面，留著
AMOUNTS = dict(less=((.86, .66), (.72, .62)), little=((.42, .34), (.36, .36)))   # 兩盤各剩多寬、多高
PLATE, PLATE_DARK, FLAT = (150, 164, 172, 255), (92, 106, 116, 255), (128, 128, 255, 255)


def ellipse(size, plate, fill, shrink=0.0):
    img = Image.new("RGBA", (size[0] * S, size[1] * S)); cx, cy, rx, ry = plate
    ImageDraw.Draw(img).ellipse([(cx - rx + shrink) * S, (cy - ry + shrink * .3) * S, (cx + rx - shrink) * S, (cy + ry - shrink * .3) * S], fill=fill)
    return img.resize(size, Image.LANCZOS)


def eaten(table, amounts, normal):
    out = table.copy()
    for dish, _ in zip(DISHES, amounts):              # 先把菜拿掉
        x0, y0, x1, y1 = dish["food"]; px = np.asarray(out).copy()
        clear = np.zeros(px.shape[:2], bool); clear[y0:47, x0:x1] = True; clear[CARD[1]:CARD[3], CARD[0]:CARD[2]] = False
        px[clear] = 0; out = Image.fromarray(px)
        out.alpha_composite(ellipse(table.size, dish["plate"], FLAT if normal else PLATE_DARK))
        if not normal:
            out.alpha_composite(ellipse(table.size, dish["plate"], PLATE, 2.2))
    for dish, (wide, high) in zip(DISHES, amounts):   # 再把剩下的放回去
        x0, y0, x1, y1 = dish["food"]; food = table.crop(dish["food"]); px = np.asarray(food).copy()
        yy, xx = np.mgrid[y0:y1, x0:x1]; cx, cy, rx, ry = dish["plate"]
        px[(yy > cy) & (((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2 > 1)] = 0          # 盤緣不算菜
        px[(xx >= CARD[0]) & (xx < CARD[2]) & (yy < CARD[3])] = 0
        w, h = max(1, round((x1 - x0) * wide)), max(1, round((y1 - y0) * high))
        out.alpha_composite(Image.fromarray(px).resize((w, h), Image.LANCZOS), (round(cx - w / 2), round(cy + ry - .8 - h)))
    return out


if __name__ == "__main__":
    for suffix in ("", "_n"):
        table = Image.open(OUT / f"table{suffix}.png").convert("RGBA")
        for name, amounts in AMOUNTS.items():
            eaten(table, amounts, bool(suffix)).save(OUT / f"table_{name}{suffix}.png")
