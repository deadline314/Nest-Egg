"""把攀牆者的整隻立繪切成部件（NE-659）：頭、身體、三節尾巴、四條腿。

身體和頭另外各做一張「繞長軸滾一圈」的連續圖：把側面當成圓柱的表面，轉到哪個角度就看得到哪一面
（側面 → 整片肚皮 → 背朝下 → 背甲）。遊戲裡翻身時換格，不把整張圖拿去轉。
用法：python art_src/creatures/wall_gecko/parts/build_parts.py [--sheet 檢查用的大圖.png]
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
OUT = ROOT / "art/creatures/wall_gecko"
DATA = ROOT / "art/creatures/wall_gecko.json"
SCALE = 104 / 1078  # 原圖像素 → 貼圖像素（和原來整隻那張一樣大）
WORLD = 0.25  # 貼圖像素 → 世界像素
ORIGIN = (606, 545)  # 原圖上對到敵人原點的位置（原來整隻那張的支點）
FRAMES = 16
AXIS_Y = 455  # 身體長軸的高度：翻過去時前高後低也跟著翻
LINE = np.array([14, 26, 32, 255.0])

NEAR_BACK = [(301, 555), (318, 520), (330, 480), (346, 440), (370, 405), (400, 390), (432, 403), (458, 430), (474, 455), (500, 480), (500, 510), (482, 534),
             (445, 542), (412, 528), (398, 506), (388, 512), (362, 548), (374, 562), (412, 583), (414, 634), (372, 662), (250, 652), (226, 600), (228, 550)]
NEAR_FRONT = [(700, 385), (718, 365), (745, 356), (777, 360), (802, 380), (814, 405), (807, 430), (787, 450), (762, 462), (800, 466), (880, 489), (912, 478),
              (940, 498), (985, 505), (985, 540), (975, 575), (926, 575), (926, 610), (880, 610), (850, 586), (800, 590), (800, 550), (840, 525), (832, 506),
              (750, 521), (655, 519), (645, 490), (680, 450), (700, 425)]
FAR_FRONT = [(856, 410), (905, 433), (935, 416), (967, 420), (1012, 445), (1012, 480), (968, 497), (938, 500), (912, 480), (885, 494), (862, 484), (860, 456), (818, 455), (835, 440)]
FAR_BACK = [(652, 508), (742, 508), (670, 580), (742, 600), (737, 648), (606, 642), (604, 598)]
HEAD = [(772, 270), (900, 225), (1160, 225), (1160, 425), (880, 404), (866, 408), (845, 372), (836, 330), (822, 291), (775, 291)]
BODY = [(300, 452), (322, 440), (350, 434), (400, 424), (446, 410), (510, 384), (560, 367), (605, 354), (632, 343), (650, 328), (704, 320), (716, 302), (800, 296), (822, 289),
        (850, 290), (885, 335), (893, 385), (868, 408), (822, 452), (772, 467), (720, 490), (655, 514), (600, 537), (545, 549), (470, 542), (420, 551), (300, 554)]
TAIL_1 = [(200, 440), (352, 430), (352, 556), (200, 556)]
TAIL_2 = [(60, 318), (150, 318), (170, 400), (228, 440), (228, 556), (150, 556), (60, 470)]
TAIL_3 = [(60, 345), (60, 225), (310, 225), (310, 400), (240, 400), (170, 290), (143, 345)]
# 名稱：(切的範圍, 不要的範圍, 關節在原圖上的位置)
CUTS = {
    "tail_3": (TAIL_3, [], (106, 332)), "tail_2": (TAIL_2, [], (214, 496)), "tail_1": (TAIL_1, [NEAR_BACK], (338, 494)),
    "leg_far_front": (FAR_FRONT, [NEAR_FRONT], (846, 428)), "leg_far_back": (FAR_BACK, [NEAR_FRONT], (690, 505)),
    "leg_near_back": (NEAR_BACK, [], (440, 480)), "leg_near_front": (NEAR_FRONT, [], (758, 410)),
}


def mask(size: tuple[int, int], points: list) -> np.ndarray:
    image = Image.new("L", size, 0)
    ImageDraw.Draw(image).polygon(points, fill=255)
    return np.asarray(image) > 0


def cylinder(part: np.ndarray, axis: float, angle: float, belly_lines: bool) -> np.ndarray:
    """側面當成圓柱的表面，繞長軸轉 angle：每一欄依角度取原圖那一欄的顏色，另一側和這一側一樣。"""
    out = np.zeros_like(part)
    height = part.shape[0]
    rows = np.arange(height)
    for x in range(part.shape[1]):
        solid = np.flatnonzero(part[:, x, 3] > 127)
        if solid.size < 3:
            continue
        top, bottom = solid[0], solid[-1]
        half = (bottom - top) / 2
        middle = axis + ((top + bottom) / 2 - axis) * np.cos(angle)
        spot = (rows - middle) / half
        inside = np.abs(spot) <= 1
        around = np.arcsin(np.clip(spot, -1, 1)) + angle
        source = (top + bottom) / 2 + half * 0.88 * np.sin(around)  # 兩側對稱，sin 已經把另一側摺回來
        nearest = solid[np.clip(np.searchsorted(solid, source), 0, solid.size - 1)]  # 嘴巴張開的缺口用下巴補
        column = part[nearest, x].copy()
        belly = np.abs(np.arctan2(np.sin(around - np.pi / 2), np.cos(around - np.pi / 2)))
        if belly_lines and x % 46 < 5:
            column[belly < 0.75] = column[belly < 0.75] * 0.55 + LINE * 0.45
        edge = (1 - np.abs(spot)) * half < 4.5
        column[edge] = LINE
        column[:, 3] = 255
        out[inside, x] = column[inside]
    return out


def shrink(image: np.ndarray) -> Image.Image:
    """先乘透明度再縮，邊緣不會有白邊。"""
    size = (max(1, round(image.shape[1] * SCALE)), max(1, round(image.shape[0] * SCALE)))
    image = image.astype(np.float32).copy()
    image[..., :3] *= image[..., 3:] / 255
    small = cv2.resize(image, size, interpolation=cv2.INTER_AREA)
    alpha = np.maximum(small[..., 3:], 1e-3) / 255
    small[..., :3] = np.where(small[..., 3:] > 1, small[..., :3] / alpha, 0)
    return Image.fromarray(np.clip(small, 0, 255).round().astype(np.uint8), "RGBA")


def crop(image: np.ndarray, joint: tuple, pad: int = 12) -> tuple[np.ndarray, list]:
    ys, xs = np.nonzero(image[..., 3] > 0)
    x0, y0, x1, y1 = xs.min() - pad, ys.min() - pad, xs.max() + pad, ys.max() + pad
    x0, y0 = max(0, x0), max(0, y0)
    return image[y0:y1, x0:x1], [round(float(joint[0] - x0) * SCALE, 2), round(float(joint[1] - y0) * SCALE, 2)]


def build() -> dict[str, dict]:
    art = np.asarray(Image.open(HERE.parent / "design_s1.png").convert("RGBA")).astype(np.float32)
    size = (art.shape[1], art.shape[0])
    parts: dict[str, dict] = {}
    for name, (keep, drop, joint) in CUTS.items():
        piece = art.copy()
        wanted = mask(size, keep)
        for other in drop:
            wanted &= ~mask(size, other)
        if name == "tail_1":  # 尾根藏在後腿底下的那一段照旁邊接過去
            wanted = mask(size, keep)
            piece = fill(art, wanted, mask(size, NEAR_BACK))
        piece[..., 3] = np.where(wanted, piece[..., 3], 0)
        image, pivot = crop(piece, joint)
        parts[name] = {"image": shrink(image), "pivot": pivot, "joint": joint}
    covered = mask(size, NEAR_BACK) | mask(size, NEAR_FRONT) | mask(size, HEAD) | mask(size, FAR_FRONT) | mask(size, FAR_BACK)
    body = fill(art, mask(size, BODY), covered)
    head = art.copy()
    head[..., 3] = np.where(mask(size, HEAD), head[..., 3], 0)
    for name, piece, axis, joint in (("body", body, AXIS_Y, (590, AXIS_Y)), ("head", head, 345, (850, 345))):
        frames = [cylinder(piece, axis, 2 * np.pi * i / FRAMES, name == "body") if i else piece for i in range(FRAMES)]
        solid = np.max([f[..., 3] for f in frames], axis=0)
        ys, xs = np.nonzero(solid > 0)
        # 每一格的寬度要是整數個貼圖像素，換格時才不會左右跳
        wide = int(np.ceil((xs.max() - xs.min() + 24) * SCALE))
        tall = int(np.ceil((ys.max() - ys.min() + 24) * SCALE))
        x0, y0 = int(xs.min() - 12), int(ys.min() - 12)
        sheet = Image.new("RGBA", (wide * FRAMES, tall))
        for i, frame in enumerate(frames):
            sheet.paste(shrink(frame[y0:y0 + round(tall / SCALE), x0:x0 + round(wide / SCALE)]).crop((0, 0, wide, tall)), (wide * i, 0))
        parts[name] = {"image": sheet, "pivot": [round((joint[0] - x0) * SCALE, 2), round((joint[1] - y0) * SCALE, 2)], "joint": joint}
    return parts


def fill(art: np.ndarray, shape: np.ndarray, covered: np.ndarray) -> np.ndarray:
    """被腿和頭蓋住的身體：照旁邊的顏色接過去，沿著輪廓補一條線。"""
    out = art.copy()
    hole = (shape & (covered | (art[..., 3] < 200))).astype(np.uint8)
    source = np.clip(art[..., :3], 0, 255).astype(np.uint8)
    keep = cv2.dilate(hole, np.ones((9, 9), np.uint8))
    keep[~shape] = 1  # 輪廓外面不能拿來當顏色
    painted = cv2.inpaint(source, keep, 9, cv2.INPAINT_TELEA).astype(np.float32)
    out[hole > 0, :3] = painted[hole > 0]
    out[..., 3] = np.where(shape, 255, 0)
    rim = shape & ~(cv2.erode(shape.astype(np.uint8), np.ones((9, 9), np.uint8)) > 0) & (hole > 0)
    out[rim] = LINE
    return out


def main() -> None:
    parts = build()
    for name, part in parts.items():
        image = part["image"]
        if name in ("body", "head"):  # 平常用第一格那張，翻身才換連續圖
            image.save(OUT / f"{name}_turn.png")
            image = image.crop((0, 0, image.width // FRAMES, image.height))
        image.save(OUT / f"{name}.png")
    data = json.loads(DATA.read_text(encoding="utf-8"))
    for entry in data["parts"]:
        part = parts.get(entry["name"])
        if part is None:
            continue
        parent = parts[entry["parent"]]["joint"] if entry.get("parent") else ORIGIN
        entry["pivot"] = part["pivot"]
        entry["pos"] = [round((part["joint"][i] - parent[i]) * SCALE * WORLD, 2) for i in (0, 1)]
    DATA.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")
    if "--sheet" in sys.argv:
        check_sheet(parts).save(sys.argv[sys.argv.index("--sheet") + 1])


def check_sheet(parts: dict) -> Image.Image:
    page = Image.new("RGBA", (1500, 900), (120, 120, 120, 255))
    y = 10
    for name, part in parts.items():
        image = part["image"]
        zoom = 3 if name in ("body", "head") else 5
        if name in ("body", "head"):
            wide = image.width // FRAMES
            for i in range(0, FRAMES):
                cell = image.crop((wide * i, 0, wide * (i + 1), image.height)).resize((wide * zoom, image.height * zoom), 0)
                page.alpha_composite(cell, (10 + (i % 8) * (wide * zoom + 6), y + (i // 8) * (image.height * zoom + 4)))
            y += 2 * (image.height * zoom + 4) + 10
        else:
            index = list(CUTS).index(name)
            page.alpha_composite(image.resize((image.width * zoom, image.height * zoom), 0), (10 + (index % 7) * 205, 690))
    return page


if __name__ == "__main__":
    main()
