"""把道具圖示的平塗形狀打成有厚度的材質：去掉貼紙描邊，照左上方的冷光算明暗，壓低彩度，加上刮痕與髒污（NE-592）。

形狀仍由 build_item_icons.py 用 Canvas 畫；Canvas 開 relief 時會記下每一塊的遮罩，這裡把遮罩疊成高度圖再打光。
"""
import math
import random

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

LIGHT = np.array([-0.46, -0.66, 0.59])
SATURATION = 0.62
EXPOSURE = 0.8


def _height(canvas, bevel):
    """每一塊的邊緣往內隆起，最高 bevel 個設計單位；窄的塊自然變成圓柱。後畫的疊在先畫的上面。"""
    height = np.zeros((canvas.px, canvas.px), np.float32)
    for mask in canvas.relief:
        inside = np.asarray(mask) > 127
        if not inside.any():
            continue
        depth = ndimage.distance_transform_edt(inside) / canvas.k
        if depth.max() < .9 and bevel < 1:
            continue   # 紙上的字與線是印的，不隆起
        rise = min(float(depth.max()), bevel)
        t = np.clip(depth / rise, 0, 1)
        height = np.where(inside, float(np.median(height[inside])) + rise * np.sqrt(1 - (1 - t) ** 2), height)
    return height


def _cloud(rng, size, cells):
    coarse = rng.random((cells + 1, cells + 1)).astype(np.float32)
    return ndimage.zoom(coarse, size / (cells + 1), order=3)[:size, :size]


def _scratches(seed, size, count):
    image = Image.new('L', (size, size), 0)
    draw, rng = ImageDraw.Draw(image), random.Random(seed)
    for _ in range(count):
        x, y, angle, length = rng.random() * size, rng.random() * size, rng.gauss(-0.6, 0.5), size * rng.uniform(.02, .09)
        draw.line([x, y, x + math.cos(angle) * length, y + math.sin(angle) * length], fill=rng.randint(60, 200), width=1)
    return np.asarray(image, np.float32) / 255


def finish(canvas, size, seed, bevel=5.0, gloss=0.5, glow=False):
    """回傳 size×size 的成品；glow 為 True 時回傳自發光層（不打光）。"""
    turn = lambda image: image.rotate(canvas.angle, resample=Image.BICUBIC, center=(canvas.px / 2, canvas.px / 2)) if canvas.angle else image
    rgba = np.asarray(turn(canvas.glow if glow else canvas.img), np.float32) / 255
    color, alpha = rgba[..., :3] ** 2.2, rgba[..., 3]
    grey = (color @ np.array([.2126, .7152, .0722]))[..., None]
    color = grey + (color - grey) * SATURATION
    if not glow:
        rng, px = np.random.default_rng(seed), canvas.px
        height = np.asarray(turn(Image.fromarray(_height(canvas, bevel))), np.float32)
        grain = _cloud(rng, px, 96) * .6 + _cloud(rng, px, 24) * .4
        scratch = _scratches(seed, px, 90)
        height = ndimage.gaussian_filter(height, 1.6) + (grain - .5) * .055 - scratch * .06
        gy, gx = np.gradient(height * canvas.k)
        normal = np.dstack([-gx, -gy, np.full_like(gx, 1.15)])
        normal /= np.linalg.norm(normal, axis=2, keepdims=True)
        diffuse = np.clip(normal @ LIGHT, 0, 1)
        half = LIGHT + np.array([0, 0, 1])
        shine = np.clip(normal @ (half / np.linalg.norm(half)), 0, 1) ** 18
        hollow = np.clip((ndimage.gaussian_filter(height, 2.2 * canvas.k) - height) / 5, 0, .75)
        dirt = 1 - .5 * np.clip((_cloud(rng, px, 9) - .45) * 2.2, 0, 1) - .8 * hollow
        light = (.16 + .95 * diffuse) * dirt + scratch * .10
        color = color * light[..., None] * EXPOSURE + (shine * gloss * .5 * dirt)[..., None] * np.array([.86, .97, .95])
    out = np.dstack([np.clip(color, 0, 1) ** (1 / 2.2), alpha])
    # 先乘透明度再縮小，邊緣才不會帶到背景的黑或白。
    out[..., :3] *= out[..., 3:]
    small = np.dstack([np.asarray(Image.fromarray(out[..., i].astype(np.float32)).resize((size, size), Image.LANCZOS)) for i in range(4)])
    small = np.clip(small, 0, 1)
    small[..., :3] = np.where(small[..., 3:] > .004, small[..., :3] / np.maximum(small[..., 3:], .004), 0)
    return Image.fromarray((np.clip(small, 0, 1) * 255 + .5).astype(np.uint8), 'RGBA')
