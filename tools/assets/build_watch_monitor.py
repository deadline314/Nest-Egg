#!/usr/bin/env python3
"""把 --scenario=watch_monitor 拍的一張張畫面拼成監視螢幕用的貼圖（ST-90 的 5-2）：黑白、有掃描線、每格 120×90。

用法：python tools/assets/build_watch_monitor.py <放 frame_*.png 的資料夾>
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "art/props/watch_monitor/walk.png"
CELL = (120, 90)
COLUMNS = 12


def frame(path: Path) -> Image.Image:
    picture = ImageOps.grayscale(Image.open(path).convert("RGB")).resize(CELL, Image.Resampling.LANCZOS)
    picture = picture.point(lambda value: max(4, min(235, int(value * 3.4) - 24)))   # 螢幕自己會亮，暗的地方要夠暗才看得出人
    lines = Image.new("L", CELL, 255)
    for y in range(0, CELL[1], 3):
        ImageDraw.Draw(lines).line((0, y, CELL[0], y), fill=205)
    return Image.composite(picture, Image.new("L", CELL, 0), lines)


def build(folder: Path) -> tuple[Image.Image, int]:
    paths = sorted(folder.rglob("frame_*.png"))
    if not paths:
        raise SystemExit(f"{folder} 裡沒有 frame_*.png")
    rows = -(-len(paths) // COLUMNS)
    sheet = Image.new("L", (CELL[0] * COLUMNS, CELL[1] * rows))
    for index, path in enumerate(paths):
        sheet.paste(frame(path), (index % COLUMNS * CELL[0], index // COLUMNS * CELL[1]))
    return sheet, len(paths)


if __name__ == "__main__":
    picture, count = build(Path(sys.argv[1]))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    picture.save(OUT)
    print(f"{OUT.relative_to(ROOT)}：{count} 格，{COLUMNS}×{picture.height // CELL[1]}")
