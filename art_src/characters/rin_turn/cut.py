"""凜轉身用的正面／斜前方圖（NE-590）：從 01_design 的整張立繪切出頭、軀幹（含外套）、骨盆、鞋，寫進遊戲並更新 turn.json 的 art。

用法：python art_src/characters/rin_turn/cut.py
只切 cuts.json 裡列的零件；多邊形、支點都是立繪座標。y_scale 與 shear 補齊和側面圖的差（以支點為準）。
圖寫好之後重畫法線（paint_normals，--only=rin）再匯入。
"""
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageFilter

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "tools" / "comfyui"))
from cut_parts import glow_layer  # noqa: E402

GAME = ROOT / "art" / "characters" / "rin"
ALPHA_FLOOR = 40
PAD = 3
GLOW_GROW = 2
GLOW_SPECK = 40  # 比這小的亮點不留


def polygon_mask(shape: tuple[int, int], points: list) -> np.ndarray:
    """4 倍取樣的多邊形遮罩：切口有一個像素的柔邊。"""
    big = np.zeros((shape[0] * 4, shape[1] * 4), np.uint8)
    cv2.fillPoly(big, [np.array(points, np.int32) * 4], 255)
    return cv2.resize(big, (shape[1], shape[0]), interpolation=cv2.INTER_AREA)


def cut(source: np.ndarray, spec: dict) -> tuple[np.ndarray, list[float]]:
    rgba = source.copy()
    for patch in spec.get("paint", []):  # 被別的零件擋住的地方補上底色（馬尾後面的外套）
        x, y = patch["like"]
        rgba[polygon_mask(rgba.shape[:2], patch["polygon"]) > 127] = [*rgba[y, x, :3], 255]
    alpha = rgba[:, :, 3]
    alpha[alpha < ALPHA_FLOOR] = 0
    mask = polygon_mask(alpha.shape, spec["polygon"])
    for hole in spec.get("minus", []):
        mask = np.minimum(mask, 255 - polygon_mask(alpha.shape, hole))
    if "minus_hue" in spec:  # 不屬於這一塊的布料顏色（頭髮後面的衣領）
        hsv = cv2.cvtColor(rgba[:, :, :3], cv2.COLOR_RGB2HSV)
        low, high = spec["minus_hue"]
        hue = hsv[:, :, 0].astype(int) * 2
        cloth = ((hue >= low) & (hue <= high) & (hsv[:, :, 1] > 70) & (hsv[:, :, 2] < 130)).astype(np.uint8)
        mask[cv2.dilate(cv2.morphologyEx(cloth, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)), np.ones((5, 5), np.uint8)) > 0] = 0
    rgba[:, :, 3] = (alpha.astype(np.uint16) * mask // 255).astype(np.uint8)
    # 只留最大的一塊：多邊形邊上掃到的別的東西不要。
    count, labels, stats, _ = cv2.connectedComponentsWithStats((rgba[:, :, 3] > 0).astype(np.uint8), connectivity=8)
    if count < 2:
        raise SystemExit(f"多邊形裡沒有像素：{spec['name']}")
    keep = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
    rgba[labels != keep] = 0
    x, y, w, h = stats[keep][:4]
    pivot = [float(spec["pivot"][0] - x + PAD), float(spec["pivot"][1] - y + PAD)]
    part = np.pad(rgba[y:y + h, x:x + w], ((PAD, PAD), (PAD, PAD), (0, 0)))
    stretch, shear = float(spec.get("y_scale", 1.0)), float(spec.get("shear", 0.0))
    if stretch != 1.0 or shear != 0.0:
        height, width = part.shape[:2]
        push = [shear * (pivot[1] - row) for row in (0, height)]  # 上緣與下緣各往旁邊推多少
        left = max(0.0, -min(push))
        matrix = np.float32([[1, -shear, shear * pivot[1] + left], [0, stretch, 0]])
        premultiplied = part.astype(np.float32)
        premultiplied[:, :, :3] *= premultiplied[:, :, 3:] / 255.0
        size = (int(np.ceil(width + left + max(0.0, max(push)))), int(np.ceil(height * stretch)))
        premultiplied = cv2.warpAffine(premultiplied, matrix, size, flags=cv2.INTER_CUBIC)
        a = np.clip(premultiplied[:, :, 3:], 0, 255)
        colour = np.where(a > 0, premultiplied[:, :, :3] * 255.0 / np.maximum(a, 1.0), 0)
        part = np.dstack([np.clip(colour, 0, 255), a]).round().astype(np.uint8)
        pivot = [pivot[0] + left, pivot[1] * stretch]
    return part, pivot


def widen(glow: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    """正面的發光線比側面細，縮到畫面上會斷成點：去掉碎點，往外長 GLOW_GROW 像素，不超出零件。"""
    near = cv2.dilate((glow[:, :, 3] > 40).astype(np.uint8), np.ones((5, 5), np.uint8))
    count, labels, stats, _ = cv2.connectedComponentsWithStats(near)
    lit = glow[:, :, 3] > 40
    for i in range(1, count):
        if np.count_nonzero(lit & (labels == i)) < GLOW_SPECK:
            glow[labels == i] = 0
    lit = glow[:, :, 3] > 40
    out = np.array(Image.fromarray(glow).filter(ImageFilter.MaxFilter(GLOW_GROW * 2 + 1)))
    out[:, :, :3] = np.median(glow[lit][:, :3], axis=0)
    out[:, :, 3] = np.minimum(out[:, :, 3], alpha)
    return out


def main() -> None:
    cuts = json.loads((HERE / "cuts.json").read_text(encoding="utf-8"))
    turn_path = GAME / "turn.json"
    turn = json.loads(turn_path.read_text(encoding="utf-8")) if turn_path.exists() else {}
    art = []
    for item in cuts["art"]:
        entry = {k: v for k, v in item.items() if k not in cuts["sources"]}
        for view, file in cuts["sources"].items():
            if view not in item:
                continue
            spec = dict(item[view], name=f"{item['bone']}/{view}")
            source = np.array(Image.open(HERE / file).convert("RGBA"))
            part, pivot = cut(source, spec)
            name = f"turn_{spec['part']}_{view}"
            Image.fromarray(part).save(GAME / "parts" / f"{name}.png")
            made = {"file": f"parts/{name}.png", "size": [part.shape[1], part.shape[0]], "pivot": [round(p, 2) for p in pivot]}
            if "hides" in spec:  # 只有這個角度要多藏的零件
                made["hides"] = spec["hides"]
            if spec.get("flip"):
                made["flip"] = True
            if spec.get("glow"):
                glow = glow_layer(part[:, :, :3], part[:, :, 3], spec["glow"])
                if glow is not None:
                    glow = widen(glow, part[:, :, 3])
                    Image.fromarray(glow).save(GAME / "parts" / f"{name}_glow.png")
                    made["glow"] = f"parts/{name}_glow.png"
            entry[view] = made
            print(name, made["size"], made["pivot"], "glow" if "glow" in made else "")
        art.append(entry)
    turn["art"] = art
    turn_path.write_text(json.dumps(turn, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
