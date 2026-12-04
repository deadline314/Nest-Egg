#!/usr/bin/env python3
"""畫面雜亂度的三個數字（BG-114，規則見 design/22-living-scenes/VISUAL_CLUTTER.md）。

    python tools/visual_clutter/measure.py <截圖資料夾> [--compare <修前資料夾>] [--sheets <輸出資料夾>]
    python tools/visual_clutter/measure.py --self-test

截圖由 tools/visual_clutter/capture.tscn 拍（位置固定在 data/staging/clutter_views.json）。每一格先把七張取中位數
（雨滴、閃爍與走動的人不算），只看地面線以上：
  邊緣密度：Sobel 亮度梯度 > EDGE 的像素比例（%）
  鮮豔小色塊：飽和度 > BLOB_S、亮度 > BLOB_V，面積在 BLOB_AREA 之間的獨立色塊個數
  重點色相：鮮豔像素落在 12 等分色相裡，佔畫面 HUE_SHARE 以上的格數
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

EDGE = 0.25
BLOB_S = 115
BLOB_V = 110
BLOB_AREA = (25, 4000)
HUE_SHARE = 0.0015
SIZE = (1280, 720)


def measure(rgb: np.ndarray, feet: float = 1.0) -> dict:
    """rgb：高×寬×3 的 uint8。feet：地面線在畫面高度的比例，以下不算。"""
    rgb = rgb[: max(8, int(rgb.shape[0] * feet))]
    lum = (rgb.astype(np.float32) / 255.0) @ np.array([0.299, 0.587, 0.114], np.float32)
    grad = np.hypot(ndimage.sobel(lum, axis=0), ndimage.sobel(lum, axis=1))
    hsv = np.asarray(Image.fromarray(rgb, "RGB").convert("HSV"))
    vivid = (hsv[..., 1] > BLOB_S) & (hsv[..., 2] > BLOB_V)
    labels, count = ndimage.label(vivid)
    areas = np.bincount(labels.ravel())[1:] if count else np.zeros(0, int)
    hues = np.bincount((hsv[..., 0][vivid].astype(int) * 12) // 256, minlength=12)
    return {
        "edges": round(float((grad > EDGE).mean() * 100.0), 1),
        "blobs": int(((areas >= BLOB_AREA[0]) & (areas <= BLOB_AREA[1])).sum()),
        "hues": int((hues >= HUE_SHARE * vivid.size).sum()),
    }


def load(folder: Path) -> dict:
    """{格子名稱: {level, view, note, feet, still（中位數畫面）, edges, blobs, hues}}"""
    record = json.loads((folder / "views.json").read_text(encoding="utf-8"))
    out = {}
    for key, info in record.items():
        shots = sorted(folder.glob(f"{key}__[0-9].png"))
        if not shots:
            print(f"缺少 {folder / key}__0.png，跳過", file=sys.stderr)
            continue
        stack = np.stack([np.asarray(Image.open(p).convert("RGB").resize(SIZE, Image.BILINEAR)) for p in shots])
        still = np.median(stack, axis=0).astype(np.uint8)
        out[key] = {**info, "still": still, **measure(still, info["feet"])}
    return out


def mean(views: dict, level: str, field: str) -> float:
    return float(np.mean([v[field] for v in views.values() if v["level"] == level]))


def squint(image: Image.Image) -> Image.Image:
    """瞇眼測試：縮成四分之一、模糊，再放大回來。"""
    small = image.resize((image.width // 4, image.height // 4), Image.LANCZOS).filter(ImageFilter.GaussianBlur(2))
    return small.resize(image.size, Image.BILINEAR)


def sheet(before: Path, after: Path, key: str, out: Path) -> None:
    """上排修前修後原尺寸，下排各自的瞇眼圖。"""
    pair = [Image.open(d / f"{key}.png").convert("RGB").resize(SIZE, Image.LANCZOS) for d in (before, after)]
    page = Image.new("RGB", (SIZE[0] * 2 + 8, SIZE[1] + SIZE[1] // 2 + 8), (40, 40, 40))
    for i, image in enumerate(pair):
        page.paste(image, (i * (SIZE[0] + 8), 0))
        page.paste(squint(image).resize((SIZE[0] // 2, SIZE[1] // 2), Image.LANCZOS), (i * (SIZE[0] + 8) + SIZE[0] // 4, SIZE[1] + 8))
    draw = ImageDraw.Draw(page)
    for i, name in enumerate(("BEFORE", "AFTER")):
        draw.text((i * (SIZE[0] + 8) + 12, 10), name, fill=(255, 255, 255))
    out.mkdir(parents=True, exist_ok=True)
    page.save(out / f"{key}.jpg", quality=84)


def self_test() -> None:
    """平牆不算雜亂；補一排隨機顏色的亮窗，三個數字都要上升。"""
    wall = np.full((720, 1280, 3), (40, 42, 50), np.uint8)
    calm = measure(wall, 0.7)
    assert calm == {"edges": 0.0, "blobs": 0, "hues": 0}, calm
    colours = [(240, 60, 120), (60, 200, 240), (250, 150, 40), (240, 220, 90), (90, 240, 120)]
    for i in range(40):
        x, y = 20 + (i % 20) * 62, 100 + (i // 20) * 120
        wall[y:y + 40, x:x + 30] = colours[i % 5]
    busy = measure(wall, 0.7)
    assert busy["blobs"] == 40 and busy["hues"] >= 4 and busy["edges"] > 1.0, busy
    assert measure(wall, 0.1)["blobs"] == 0, "地面線以下不應該算"
    print("ok", calm, busy)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("folder", nargs="?", type=Path)
    ap.add_argument("--compare", type=Path, help="修前的截圖資料夾")
    ap.add_argument("--sheets", type=Path, help="把修前修後與瞇眼圖存到這裡（要有 --compare）")
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args()
    if args.self_test:
        self_test()
        return 0
    if args.folder is None:
        ap.error("要給截圖資料夾")
    now = load(args.folder)
    old = load(args.compare) if args.compare else {}
    print("| 格子 | 邊緣密度 % | 鮮豔小色塊 | 重點色相 |\n|---|---|---|---|")

    def cell(a, b) -> str:
        return f"{a} → {b}" if a is not None else f"{b}"

    for key, view in now.items():
        prior = old.get(key, {})
        print(f"| {view['level']} {view['view']}（{view['note']}） | " + " | ".join(cell(prior.get(f), view[f]) for f in ("edges", "blobs", "hues")) + " |")
        if args.sheets and prior:
            sheet(args.compare, args.folder, key, args.sheets)
    for level in dict.fromkeys(v["level"] for v in now.values()):
        has_old = any(v["level"] == level for v in old.values())
        print(f"| **{level} 平均** | " + " | ".join(cell(round(mean(old, level, f), 1) if has_old else None, round(mean(now, level, f), 1)) for f in ("edges", "blobs", "hues")) + " |")
    return 0


if __name__ == "__main__":
    sys.exit(main())
