#!/usr/bin/env python3
"""站得上去的貨櫃（BG-161）：把倉庫背景那張貨櫃圖拆成漆面（灰階，遊戲裡上色）與鏽，遊戲照長短拼起來。

    python tools/assets/build_containers.py

來源 dock_warehouse__closed_container.png（1480×648，一個世界像素 8 個貼圖像素）。
paint.png 上半是側面、右邊接著門那一頭；wear.png 同樣的版面，只有鏽與磨痕，不上色。
版面（世界像素）要和 game/level/environment/container_box.gd 相同。
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from soft_lines import soften


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/environment/scene_props/dock_warehouse/dock_warehouse__closed_container.png"
OUT = ROOT / "art/environment/containers"
PX = 8
SIDE = (185, 81)
POST = 7.5      # 角柱的寬
DOOR_W = 96     # 門那一頭：左半扇、右半扇各 48，遊戲從中縫往兩邊取
GAP = 3


def u(v: float) -> int:
    return round(v * PX)


def main() -> None:
    src = np.asarray(Image.open(SOURCE).convert("RGBA")).astype(np.float32)
    src = src[: u(SIDE[1]), : u(SIDE[0])]
    rgb, alpha = src[..., :3], src[..., 3]
    light = rgb @ np.array([0.3, 0.59, 0.11], np.float32)
    # 漆是藍的，鏽是紅大於藍；中間平滑過渡。
    warm = np.clip((rgb[..., 0] - rgb[..., 2] * 0.92 + 4) / 14, 0, 1) * (light > 14)
    middle = float(np.median(light[u(10):u(70), u(12):u(172)]))
    gray = np.clip(light / middle * 150, 0, 255)
    # 鏽底下的漆用附近的亮度補，免得換色後還看得到舊的底色。
    smooth = np.asarray(Image.fromarray(gray.astype(np.uint8)).filter(ImageFilter.MedianFilter(9))).astype(np.float32)
    gray = gray * (1 - warm) + smooth * warm
    height, width = u(SIDE[1]), u(SIDE[0] + GAP + DOOR_W)
    paint = np.zeros((height, width, 4), np.float32)
    wear = np.zeros_like(paint)
    # 背後透出來的黑縫補滿：碰撞是整塊的，圖也要是整塊的。
    paint[:, : src.shape[1], :3] = np.where(alpha[..., None] > 128, gray[..., None], 22)
    paint[:, : src.shape[1], 3] = 255
    wear[:, : src.shape[1], :3] = np.clip(light[..., None] / middle * np.array([92, 56, 38], np.float32), 0, 170)
    wear[:, : src.shape[1], 3] = warm * alpha
    paint_image, wear_image = (Image.fromarray(a.astype(np.uint8), "RGBA") for a in (paint, wear))
    plain_front(paint_image)
    doors(paint_image, wear_image)
    stains(wear_image, np.asarray(paint_image)[..., 0] < 40)
    OUT.mkdir(parents=True, exist_ok=True)
    soften(paint_image, 52).save(OUT / "container_paint.png")
    wear_image.save(OUT / "container_wear.png")


def plain_front(paint: Image.Image) -> None:
    """左邊那一頭沒有門：把鉸鏈蓋掉，只留角柱。"""
    clean = paint.crop((u(3.4), u(30), u(4.0), u(45))).resize((u(3.4), u(SIDE[1] - 12)))
    paint.paste(clean, (0, u(5.6)))
    edge = ImageDraw.Draw(paint)
    edge.rectangle([0, u(5.2), 3, u(SIDE[1] - 5.2)], fill=(28, 28, 28, 255))


def doors(paint: Image.Image, wear: Image.Image) -> None:
    """門那一頭：角柱、上下橫樑沿用側面的，中間兩扇門、四支鎖桿、把手和鉸鏈。"""
    x0 = u(SIDE[0] + GAP)
    full, tall = u(DOOR_W), u(SIDE[1])
    for image in (paint, wear):
        left = image.crop((u(SIDE[0] - 48), 0, u(SIDE[0]), tall))
        image.paste(left, (x0 + full - u(48), 0))
        image.paste(left.transpose(Image.FLIP_LEFT_RIGHT), (x0, 0))
    scale = 3
    layer = Image.new("RGBA", (full * scale, tall * scale))
    pen = ImageDraw.Draw(layer)

    def box(x, y, w, h, tone, a=255):
        pen.rectangle([x * PX * scale, y * PX * scale, (x + w) * PX * scale - 1, (y + h) * PX * scale - 1], fill=(tone, tone, tone, a))

    top, bottom = 4.2, SIDE[1] - 7.4
    mid = DOOR_W / 2
    for sign in (-1, 1):
        def at(offset, w):   # 離中縫多遠
            return mid + offset if sign > 0 else mid - offset - w
        box(at(0, 40.5), top, 40.5, bottom - top, 34)
        box(at(0.5, 39.4), top + 0.5, 39.4, bottom - top - 1.0, 138)
        # 三塊淺淺壓進去的橫板
        third = (bottom - top - 3) / 3
        for i in range(3):
            y = top + 1.6 + i * third
            box(at(1.6, 37.2), y, 37.2, third - 1.4, 96)
            box(at(1.9, 36.6), y + 0.5, 36.6, third - 2.2, 124)
            box(at(1.9, 36.6), y + third - 2.6, 36.6, 0.5, 168)
        box(at(0.5, 0.5), top + 0.5, 0.5, bottom - top - 1, 176)
        # 膠條與鎖桿：兩支，離中縫 3.4 和 11.6（最窄的貨櫃也放得下兩支）
        for offset in (3.4, 11.6):
            box(at(offset - 0.35, 2.5), top - 1.2, 2.5, bottom - top + 3.6, 24)
            box(at(offset, 1.8), top - 1.0, 1.8, bottom - top + 3.2, 150)
            box(at(offset, 0.6) if sign > 0 else at(offset + 1.2, 0.6), top - 1.0, 0.6, bottom - top + 3.2, 214)
            for y in (top - 1.4, top + 16, top + 33, bottom - 12, bottom + 0.4):   # 桿座
                box(at(offset - 1.1, 4.0), y, 4.0, 2.6, 24)
                box(at(offset - 0.8, 3.4), y + 0.3, 3.4, 2.0, 112)
                box(at(offset - 0.8, 3.4), y + 0.3, 3.4, 0.5, 180)
        # 把手橫著扣在兩支桿中間，離底 26：矮的貨櫃也看得到
        y = SIDE[1] - 26 if sign > 0 else SIDE[1] - 23.5
        box(at(3.0, 11.4), y - 0.35, 11.4, 2.3, 24)
        box(at(3.3, 10.8), y, 10.8, 1.6, 156)
        box(at(3.3, 10.8), y, 10.8, 0.5, 214)
    box(mid - 0.3, top, 0.6, bottom - top, 18)
    face = layer.resize((full, tall), Image.LANCZOS)
    paint.alpha_composite(face, (x0, 0))
    hole = Image.new("RGBA", (u(81), u(bottom - top)))
    wear.paste(hole, (x0 + u(mid - 40.5), u(top)))


def stains(wear: Image.Image, holes: np.ndarray) -> None:
    """從上框和鎖桿往下流的鏽，加上下緣一片片剝落。"""
    rng = np.random.default_rng(161)
    layer = Image.new("RGBA", wear.size)
    pen = ImageDraw.Draw(layer)
    width = wear.width / PX
    for _ in range(46):
        x = rng.uniform(8, width - 8)
        if SIDE[0] - 8 < x < SIDE[0] + GAP + 8:
            continue
        from_top = rng.random() < 0.6
        y = 3.9 if from_top else SIDE[1] - 7.2 - rng.uniform(2, 9)
        long = rng.uniform(5, 24) if from_top else rng.uniform(4, 9)
        half = rng.uniform(0.25, 0.8)
        for k in range(12):
            t = k / 12
            alpha = int(150 * (1 - t) ** 1.2)
            pen.polygon([(u(x - half * (1 - t * 0.6)), u(y + t * long)), (u(x + half * (1 - t * 0.6)), u(y + t * long)),
                         (u(x + half * (1 - t * 0.6)), u(y + (t + 1 / 12) * long)), (u(x - half * (1 - t * 0.6)), u(y + (t + 1 / 12) * long))], fill=(118, 66, 38, alpha))
    # 下緣剝落：雜訊切出來的碎片，越靠下框越多；深色邊、鏽色心。
    shape = (wear.height, wear.width)
    noise = sum(np.asarray(Image.fromarray(rng.random((shape[0] // n + 2, shape[1] // n + 2)).astype(np.float32)).resize((shape[1], shape[0]), Image.BICUBIC)) * k
                for n, k in ((44, 0.5), (14, 0.3), (5, 0.2)))
    rows = np.arange(shape[0], dtype=np.float32)[:, None] / PX
    near = np.clip(1 - (SIDE[1] - 7.3 - rows) / 13, 0, 1) * (rows < SIDE[1] - 7.3) + 0.42 * (rows >= SIDE[1] - 7.3) + 0.5 * (rows < 4)
    level = noise + near * 0.3
    flakes = np.zeros(shape + (4,), np.uint8)
    flakes[level > 0.835] = (40, 27, 26, 235)
    flakes[level > 0.85] = (82, 48, 34, 240)
    flakes[level > 0.91] = (104, 62, 40, 240)
    flakes[holes] = 0
    flakes[:, u(SIDE[0]):u(SIDE[0] + GAP)] = 0
    wear.alpha_composite(layer.filter(ImageFilter.GaussianBlur(2.0)))
    wear.alpha_composite(Image.fromarray(flakes, "RGBA").filter(ImageFilter.GaussianBlur(0.6)))


if __name__ == "__main__":
    main()
