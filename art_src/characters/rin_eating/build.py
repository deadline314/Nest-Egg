"""凜吃飯的手和嘴（NE-683）：拿筷子的金屬手、托碗的手、張嘴和嚼的臉。
source/ 是生好的兩張手。手在這裡去掉圖裡的碗、飯和袖子（遊戲用自己的飯碗和她自己的袖子），轉成骨架的方向（手腕朝右伸出去），明暗照她原本的手調。
python art_src/characters/rin_eating/build.py → art/characters/rin/parts/hand_{chopsticks,chopsticks_rice,bowl}.png、head_{bite,chew}.png；印出 character.json 要寫的尺寸、支點和接觸點"""
import json
from math import cos, radians, sin
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

HERE = Path(__file__).resolve().parent
PARTS = HERE.parents[2] / "art/characters/rin/parts"
SHRINK = .4                                   # 原圖縮成多大
SIZES = {"chopsticks": .0105, "bowl": .0105}   # 原圖一像素在骨架上多大


def load(name):
    return np.asarray(Image.open(HERE / f"source/rin_hand_{name}.png").convert("RGBA")).astype(float)


def half_plane(shape, a, b):
    """a→b 這條線左手邊的像素（影像座標）。"""
    y, x = np.mgrid[:shape[0], :shape[1]]
    return (b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0]) < 0


def bake(art, wrist, angle, points):
    """縮小並轉到手腕朝右；回傳圖、支點和 points 相對手腕的位置（原圖像素、已轉正）。"""
    alpha = art[..., 3:] / 255
    img = Image.fromarray(np.dstack([art[..., :3] * alpha, art[..., 3]]).clip(0, 255).astype(np.uint8))   # 預乘：邊緣不帶白邊
    pad = 700
    big = Image.new("RGBA", (pad * 2, pad * 2)); big.paste(img, (round(pad - wrist[0]), round(pad - wrist[1])))
    big = big.rotate(angle, Image.BICUBIC, center=(pad, pad)).resize((round(pad * 2 * SHRINK),) * 2, Image.LANCZOS)
    v = np.asarray(big).astype(float); a = np.maximum(v[..., 3:], 1) / 255
    out = Image.fromarray(np.dstack([(v[..., :3] / a).clip(0, 255), v[..., 3]]).astype(np.uint8))
    x0, y0, x1, y1 = out.getchannel("A").point(lambda p: 255 * (p > 8)).getbbox(); x0, y0, x1, y1 = x0 - 2, y0 - 2, x1 + 2, y1 + 2
    c, s = cos(radians(angle)), sin(radians(angle))
    turned = [((p[0] - wrist[0]) * c + (p[1] - wrist[1]) * s, -(p[0] - wrist[0]) * s + (p[1] - wrist[1]) * c) for p in points]
    return out.crop((x0, y0, x1, y1)), (pad * SHRINK - x0, pad * SHRINK - y0), turned


def tone(art, mask, gain, gamma):
    rgb = art[..., :3] / 255
    art[..., :3] = np.where(mask[..., None], (rgb ** gamma * np.array(gain)).clip(0, 1) * 255, art[..., :3])


# ---------------------------------------------------------------- 拿筷子的金屬手
def chopsticks():
    art = load("chopsticks"); wrist = (552, 292)
    warm = art[..., 0] - art[..., 2] > 25
    sticks = ndimage.binary_dilation(warm, iterations=2)
    tone(art, ~sticks, (.86, .87, .95), 1.55)            # 她的金屬手比較暗
    tone(art, warm, (.98, .84, .62), 1.15)               # 和桌上那雙筷子同一個木色
    art[..., 3] *= half_plane(art.shape, (520, 345), (600, 255))
    art[..., 3] *= half_plane(art.shape, (62, 268), (140, 372))      # 筷子尖那頭收短一點，手才能離嘴近
    rice = art.copy(); tip = (100, 328)
    bite = Image.open(HERE.parents[2] / "art/environment/scene_props/pawnshop_kitchen_contacts/rice_bite.png").convert("RGBA").resize((96, 62), Image.LANCZOS)
    base = Image.new("RGBA", (art.shape[1] + 60, art.shape[0])); base.paste(Image.fromarray(rice.clip(0, 255).astype(np.uint8)), (60, 0))
    base.alpha_composite(bite, (60 + tip[0] - 40, tip[1] - 46))
    angle = 180 + np.degrees(np.arctan2(292 - 180, 552 - 400))      # 手腕到指節的方向
    empty = Image.new("RGBA", base.size); empty.paste(Image.fromarray(art.clip(0, 255).astype(np.uint8)), (60, 0))
    shift = lambda p: (p[0] + 60, p[1])
    return {name: bake(np.asarray(img).astype(float), shift(wrist), angle, [shift(tip)]) for name, img in (("chopsticks", empty), ("chopsticks_rice", base))}, angle


# ---------------------------------------------------------------- 托碗的手
BOWL_HELD = (704, 198)       # 遊戲的碗放進手裡時，dinner_staging.BOWL_HELD 落在原圖的哪裡（碗底在 600, 225）
def bowl():
    art = load("bowl"); wrist = (285, 398)
    r, g, b = art[..., 0], art[..., 1], art[..., 2]
    skin = (r - b > 28) & (art[..., 3] > 0)
    parts, n = ndimage.label(skin); skin = parts == 1 + int(np.argmax(ndimage.sum(skin, parts, range(1, n + 1))))
    skin = ndimage.binary_closing(skin, iterations=4)
    dark = (art[..., :3].max(-1) < 110) & (art[..., 3] > 0)
    keep = skin | (ndimage.binary_dilation(skin, iterations=5) & dark)
    y, x = np.mgrid[:art.shape[0], :art.shape[1]]
    keep &= (x < 742) | ((x - 738) ** 2 + (y - 198) ** 2 < 13 ** 2)       # 指尖原圖切平了，修圓
    art[..., 3] *= ndimage.gaussian_filter(ndimage.binary_opening(keep, iterations=1).astype(float), .7)
    tone(art, keep, (.94, .82, .87), 1.12)
    art[..., 3] *= half_plane(art.shape, (252, 343), (314, 468))
    angle = np.degrees(np.arctan2(230 - 398, 600 - 285))
    return bake(art, wrist, angle, [BOWL_HELD]), angle


# ---------------------------------------------------------------- 嘴
def head(drop, hole):
    """下巴往下移 drop 像素；hole：上下唇之間露出多少嘴裡。"""
    S = 4
    src = np.asarray(Image.open(PARTS / "head.png").convert("RGBA").resize((168 * S, 199 * S), Image.BICUBIC)).astype(float)
    y, x = np.mgrid[:src.shape[0], :src.shape[1]] / S
    lip = 147.6 - (x - 140) * .1                              # 嘴唇中線
    ramp = lambda v, a, b: (lambda t: t * t * (3 - 2 * t))(np.clip((v - a) / (b - a), 0, 1))
    front = ramp(x, 111, 139)                                 # 離下顎關節越遠動得越多；頭髮和耳朵不動
    move = drop * front
    corner = 137.5
    split = lip + np.where(x > corner, 0, (corner - x) * .15)
    move_lip = move * np.clip((x - corner) / 7, 0, 1) ** .6 if hole else move      # 嘴角是尖的
    below = np.where(x > corner, y > split + move_lip * hole, 1.0)
    soft = ramp(y, split - 14, split + 6)                     # 嘴角後面的臉頰是拉過去的，不是切開
    shift = np.where(x > corner, np.where(below > 0, move_lip + (move - move_lip) * ramp(y, split, split + 14), 0), move * soft)
    if not hole:                                              # 閉著嘴嚼：嘴唇不動，只有下巴往下
        shift = move * ramp(y, split + 1, split + 14)
    rgba = np.dstack([src[..., :3] * src[..., 3:] / 255, src[..., 3]])
    out = np.dstack([ndimage.map_coordinates(rgba[..., k], [(y - shift) * S, x * S], order=1, mode="constant") for k in range(4)])
    gap = (x > corner) & (y > split) & (y <= split + move_lip * hole) & (x < 151 - (y - split) * .35)
    inside = np.array([74, 26, 30, 255.0])
    out = np.where(gap[..., None], inside, out)
    a = np.maximum(out[..., 3:], 1) / 255; full = np.where(gap[..., None], out[..., :3], out[..., :3] / a)
    return Image.fromarray(np.dstack([full, out[..., 3]]).clip(0, 255).astype(np.uint8)).resize((168, 199), Image.LANCZOS)


def main():
    hands, chop_angle = chopsticks(); held, bowl_angle = bowl(); hands["bowl"] = held
    for name, (img, pivot, points) in hands.items():
        scale = SIZES[name.split("_")[0]]
        img.save(PARTS / f"hand_{name}.png")
        print(f'"hand_{name}":', json.dumps(dict(file=f"parts/hand_{name}.png", size=list(img.size), pivot=[round(p, 2) for p in pivot], texture_scale=round(scale / SHRINK, 5))))
        print("  原圖裡手的方向", round(chop_angle if "chop" in name else bowl_angle, 1), "度；接觸點 offset", [[round(v * scale, 3) for v in p] for p in points])
    for name, drop, hole in (("bite", 7, 1.0), ("chew", 3.5, 0.0)):
        head(drop, hole).save(PARTS / f"head_{name}.png")


if __name__ == "__main__":
    main()
