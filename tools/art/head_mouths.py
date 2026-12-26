"""過場裡站著的人說話時嘴也會動（NE-696）：把頭像上的嘴（data/ui/portrait_mouths.json）換算到身體的頭那張圖上。

頭像和身體的頭多半是同一張立繪切出來的，用特徵點比對求出縮放、旋轉與位移；比對不上的不寫，印出來讓人自己量。
用法：python tools/art/head_mouths.py [--sheet <png>]   輸出 data/ui/head_mouths.json（座標是 parts/head.png 的像素，scale＝頭像 1 像素在這張圖上多大）
"""
import argparse
import json
import math
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "data/ui/head_mouths.json"
# 身體用的是別的名字，或頭像畫得不一樣、自己量的（照頭像同樣的欄位，scale 是和頭像的比例）。
SAME_FACE = {"bian_uncoated": "bian"}
BY_HAND = {
    "ch2_bill_thrower": {"corner": [133.3, 124.3], "front": [144.5, 122.7], "chin": 149.5, "open": 5.0, "scale": 1.0, "bow": -0.9},
    "ch2_escort": {"corner": [118.7, 125.7], "front": [135.6, 123.5], "chin": 158.0, "open": 5.5, "scale": 1.0, "bow": -1.2},
    "collector_brute": {"corner": [125.1, 98.2], "front": [146.4, 97.0], "chin": 134.0, "open": 6.0, "scale": 1.0, "bow": -2.7},
    "collector_gunner": {"corner": [101.7, 117.0], "front": [119.0, 120.6], "chin": 144.0, "open": 5.0, "scale": 1.0, "bow": -1.7},
}
# 身體的頭畫得和頭像差一點點：嘴角、唇緣再移幾像素。
NUDGE = {"ali": ((-1.3, -2.0), (0.5, -1.0))}
INSIDE = 1.5        # 對得上的點，誤差不能超過幾像素
ENOUGH = 12         # 至少幾個點


def gray(path: Path, size: int | None = None) -> np.ndarray:
    image = Image.open(path).convert("RGBA")
    if size:
        image = image.resize((size, size), Image.LANCZOS)
    flat = Image.new("RGBA", image.size, (110, 110, 110, 255))
    flat.alpha_composite(image)
    return cv2.cvtColor(np.asarray(flat.convert("RGB")), cv2.COLOR_RGB2GRAY)


def register(face: Path, head: Path):
    sift = cv2.SIFT_create(contrastThreshold=0.01)
    a, da = sift.detectAndCompute(gray(face, 256), None)
    b, db = sift.detectAndCompute(gray(head), None)
    if da is None or db is None or len(b) < 2:
        return None, 0
    good = [m for m, n in cv2.BFMatcher().knnMatch(da, db, k=2) if m.distance < 0.8 * n.distance]
    if len(good) < ENOUGH:
        return None, len(good)
    matrix, inside = cv2.estimateAffinePartial2D(np.float32([a[m.queryIdx].pt for m in good]), np.float32([b[m.trainIdx].pt for m in good]),
                                                 method=cv2.RANSAC, ransacReprojThreshold=INSIDE)
    count = int(inside.sum()) if matrix is not None else 0
    return (matrix if count >= ENOUGH else None), count


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--sheet")
    args = ap.parse_args()
    faces = json.loads((ROOT / "data/ui/portrait_mouths.json").read_text(encoding="utf-8"))
    found = {"_": "身體的頭上嘴在哪裡（NE-696），tools/art/head_mouths.py 產生，不要手改。欄位和 portrait_mouths.json 一樣，座標是 parts/head.png 的像素。"}
    missed = []
    for head in sorted((ROOT / "art/characters").glob("*/parts/head.png")):
        skin = head.parents[1].name
        if skin in BY_HAND:
            found[skin] = BY_HAND[skin]
            continue
        face = SAME_FACE.get(skin, skin)
        if face not in faces:
            missed.append(f"{skin}（沒有頭像的嘴）")
            continue
        matrix, count = register(ROOT / f"art/portraits/{face}.png", head)
        if matrix is None:
            missed.append(f"{skin}（{count} 點）")
            continue
        scale = math.hypot(matrix[0, 0], matrix[1, 0])
        put = lambda p: [round(float(v), 1) for v in matrix @ np.array([p[0], p[1], 1.0])]
        mouth = faces[face]
        corner, front = mouth["corner"], mouth["front"]
        item = {"corner": put(corner), "front": put(front), "chin": put([(corner[0] + front[0]) / 2, mouth["chin"]])[1],
                "open": round(mouth["open"] * scale, 1), "scale": round(scale, 3)}
        for key, by in zip(("corner", "front"), NUDGE.get(skin, ())):
            item[key] = [round(v + d, 1) for v, d in zip(item[key], by)]
        for key, times in {"bow": scale, "drape": 1.0}.items():
            if key in mouth:
                item[key] = round(mouth[key] * times, 2)
        found[skin] = item
        print(f"{skin}: {count} 點，scale {scale:.3f}，轉 {math.degrees(math.atan2(matrix[1, 0], matrix[0, 0])):.1f} 度")
    OUT.write_text("{\n" + ",\n".join(f"\t{json.dumps(k)}: {json.dumps(v, ensure_ascii=False)}" for k, v in found.items()) + "\n}\n", encoding="utf-8", newline="\n")
    print("沒有寫：", "、".join(missed))
    if args.sheet:
        sheet(found, Path(args.sheet))


def sheet(found: dict, out: Path) -> None:
    """每個頭放大嘴附近，紅線是嘴縫、綠線是下巴。"""
    ids = [k for k in found if k != "_"]
    tile, across = 260, 7
    page = Image.new("RGB", (across * tile, -(-len(ids) // across) * tile), (90, 96, 106))
    for i, skin in enumerate(ids):
        m = found[skin]
        image = Image.open(ROOT / f"art/characters/{skin}/parts/head.png").convert("RGBA")
        zoom = 4.0 / m["scale"]
        (cx, cy), (fx, fy) = m["corner"], m["front"]
        x0, y0 = (cx + fx) / 2 - tile / zoom * 0.6, cy - tile / zoom * 0.4
        part = image.transform((tile, tile), Image.AFFINE, (1 / zoom, 0, x0, 0, 1 / zoom, y0), Image.BICUBIC)
        flat = Image.new("RGBA", (tile, tile), (90, 96, 106, 255))
        flat.alpha_composite(part)
        pixels = np.array(flat.convert("RGB"))
        points = []
        for t in np.linspace(0, 1, 12):
            points.append([(cx + (fx - cx) * t - x0) * zoom, (cy + (fy - cy) * t + m.get("bow", 0) * 4 * t * (1 - t) - y0) * zoom])
        cv2.polylines(pixels, [np.int32(points)], False, (255, 0, 0), 1)
        chin = int((m["chin"] - y0) * zoom)
        cv2.line(pixels, (0, chin), (tile, chin), (0, 200, 0), 1)
        cv2.putText(pixels, skin, (3, 12), cv2.FONT_HERSHEY_SIMPLEX, 0.42, (255, 255, 255), 1)
        page.paste(Image.fromarray(pixels), (i % across * tile, i // across * tile))
    page.save(out)


if __name__ == "__main__":
    main()
