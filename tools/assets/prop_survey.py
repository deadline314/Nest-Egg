#!/usr/bin/env python3
"""擺設總盤點（BG-124）：每一種實際用到的擺設量融合、真實尺寸、用在哪裡，並排成和主角等比例的大圖給人看。

    python tools/assets/prop_survey.py --json <輸出.json>            # 量測
    python tools/assets/prop_survey.py --sheets <資料夾>             # 每件和主角並排，由常見到少見
    python tools/assets/prop_survey.py --hits <資料夾>               # 判定範圍疊在圖上的總表
    python tools/assets/prop_survey.py --table design/22-living-scenes/PROP_SURVEY.md   # 總表，最該先修的在前面

只讀不改。數字用來排順序與找離群的，好不好看仍要看圖（PART_STANDARD.md）。
"""
from __future__ import annotations

import argparse
import glob
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
STAND = 58.0  # 主角站立身高（世界像素）
METRES = 1.7 / STAND
REALITY = ROOT / "data/environment/prop_reality.json"  # 每一種的真實高度、為什麼在這裡、動靜（人工判斷）
SIZE_SLACK = 0.15
SHAPES = ROOT / "data/environment/prop_shapes.json"  # 每一種擺設哪裡是實心的：子彈、刀只打得到這上面（PropImpact），跟著總表一起產生
SHAPE_MOST = 200  # 一邊最多幾格
IMPACTS = {"light": "打得壞、變暗", "bell": "會響、引人來看", "power": "冒火花、通到水裡", "puddle": "會導電", "water": "漏水", "steam": "噴蒸汽", "hang": "射斷掉下來",
           "glass": "玻璃碎", "wood": "木板破", "box": "紙箱破", "paper": "飛起一張紙", "metal": "鐵皮凹、掉屑", "stone": "掉石屑", "brick": "磚頭掉角", "tile": "磁磚破", "sand": "漏沙",
           "arc": "提早放電、照亮旁邊", "cloth": "凹一下彈回來、留個小洞", "swing": "整件晃、燈跟著晃", "screen": "那一台花掉，再打就黑",
           "vapor": "冒一口熱氣", "hot": "火星跳、火光晃", "loose": "跳一下、小東西掉下來", "liquid": "濺出來、流一小段", "oil": "漏一小段油", "plant": "掉葉子", "surge": "冒火花、暗一下再亮",
           "tip": "打久了慢慢傾斜、倒下", "unhook": "先掉一邊掛著晃，再打才落地"}
# 是什麼做的（BG-151，prop_reality.json 的 made_of，一件可以有兩種）：反應照這個鋪，每一種擺設都要寫。none＝印在牆上地上的痕跡，或坐著的人。
MADE_OF = {"power": "通電", "glass": "玻璃", "metal": "金屬", "wood": "木頭", "cloth": "布", "paper": "紙", "water": "水", "steam": "蒸氣", "hot": "會發熱", "hanging": "吊掛",
           "loose": "鬆動的小東西", "screen": "螢幕", "liquid": "液體容器", "plant": "植物", "stone": "石頭水泥", "none": "沒有反應"}
KINDS = {"moves": "自己會動", "reacts": "碰到有反應", "used": "可以互動", "still": "靜止"}


def props() -> dict[str, dict]:
    found = {}
    for path in glob.glob(str(ROOT / "data/environment/**/*.tres"), recursive=True):
        text = Path(path).read_text(encoding="utf-8", errors="ignore")
        if 'script_class="PropData"' not in text:
            continue
        def get(pattern: str, default: str = "") -> str:
            m = re.search(pattern, text, re.M)
            return m.group(1) if m else default
        size = [float(v) for v in get(r"^size = Vector2\(([^)]*)\)", "16, 16").split(",")]
        found[get(r'^id = &"([^"]*)"')] = {
            "file": Path(path).relative_to(ROOT).as_posix(), "name": get(r'^display_name = "([^"]*)"'), "texture": get(r'^texture = "res://([^"]*)"'), "size": size,
            "wall_shadow": "wall_shadow = true" in text, "impacts": re.findall(r'"([^"]+)"', get(r"^impacts = PackedStringArray\(([^)]*)\)")), "light": float(get(r"^light_radius = ([0-9.]+)", "0")) > 0,
            "sways": bool(re.search(r"^(sway|nudge|sway_parts) = ", text, re.M))}
    return found


def midground(level: dict) -> list[str]:
    """中景擺的：指定位置的（at），或沒有指定時由遊戲在 pieces 裡輪流擺的。"""
    spec = level.get("midground") or {}
    return [item[0] for item in spec["at"]] if "at" in spec else list(spec.get("pieces", []))


def reacting() -> dict[str, set[str]]:
    """打起來有反應的區域（LevelData.scenery_reacts，BG-147）：區域 → 用到的擺設。"""
    found = {}
    for path in glob.glob(str(ROOT / "data/levels/ch*.tres")):
        text = Path(path).read_text(encoding="utf-8")
        if re.search(r"^scenery_reacts = true", text, re.M):
            level = json.loads((ROOT / re.search(r'^layout_path = "res://([^"]+)"', text, re.M).group(1)).read_text(encoding="utf-8"))
            found[Path(path).stem] = {entry["id"] for entry in level.get("props", [])} | set(midground(level))
    return found


def placements() -> tuple[Counter, dict, dict]:
    count, chapters, supports = Counter(), defaultdict(set), defaultdict(Counter)
    for path in glob.glob(str(ROOT / "data/levels/ch*_map.json")):
        level = json.loads(Path(path).read_text(encoding="utf-8"))
        for prop in midground(level):
            count[prop] += 1
            chapters[prop].add(Path(path).name[2])
        for entry in level.get("props", []):
            count[entry["id"]] += 1
            chapters[entry["id"]].add(Path(path).name[2])
            supports[entry["id"]][entry.get("support", "ground" if "y" not in entry else "row")] += 1
    return count, chapters, supports


def picture(texture: str) -> Image.Image:
    """擺設的圖；圖集裡的一塊（AtlasTexture）照 region 裁下來。"""
    path = ROOT / texture
    if path.suffix != ".tres":
        return Image.open(path).convert("RGBA")
    text = path.read_text(encoding="utf-8")
    source = re.search(r'path="res://([^"]+)"', text).group(1)
    x, y, w, h = (float(v) for v in re.search(r"^region = Rect2\(([^)]*)\)", text, re.M).group(1).split(","))
    return Image.open(ROOT / source).convert("RGBA").crop((int(x), int(y), int(x + w), int(y + h)))


def measure(texture: str, size: list[float]) -> dict:
    """融合的五個數字：像素密度、外框線有多暗、亮度、飽和度、白邊比例，加上被切斷的邊。"""
    img = np.asarray(picture(texture)).astype(np.float32) / 255
    alpha, rgb = img[..., 3], img[..., :3]
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    density = img.shape[0] / size[1]
    solid = alpha > 0.5
    if solid.sum() < 50:
        return {"density": round(density, 1)}
    line = max(1, round(density * 0.5))  # 半個世界像素寬的外圈
    depth = ndimage.distance_transform_edt(np.pad(solid, 1))[1:-1, 1:-1]
    ring, inner = solid & (depth <= line), solid & (depth > line * 4)
    if inner.sum() < 50:
        inner = solid
    body = float(np.median(lum[inner]))
    sat = (rgb.max(-1) - rgb.min(-1)) / np.maximum(rgb.max(-1), 1e-3)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    purple = ring & (r > g * 1.35) & (b > g * 1.35) & (lum > 0.08)
    cut = {side: float(solid[idx].mean()) for side, idx in
           (("top", np.s_[0]), ("left", np.s_[:, 0]), ("right", np.s_[:, -1]))}
    return {"density": round(density, 1), "outline": round(float(np.median(lum[ring])) / max(body, 0.02), 2), "lum": round(float(lum[solid].mean()), 3),
            "sat": round(float(sat[solid & (lum > 0.05)].mean()) if (solid & (lum > 0.05)).any() else 0, 2),
            "bright_edge": round(float((lum[ring] > max(0.45, body * 1.8)).mean()), 3), "purple_edge": round(float(purple.sum() / ring.sum()), 3),
            "cut": [k for k, v in cut.items() if v > 0.6]}


def cells(texture: str, size: list[float]) -> tuple[np.ndarray, np.ndarray]:
    """一格一個世界像素。第一張：一格裡四成以上不透明就是實心（細的線、桿子也算）；第二張：實心、而且旁邊沒有畫成黑色的縫或空隙，彈孔只留在這上面。"""
    img = np.asarray(picture(texture)).astype(np.float32) / 255
    solid = img[..., 3] > 0.5
    lum = img[..., :3] @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    gap = solid & (lum < min(0.075, 0.3 * float(np.median(lum[solid])) if solid.any() else 0.0))
    high, wide = (min(max(round(v), 1), SHAPE_MOST) for v in (size[1], size[0]))
    def shrink(mask: np.ndarray) -> np.ndarray:
        rows, cols = (np.linspace(0, n, k + 1).round().astype(int) for n, k in zip(mask.shape, (high, wide)))
        total = np.pad(mask.astype(np.float64).cumsum(0).cumsum(1), ((1, 0), (1, 0)))
        low, right = np.maximum(rows[1:], rows[:-1] + 1).clip(max=mask.shape[0]), np.maximum(cols[1:], cols[:-1] + 1).clip(max=mask.shape[1])
        top, left = np.minimum(rows[:-1], low - 1), np.minimum(cols[:-1], right - 1)
        return (total[np.ix_(low, right)] - total[np.ix_(top, right)] - total[np.ix_(low, left)] + total[np.ix_(top, left)]) / np.outer(low - top, right - left)
    whole = shrink(solid) >= 0.4
    return whole, whole & (ndimage.uniform_filter(shrink(gap), 2, mode="nearest") < 0.18)


def shape(texture: str, size: list[float]) -> str:
    """寫成「寬,高:十六進位」：一列接一列、每個位元一格，先是輪廓，再是扣掉縫的。"""
    whole, bare = cells(texture, size)
    return f"{whole.shape[1]},{whole.shape[0]}:" + np.packbits(np.concatenate([whole.ravel(), bare.ravel()])).tobytes().hex()


def outlines(rows: list[dict], folder: Path, scale: int = 3, page: int = 1860) -> None:
    """判定範圍疊在圖上（NE-662）：亮的是打得到的地方，紅線是它的邊。"""
    folder.mkdir(parents=True, exist_ok=True)
    x = y = row_h = index = 0
    canvas = Image.new("RGB", (page, page), (44, 48, 56))
    for row in rows:
        w, h = max(int(row["size"][0] * scale), 1), max(int(row["size"][1] * scale), 1)
        if x + w + 10 > page:
            x, y, row_h = 0, y + row_h + 22, 0
        if y + h + 22 > page:
            canvas.save(folder / f"hits_{index:02d}.jpg", quality=86)
            index, x, y, row_h, canvas = index + 1, 0, 0, 0, Image.new("RGB", (page, page), (44, 48, 56))
        art = picture(row["texture"]).resize((w, h), Image.LANCZOS)
        canvas.paste(art, (x + 4, y + 4), art)
        mask = np.asarray(Image.fromarray(cells(row["texture"], row["size"])[0]).resize((w, h), Image.NEAREST))
        edge = mask & ~ndimage.binary_erosion(np.pad(mask, 1))[1:-1, 1:-1]
        canvas.paste((255, 60, 50), (x + 4, y + 4), Image.fromarray((edge * 255).astype(np.uint8)))
        ImageDraw.Draw(canvas).text((x + 4, y + h + 6), row["id"].split("__")[-1][:max(w // 6, 8)], fill=(200, 205, 190))
        x, row_h = x + max(w, 50) + 12, max(row_h, h)
    canvas.save(folder / f"hits_{index:02d}.jpg", quality=86)


def sheets(rows: list[dict], folder: Path, scale: int = 3, page: int = 1860) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    x = y = row_h = 0
    index, canvas = 0, None
    def flush():
        nonlocal index, canvas
        if canvas is not None:
            canvas.save(folder / f"props_{index:02d}.png")
            index += 1
        canvas = None
    for number, row in enumerate(rows):
        w, h = int(row["size"][0] * scale), int(row["size"][1] * scale)
        cell_w, cell_h = max(w, 150) + 60, max(h, int(STAND * scale)) + 34
        if x + cell_w > page:
            x, y, row_h = 0, y + row_h, 0
        if canvas is None or y + cell_h > page:
            flush()
            canvas, x, y, row_h = Image.new("RGB", (page, page), (74, 80, 92)), 0, 0, 0
        draw, base = ImageDraw.Draw(canvas), y + cell_h - 30
        stand = STAND * scale
        draw.ellipse([x + 6, base - stand, x + 30, base - stand + 26], fill=(180, 190, 205))
        draw.rectangle([x + 8, base - stand + 28, x + 28, base], fill=(150, 160, 178))
        art = picture(row["texture"]).resize((max(w, 1), max(h, 1)), Image.LANCZOS)
        canvas.paste(art, (x + 42, base - h), art)
        draw.text((x + 4, base + 3), f"{number} {row['id'].split('__')[-1][:26]} x{row['count']} {row['metres']}m", fill=(240, 240, 200))
        x, row_h = x + cell_w, max(row_h, cell_h)
    flush()


def problems(row: dict, truth: dict) -> list[tuple[int, str]]:
    """這一種還有哪些問題；每個問題帶嚴重度，乘上出現次數就是修的順序。"""
    found = []
    ratio = row["metres"] / truth["m"]
    if abs(ratio - 1) > SIZE_SLACK:
        found.append((4 if not 0.7 < ratio < 1.4 else 3, f"大小：現在 {row['metres']} 公尺，應該 {truth['m']} 公尺"))
    if row.get("bright_edge", 0) > 0.15:
        found.append((2 if row["bright_edge"] > 0.25 else 1, f"白邊：外圈 {row['bright_edge']:.0%} 是亮的"))
    if row.get("purple_edge", 0) > 0.1:
        found.append((1, "紫邊"))
    if row.get("sat", 0) > 0.6:
        found.append((1, "顏色比場景鮮豔"))
    if "todo" in truth:
        found.append((2, f"該動沒動：{truth['todo']}"))
    return found


def unclassified(truths: dict, ids) -> list[str]:
    """沒有寫是什麼做的，或寫了不認得的種類。"""
    return [i for i in ids if not (kinds := truths.get(i, {}).get("made_of")) or not set(kinds) <= set(MADE_OF)]


def table(rows: list[dict], truths: dict) -> str:
    judged = [(row, problems(row, truths[row["id"]])) for row in rows]
    ranked = sorted(((sum(p[0] for p in found) * row["count"], row, found) for row, found in judged), key=lambda t: -t[0])
    out = ["# 擺設總盤點（BG-124，自動產生）", "",
           "`python tools/assets/prop_survey.py --table design/22-living-scenes/PROP_SURVEY.md` 產生。人工判斷的部分（真實高度、為什麼在這裡、動靜）在 `data/environment/prop_reality.json`。",
           "大小以主角站立 58 像素＝1.7 公尺換算；差 15% 以上算不對。順序是「出現次數 × 嚴重度」。只列關卡裡擺的；只出現在過場舞台的（約三十種）不在這張表。",
           "「白邊」與「鮮豔」量的是原圖：關卡裡畫出來時共用的融合處理已經收掉（prop_blend），留在表上是因為過場舞台直接用原圖，也是之後要重畫哪幾件的線索。", "",
           f"共 {len(rows)} 種、{sum(r['count'] for r in rows)} 件，有問題的 {sum(1 for t in ranked if t[0])} 種：大小不對 "
           f"{sum(1 for t in ranked if any(p[1].startswith('大小') for p in t[2]))}、有白邊 {sum(1 for t in ranked if any(p[1].startswith('白邊') for p in t[2]))}、"
           f"該動沒動 {sum(1 for t in ranked if any(p[1].startswith('該動') for p in t[2]))}。動靜分類："
           + "、".join(f"{label} {sum(1 for r in rows if truths[r['id']]['kind'] == key)}" for key, label in KINDS.items()) + "。", "",
           "「誰放的、平常拿來做什麼、打起來會怎樣」三欄（BG-147）目前填完第一章的街道與倉庫，其他章整理到的時候填；答不出誰放的就拿掉。", "",
           "| 分數 | 擺設 | 次數（章） | 問題 | 真實高度 | 為什麼在這裡 | 動靜 | 是什麼做的 | 誰放的 | 平常拿來做什麼 | 打起來會怎樣 |", "|---|---|---|---|---|---|---|---|---|---|---|"]
    for score, row, found in ranked:
        truth = truths[row["id"]]
        out.append(f"| {score or '—'} | {row['name']} `{row['id']}` | {row['count']}（{'、'.join(row['chapters'])}） | {'；'.join(p[1] for p in found) or '—'} | "
                   f"{truth['m']} | {truth['why']} | {KINDS[truth['kind']]}{'：' + truth['note'] if 'note' in truth else ''} | "
                   f"{'、'.join(MADE_OF[k] for k in truth['made_of'])} | {truth.get('who', '')} | {truth.get('use', '')} | {'、'.join(IMPACTS[k] for k in row['impacts']) or truth.get('no_impact', '')} |")
    return "\n".join(out) + "\n"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", default="")
    ap.add_argument("--sheets", default="")
    ap.add_argument("--hits", default="")
    ap.add_argument("--table", default="")
    args = ap.parse_args()
    data, (count, chapters, supports) = props(), placements()
    rows = []
    for prop, times in count.most_common():
        entry = data.get(prop)
        if entry is None or not (ROOT / entry["texture"]).exists():
            print(f"[prop_survey] {prop}：沒有資料或貼圖", file=sys.stderr)
            continue
        rows.append({"id": prop, **entry, "count": times, "chapters": sorted(chapters[prop]), "supports": dict(supports[prop]),
                     "metres": round(entry["size"][1] * METRES, 2), **measure(entry["texture"], entry["size"])})
    if args.json:
        Path(args.json).write_text(json.dumps(rows, ensure_ascii=False, indent=1), encoding="utf-8")
    if args.sheets:
        sheets(rows, Path(args.sheets))
    if args.hits:
        outlines([r for r in rows if r["impacts"] or r["sways"]], Path(args.hits))
    if args.table:
        truths = json.loads(REALITY.read_text(encoding="utf-8"))
        missing = [r["id"] for r in rows if r["id"] not in truths]
        if missing:
            print(f"[prop_survey] {REALITY.name} 還沒有寫：{'、'.join(missing)}", file=sys.stderr)
            return 1
        if unsorted := unclassified(truths, [r["id"] for r in rows]):
            print(f"[prop_survey] {REALITY.name} 的 made_of 要寫是什麼做的（{'、'.join(MADE_OF)}）：{'、'.join(unsorted)}", file=sys.stderr)
            return 1
        (ROOT / args.table).write_text(table(rows, truths), encoding="utf-8", newline="\n")
        shapes = {i: shape(entry["texture"], entry["size"]) for i, entry in sorted(data.items()) if (entry["impacts"] or entry["sways"]) and (ROOT / entry["texture"]).exists()}
        SHAPES.write_text(json.dumps(shapes, indent=0) + "\n", encoding="utf-8", newline="\n")
    print(f"[prop_survey] {len(rows)} 種、{sum(r['count'] for r in rows)} 件")
    return 0


if __name__ == "__main__":
    sys.exit(main())
