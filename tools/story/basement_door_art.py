"""第一章最後一晚的地下室鐵門（NE-685）：老K進去以後鍊子垂在一邊、鎖打開掛著，和門縫照到地上的光。

兩張都從現有的圖做：鍊子和鎖是原圖自己的像素重新擺，光照在當舖天亮那張背景的地板紋路上。
    python tools/story/basement_door_art.py
"""
from __future__ import annotations

from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
DOOR = ROOT / "art/environment/scene_props/basement_door"
LOCKED, UNCHAINED = "basement_door__locked_iron_door", "basement_door__unchained_iron_door"
PLATE = ROOT / "art/environment/stages/ch1_dawn_shop.webp"
LIGHT = ROOT / "art/environment/stages/ch1_dawn_door_light.webp"

K = 4                          # 放大四倍再搬，縮回去邊緣才乾淨
PAD, TOP = (14, 16), 500       # 放大圖左上角留的邊、只處理這一列以下
O = 200                        # 下面的座標是「放大圖第 700 列起算」，加上這個才是工作範圍的列
DROP = 46                      # 鎖身往下掉多少，鎖梁的短腳才露得出來
CHAIN = [(296, 252), (345, 288), (395, 316), (450, 342), (500, 356), (545, 354), (600, 342), (645, 322), (690, 300)]   # 原本的鍊子
CHAIN_LINKS = 0.885            # 只取到最後一節完整的鍊環
CHAIN_AT, HALF = (352, 268), 34


def _poly(shape, points):
    mask = np.zeros(shape[:2], np.uint8)
    cv2.fillPoly(mask, [np.array([(x, y + O) for x, y in points])], 255)
    return mask


def _paste(under, over, mask, blur=1.5, strength=1.0):
    a = (cv2.GaussianBlur(mask, (0, 0), blur) / 255.0 * strength)[..., None]
    return (under * (1 - a) + over * a).astype(np.uint8)


def _bare_door(v):
    """去掉鎖和鍊子：同一扇門上乾淨的鐵皮搬過來補。"""
    mask = _poly(v.shape, [(134, 222), (228, 216), (330, 216), (520, 304), (664, 270), (664, 410), (440, 410), (356, 560), (134, 560)])
    ys, xs = np.where(mask > 0)
    y0, y1, x0, x1 = ys.min() - 3, ys.max() + 4, xs.min() - 3, xs.max() + 4
    bare = cv2.seamlessClone(v[y0 + 345:y1 + 345, x0:x1], v, mask[y0:y1, x0:x1], ((x0 + x1) // 2, (y0 + y1) // 2), cv2.NORMAL_CLONE)
    clasp = _poly(v.shape, [(630, 268), (700, 236), (790, 206), (832, 212), (832, 240), (834, 303), (706, 303), (692, 318), (688, 330), (664, 362), (630, 362)])
    above = np.roll(v, 96, 0)
    gain = v[350:400, 560:640].mean((0, 1)) / above[430:490, 560:640].mean((0, 1))
    return _paste(bare, np.clip(above * gain, 0, 255), clasp, 2.5)


def _hanging_chain(v, door):
    points = np.array(CHAIN, float)
    along = np.r_[0, np.cumsum(np.hypot(*np.diff(points, axis=0).T))]
    length = int(int(along[-1]) * CHAIN_LINKS)
    s, u, smooth = np.arange(length), np.arange(-HALF, HALF + 1), np.ones(41) / 41
    cx, cy = (np.convolve(np.pad(np.interp(s, along, points[:, i]), 20, "edge"), smooth, "valid") for i in (0, 1))
    tx, ty = np.gradient(cx), np.gradient(cy)
    norm = np.hypot(tx, ty)
    strip = cv2.remap(v, (cx[:, None] + (ty / norm)[:, None] * u).astype(np.float32), (cy[:, None] - (tx / norm)[:, None] * u + O).astype(np.float32), cv2.INTER_CUBIC).astype(float)
    door_colour = np.concatenate([strip[:, :5], strip[:, -5:]], 1).mean(1, keepdims=True)
    a = np.clip((np.abs(strip - door_colour).max(2) - 10) / 26, 0, 1)
    a = cv2.morphologyEx(cv2.GaussianBlur(cv2.dilate(a, np.ones((3, 3))), (0, 0), 1.6), cv2.MORPH_CLOSE, np.ones((5, 5)))
    a = (a * np.clip((HALF - np.abs(u)) / 7, 0, 1)[None] * np.clip((length - s) / 6, 0, 1)[:, None])[..., None]
    x, y = CHAIN_AT[0] - HALF, CHAIN_AT[1] + O
    out = door.copy()
    out[y:y + length, x:x + 2 * HALF + 1] = out[y:y + length, x:x + 2 * HALF + 1] * (1 - a) + strip * a
    return out


def _open_lock(v, door):
    shackle = _poly(v.shape, [(166, 360), (166, 290), (178, 256), (214, 234), (238, 230), (246, 212), (272, 206), (300, 218), (312, 244), (334, 250),
                              (362, 276), (362, 300), (336, 296), (306, 276), (306, 326), (278, 326), (278, 290), (238, 278), (212, 274), (204, 300), (204, 360)])
    door = _paste(door, v, shackle)
    leg = cv2.resize(v[330 + O:360 + O, 160:214], (54, DROP + 34), interpolation=cv2.INTER_CUBIC)
    a = np.zeros(leg.shape[:2])
    a[:, 8:48] = 1
    a = cv2.GaussianBlur(a, (0, 0), 1.5)[..., None]
    door[330 + O:364 + O + DROP, 160:214] = door[330 + O:364 + O + DROP, 160:214] * (1 - a) + leg * a
    lower = lambda picture: cv2.warpAffine(picture, np.float32([[1, 0, 0], [0, 1, DROP]]), (v.shape[1], v.shape[0]))
    shadow = _poly(v.shape, [(150, 380), (346, 390), (348, 520), (330, 548), (180, 540)])
    body = _poly(v.shape, [(146, 362), (326, 360), (330, 500), (322, 508), (150, 508), (145, 500)])
    return _paste(_paste(door, door * 0.62, lower(shadow), 7, 0.75), lower(v), lower(body), 1.2)


def unchained() -> tuple[Image.Image, Image.Image]:
    source = Image.open(DOOR / f"{LOCKED}.png").convert("RGBA")
    w, h = source.size
    big = Image.new("RGBA", (1024, 2048), (0, 0, 0, 0))
    big.paste(source.resize((w * K, h * K), Image.LANCZOS), PAD)
    v = np.array(big)[TOP:TOP + 1300, :, :3]
    door = np.array(big)
    door[TOP:TOP + 1300, :, :3] = _open_lock(v, _hanging_chain(v, _bare_door(v)))
    small = Image.fromarray(door).crop((*PAD, PAD[0] + w * K, PAD[1] + h * K)).resize((w, h), Image.LANCZOS)
    out, old = np.array(small).astype(float), np.array(source).astype(float)
    touched = np.abs(out[..., :3] - old[..., :3]).max(2) > 6
    touched[:170] = touched[330:] = False
    touched = cv2.dilate(touched.astype(np.uint8), np.ones((3, 3))) > 0
    result = np.where(touched[..., None], out, old)
    result[..., 3] = old[..., 3]
    # 門縫：這張圖自己不亮，光另外疊（樓下的燈會暗下來）
    ys = np.arange(h)[:, None]
    warm = np.clip((result[..., 0] - result[..., 2] - 4) / 24, 0, 1) * (ys > 474)
    grey = result[..., :3].mean(2)
    for i, tone in enumerate((0.20, 0.21, 0.25)):
        result[..., i] = result[..., i] * (1 - warm) + np.minimum(grey, 90) * tone * warm
    gap = np.clip(1 - np.abs(ys - 492) / 4.5, 0, 1) * ((np.arange(w) > 26) & (np.arange(w) < 222))[None]
    result[..., :3] *= (1 - 0.92 * gap)[..., None]
    normal = np.array(Image.open(DOOR / f"{LOCKED}_n.png").convert("RGBA"))
    flat = cv2.inpaint(normal[..., :3].copy(), cv2.dilate(touched.astype(np.uint8), np.ones((3, 3))) * 255, 3, cv2.INPAINT_TELEA)
    return Image.fromarray(result.clip(0, 255).astype(np.uint8)), Image.fromarray(np.dstack([flat, normal[..., 3]]))


# 門縫的光（加亮疊在店面上）：舞台座標的範圍、門縫的左右、地板的上緣。
UNIT = 3840 / 896
PLATE_AT = (-294.0, -148.0)
LIGHT_BOX = (-330.0, 262.0, 40.0, 322.0)
GAP, GAP_Y, LEDGE = (-223.0, -170.0), 288.9, 291.0
PUDDLE = (-133.0, 292.4, 17.0, 2.2)   # 門邊的水窪（shop_staging.BASEMENT_DRIP）：水面不吃光，只反射一道


def door_light() -> Image.Image:
    x0, y0, x1, y1 = LIGHT_BOX
    crop = Image.open(PLATE).convert("RGB")
    crop = crop.crop(tuple(round((v - PLATE_AT[i % 2]) * UNIT) for i, v in enumerate((x0, y0, x1, y1))))
    floor = np.array(crop).astype(float).mean(2) / 255
    h, w = floor.shape
    y, x = np.mgrid[0:h, 0:w]
    x, y = x / UNIT + x0, y / UNIT + y0
    away = np.maximum(np.maximum(GAP[0] - x, x - GAP[1]), 0)
    along = np.exp(-(away / 105.0) ** 1.5)
    ledge = np.clip((y - LEDGE + 0.5) * 2, 0, 1) * np.clip((294.6 - y) * 1.5, 0, 1)
    front = np.clip((y - 294.2) * 1.5, 0, 1) * np.exp(-np.maximum(y - 294.2, 0) / 13.0)
    grain = 0.35 + 1.5 * floor
    light = along * (ledge * (0.75 + 0.7 * floor) + front * 0.85 * grain)
    inside = np.clip((x - GAP[0]) / 2, 0, 1) * np.clip((GAP[1] - x) / 2, 0, 1)
    line = np.exp(-((y - GAP_Y) / 0.95) ** 4) * inside
    halo = np.exp(-np.abs(y - GAP_Y) / 4.0) * np.exp(-(away / 7.0) ** 2) * (y < LEDGE + 2) * 0.34
    light = cv2.GaussianBlur(light + halo, (0, 0), 1.2) + line * 0.95
    px, py, half_w, half_h = PUDDLE
    angle = np.arctan2((y - py) / half_h, (x - px) / half_w)
    shore = 1.0 + 0.13 * np.sin(angle * 2 + 0.6) + 0.08 * np.sin(angle * 5)   # 和 StageLayers._Drip 同一條邊
    out = np.hypot((x - px) / half_w, (y - py) / half_h) / shore
    water = np.clip((1.0 - out) * 8, 0, 1)
    glint = np.exp(-((y - py + 0.75) / 0.42) ** 2) * np.exp(-(np.maximum(x - px + 9.0, 0) / 9.0) ** 2) * water
    rim = np.exp(-((out - 0.97) / 0.05) ** 2) * (x < px) * 0.25
    light = light * (1 - 0.86 * water) + glint * 0.8 + rim
    edge = np.clip(np.minimum(x - x0, x1 - x) / 40, 0, 1) * np.clip((y1 - y) / 8, 0, 1)
    colour = np.array([1.0, 0.74, 0.36])[None, None] * light[..., None] + np.array([0.0, 0.2, 0.34])[None, None] * line[..., None]
    return Image.fromarray((np.clip(colour * edge[..., None], 0, 1) * 255).round().astype(np.uint8))


def main() -> None:
    door, normal = unchained()
    door.save(DOOR / f"{UNCHAINED}.png", optimize=True)
    normal.save(DOOR / f"{UNCHAINED}_n.png", optimize=True)
    light = door_light()
    light.save(LIGHT, quality=92, method=6)
    print(door.size, light.size)


if __name__ == "__main__":
    main()
