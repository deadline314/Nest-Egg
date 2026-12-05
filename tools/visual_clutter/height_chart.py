#!/usr/bin/env python3
"""身高對照表與六項評分表（BG-124，判準見 design/22-living-scenes/PART_STANDARD.md）。

    python tools/visual_clutter/height_chart.py --views <輸出.json>                 # 給 capture.tscn --views= 用的站位
    python tools/visual_clutter/height_chart.py <截圖資料夾> --chart <輸出.jpg>     # 每一類部件和主角並排，遊戲大小、原尺寸
    python tools/visual_clutter/height_chart.py <截圖資料夾> --zoom <輸出資料夾>    # 每一件放大三倍，評分時看細節
    python tools/visual_clutter/height_chart.py --table <輸出.md>                   # 六項評分表

資料只有一份：data/staging/part_scores.json。box 是部件在關卡裡的範圍（世界像素 [左, 上, 寬, 高]），view 是哪一格站位，
want 是合理高度（主角身高 H 的倍數），marks 依序是六項：「過」「不過：原因」「—：原因」。
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

SCORES = Path("data/staging/part_scores.json")
STAND = 58.0      # 主角站立身高（世界像素）≈ 1.7 公尺
METRES = 1.7 / STAND
PAGE = 1900
GOOD, BAD, INK = (120, 220, 150), (255, 110, 110), (235, 235, 240)
ITEMS = ("1 精緻", "2 融入", "3 會動／有反應", "4 受光", "5 位置", "6 大小")


def font(size: int):
    for name in ("msjh.ttc", "NotoSansCJK-Regular.ttc", "NotoSansTC-Regular.otf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def size_text(part: dict) -> tuple[str, bool]:
    """「25 px・0.43 H・0.7 m」與大小是否在合理範圍。"""
    tall = part["box"][3]
    ratio = tall / STAND
    low, high = part.get("want", [0, 99])
    return f"{tall:.0f} px・{ratio:.2f} H・{tall * METRES:.2f} m", low <= ratio <= high


def to_screen(box: list, view: dict) -> list[float]:
    """世界座標換成 1280×720 截圖上的像素（視窗是畫布的兩倍）。"""
    ox, oy = view["origin"]
    s = view["scale"]
    x, y, w, h = box
    return [2 * (x * s + ox), 2 * (y * s + oy), 2 * ((x + w) * s + ox), 2 * ((y + h) * s + oy)]


def cells(level: str, spec: dict, folder: Path):
    shots = json.loads((folder / "views.json").read_text(encoding="utf-8"))
    at = {v["name"]: v["at"] for v in spec["views"]}
    for part in spec["parts"]:
        if "view" not in part:
            continue
        key = f"{level}__{part['view']}"
        image = Image.open(folder / f"{key}.png").convert("RGB")
        col, row = at[part["view"]]
        player = to_screen([(col + 0.5) * 16 - 14, row * 16 - STAND, 26, STAND], shots[key])
        yield part, image, player, to_screen(part["box"], shots[key])


def chart(level: str, spec: dict, folder: Path, out: Path) -> None:
    label, small = font(19), font(16)
    tiles = []
    for part, image, player, box in cells(level, spec, folder):
        left = int(max(0, min(player[0], box[0]) - 16))
        right = int(min(image.width, max(player[2], box[2]) + 16))
        top = int(max(0, min(player[1], box[1]) - 24))
        bottom = int(min(image.height, max(player[3], box[3]) + 14))
        text, fits = size_text(part)
        want = part.get("want")
        lines = [(part["name"], INK), (text, GOOD if fits else BAD)]
        if want:
            lines.append((f"應該 {want[0]}–{want[1]} H", INK))
        width = max(right - left, int(max(label.getlength(line) for line, _ in lines)) + 12)
        tile = Image.new("RGB", (width, bottom - top + 78), (22, 22, 28))
        tile.paste(image.crop((left, top, right, bottom)), (0, 78))
        draw = ImageDraw.Draw(tile)
        for i, (line, colour) in enumerate(lines):
            draw.text((6, 3 + i * 24), line, font=label if i == 0 else small, fill=colour)
        head = player[1] - top + 78
        for x in range(0, right - left, 12):  # 主角頭頂的高度
            draw.line([(x, head), (x + 6, head)], fill=(90, 200, 255))
        b = [box[0] - left, box[1] - top + 78, box[2] - left, box[3] - top + 78]
        draw.rectangle(b, outline=GOOD if fits else BAD)
        tiles.append(tile)
    rows: list[list[Image.Image]] = [[]]
    for tile in tiles:
        if rows[-1] and sum(t.width + 8 for t in rows[-1]) + tile.width > PAGE:
            rows.append([])
        rows[-1].append(tile)
    page = Image.new("RGB", (PAGE, sum(max(t.height for t in r) + 10 for r in rows) + 34), (40, 40, 48))
    ImageDraw.Draw(page).text((8, 5), "遊戲原尺寸（1280×720，沒有放大）。藍虛線＝主角頭頂（58 px＝1 H = 1.7 m）。紅框＝大小不合理，綠框＝合理。", font=small, fill=INK)
    y = 32
    for row in rows:
        x = 0
        tall = max(t.height for t in row)
        for tile in row:
            page.paste(tile, (x, y + tall - tile.height))
            x += tile.width + 8
        y += tall + 10
    out.parent.mkdir(parents=True, exist_ok=True)
    page.save(out, quality=88)


def zoom(level: str, spec: dict, folder: Path, out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    for i, (part, image, _player, box) in enumerate(cells(level, spec, folder)):
        pad = 28
        crop = image.crop((int(max(0, box[0] - pad)), int(max(0, box[1] - pad)), int(min(image.width, box[2] + pad)), int(min(image.height, box[3] + pad))))
        crop.resize((crop.width * 3, crop.height * 3), Image.NEAREST).save(out / f"{i:02d}_{part['id']}.png")


def table(level: str, spec: dict) -> str:
    lines = ["| 部件 | 高度 | " + " | ".join(ITEMS) + " |", "|---|---|" + "---|" * len(ITEMS)]
    fails = [0] * len(ITEMS)
    for part in spec["parts"]:
        marks = part["marks"]
        assert len(marks) == len(ITEMS), f"{level} {part['id']} 要有六項，現在 {len(marks)} 項"
        for i, mark in enumerate(marks):
            fails[i] += mark.startswith("不過")
        lines.append(f"| {part['name']} | {size_text(part)[0] if 'box' in part else '—'} | " + " | ".join(marks) + " |")
    lines.append("| **不過的件數** | " + f"共 {len(spec['parts'])} 類 | " + " | ".join(f"**{n}**" for n in fails) + " |")
    return "\n".join(lines) + "\n"


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("folder", nargs="?", type=Path)
    ap.add_argument("--level", default="ch1_street")
    ap.add_argument("--views", type=Path)
    ap.add_argument("--chart", type=Path)
    ap.add_argument("--zoom", type=Path)
    ap.add_argument("--table", type=Path)
    args = ap.parse_args()
    spec = json.loads(SCORES.read_text(encoding="utf-8"))[args.level]
    if args.views:
        args.views.write_text(json.dumps({args.level: spec["views"]}, ensure_ascii=False), encoding="utf-8")
    if args.table:
        args.table.write_text(table(args.level, spec), encoding="utf-8")
    if args.chart or args.zoom:
        if args.folder is None:
            ap.error("要給截圖資料夾")
        if args.chart:
            chart(args.level, spec, args.folder, args.chart)
        if args.zoom:
            zoom(args.level, spec, args.folder, args.zoom)


if __name__ == "__main__":
    main()
