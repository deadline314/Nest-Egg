#!/usr/bin/env python3
"""畫面雜亂度的三個數字（BG-114，規則見 design/22-living-scenes/VISUAL_CLUTTER.md）。

    python tools/visual_clutter/measure.py <截圖資料夾> [--compare <修前資料夾>] [--sheets <輸出資料夾>]
    python tools/visual_clutter/measure.py --self-test

截圖由 tools/visual_clutter/capture.tscn 拍（位置固定在 data/staging/clutter_views.json）。每一格先把七張取中位數
（雨滴、閃爍與走動的人不算），只看地面線以上：
  邊緣密度：Sobel 亮度梯度 > EDGE 的像素比例（%）
  鮮豔小色塊：飽和度 > BLOB_S、亮度 > BLOB_V，面積在 BLOB_AREA 之間的獨立色塊個數
  重點色相：鮮豔像素落在 12 等分色相裡，佔畫面 HUE_SHARE 以上的格數
  紫色佔比：色相在紫到洋紅（PURPLE_HUE）、帶一點顏色也不是黑的像素比例（%）；看主色有沒有離開原本的紫，不算雜亂
  平均亮度：0–255；看整格有沒有被壓暗
  窗光最亮值／平均：粉紅窗光色（不像霓虹那麼飽和、不是白燈或暖色招牌）連成一塊、至少 WINDOW_AREA 像素、形狀像窗的亮區（窗、櫥窗；雨棚與燈頭光暈不算），
    取最亮色版的第 99 百分位與平均（0 表示這一格沒有亮窗）；
    窗光過曝像素：同一批像素裡有色版到 250 以上的個數。窗光要照原本：不比修前同一格亮一成以上、不過曝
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
## 紫、洋紅到粉紅（窗光的粉與玫瑰）：PIL 的色相 0～255，約 250°～346°；飽和度與亮度門檻擋掉灰牆與暗部。
PURPLE_HUE = (178, 246)
PURPLE_S = 40
PURPLE_V = 28
## 修後的紫色佔比低於修前的這個比例就標出來（主色換掉了）。
PURPLE_KEEP = 0.8
## 窗光：色相在粉紅（0–255 的 HSV），飽和度在霓虹與白燈之間，夠亮，連成至少 WINDOW_AREA 像素（燈泡、燈頭的小亮點不算）。
## 形狀要像窗：外框長寬比不超過 WINDOW_ASPECT（雨棚條紋不算）、填滿外框至少 WINDOW_FILL；
## 碰到白熱燈芯（WINDOW_CORE_V 以上、幾乎沒有顏色）的是燈頭的光暈，不算窗。
WINDOW_HUE = (220, 250)
WINDOW_S = (40, 190)
WINDOW_V = 90
WINDOW_AREA = 400
WINDOW_ASPECT = 6.0
WINDOW_FILL = 0.5
WINDOW_CORE_V = 235
WINDOW_HOT = 250


def window_regions(rgb: np.ndarray, hsv: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """回傳（區塊標號圖, 每個標號是不是窗）。"""
    h, s, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    window = (h >= WINDOW_HUE[0]) & (h <= WINDOW_HUE[1]) & (s >= WINDOW_S[0]) & (s <= WINDOW_S[1]) & (v >= WINDOW_V)
    pieces, count = ndimage.label(window)
    sizes = np.bincount(pieces.ravel(), minlength=count + 1)
    keep = np.zeros(count + 1, bool)
    for i, box in enumerate(ndimage.find_objects(pieces), 1):
        tall, wide = box[0].stop - box[0].start, box[1].stop - box[1].start
        keep[i] = sizes[i] >= WINDOW_AREA and max(tall, wide) <= WINDOW_ASPECT * min(tall, wide) and sizes[i] >= WINDOW_FILL * tall * wide
    # ponytail: 整扇燒成白色的窗也會被當成燈芯排除；窗光色是粉紅、紅色版先滿，真的燒白之前過曝像素早就抓到了。
    core = ndimage.binary_dilation((s < WINDOW_S[0]) & (v >= WINDOW_CORE_V), iterations=3)
    keep[np.unique(pieces[core])] = False
    keep[0] = False
    return pieces, keep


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
    purple = (hsv[..., 0] >= PURPLE_HUE[0]) & (hsv[..., 0] <= PURPLE_HUE[1]) & (hsv[..., 1] > PURPLE_S) & (hsv[..., 2] > PURPLE_V)
    pieces, keep = window_regions(rgb, hsv)
    peak = rgb.max(axis=2)[keep[pieces]]
    return {
        "edges": round(float((grad > EDGE).mean() * 100.0), 1),
        "blobs": int(((areas >= BLOB_AREA[0]) & (areas <= BLOB_AREA[1])).sum()),
        "hues": int((hues >= HUE_SHARE * vivid.size).sum()),
        "purple": round(float(purple.mean() * 100.0), 1),
        "lum": round(float(lum.mean() * 255.0), 1),
        "window": int(np.percentile(peak, 99)) if peak.size else 0,
        "window_mean": int(peak.mean()) if peak.size else 0,
        "hot": int((peak >= WINDOW_HOT).sum()),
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


FIELDS = ("edges", "blobs", "hues", "purple", "lum", "window", "window_mean", "hot")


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
    assert {k: calm[k] for k in ("edges", "blobs", "hues", "purple", "window", "hot")} == {"edges": 0.0, "blobs": 0, "hues": 0, "purple": 0.0, "window": 0, "hot": 0}, calm
    assert measure(np.full((720, 1280, 3), (70, 45, 95), np.uint8), 0.7)["purple"] == 100.0, "紫牆應該整片算紫"
    soft, burnt, neon = wall.copy(), wall.copy(), wall.copy()
    soft[100:160, 100:140] = (150, 95, 115)   # 原本的灰粉紅窗
    burnt[100:160, 100:140] = (255, 150, 185)  # 調過頭的窗
    neon[100:160, 100:110] = (255, 20, 200)    # 霓虹燈管不算窗
    neon[300:340, 300:360] = (230, 170, 140)   # 暖色招牌不算窗
    neon[400:404, 400:404] = (255, 150, 185)   # 燈頭的小亮點不算窗
    neon[500:530, 600:960] = (200, 110, 150)   # 雨棚的長條不算窗
    neon[150:230, 700:800] = (220, 120, 170)   # 燈頭的光暈……
    neon[180:190, 740:760] = (255, 252, 250)   # ……中間是白熱的燈芯
    assert (measure(soft, 0.7)["window"], measure(soft, 0.7)["hot"]) == (150, 0), measure(soft, 0.7)
    assert (measure(burnt, 0.7)["window"], measure(burnt, 0.7)["hot"]) == (255, 2400), measure(burnt, 0.7)
    assert measure(neon, 0.7)["window"] == 0, measure(neon, 0.7)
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
    print("| 格子 | 邊緣密度 % | 鮮豔小色塊 | 重點色相 | 紫色佔比 % | 平均亮度 | 窗光最亮值 | 窗光平均 | 窗光過曝像素 |\n|---|---|---|---|---|---|---|---|---|")

    def cell(a, b, field="") -> str:
        if a is None:
            return f"{b}"
        lost = field == "purple" and a > 0 and b < a * PURPLE_KEEP
        return f"{a} → {b}" + ("（低於修前八成）" if lost else "")

    for key, view in now.items():
        prior = old.get(key, {})
        print(f"| {view['level']} {view['view']}（{view['note']}） | " + " | ".join(cell(prior.get(f), view[f], f) for f in FIELDS) + " |")
        if args.sheets and prior:
            sheet(args.compare, args.folder, key, args.sheets)
    for level in dict.fromkeys(v["level"] for v in now.values()):
        has_old = any(v["level"] == level for v in old.values())
        print(f"| **{level} 平均** | " + " | ".join(cell(round(mean(old, level, f), 1) if has_old else None, round(mean(now, level, f), 1)) for f in FIELDS) + " |")
    return 0


if __name__ == "__main__":
    sys.exit(main())
