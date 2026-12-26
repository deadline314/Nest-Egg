"""把 melee_key_poses.gd 匯出的關鍵姿勢畫成兩張圖：<開頭>-color.png 與 <開頭>-shape.png（剪影）。

用法：python tools/melee_key_poses.py <零件 json> <圖檔開頭> [每像素倍率，預設 4] [左,上,右,下]
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).parent))
import motion_atlas as atlas  # noqa: E402

BOX = (-50.0, -90.0, 58.0, 7.0)  # 每一格拍的範圍：腳底中心是原點，世界像素；第四個參數可以改
GAP = 22  # 每一格下面寫名稱的高度


def cell(pose: dict, k: float):
    canvas = atlas.Canvas([], scale=k)
    canvas.origin = np.array([BOX[0] - pose["x"], BOX[1] - pose.get("y", 0.0)])
    canvas.w, canvas.h = int((BOX[2] - BOX[0]) * k), int((BOX[3] - BOX[1]) * k)
    color = np.full((canvas.h, canvas.w, 3), (74, 82, 96), np.uint8)
    shape = np.full((canvas.h, canvas.w), 232, np.uint8)
    for part in sorted(pose["parts"], key=lambda p: tuple(p["z"])):
        paint = color.copy()
        mask = atlas.raster_part(part, canvas, paint)
        color[mask] = np.clip(paint[mask] * np.array(part["tint"]) * 1.25, 0, 255)
        shape[mask] = 18
    floor = int(-BOX[1] * k)
    color[floor:floor + 2] = (140, 150, 165)
    shape[floor:floor + 2] = 120
    pictures = Image.fromarray(color), Image.fromarray(shape).convert("RGB")
    at = lambda p: ((p[0] + pose["x"] - BOX[0]) * k, (p[1] + pose.get("y", 0.0) - BOX[1]) * k)
    for picture, ink in zip(pictures, ((255, 60, 150), (18, 18, 18))):  # 鞭身與子彈
        draw = ImageDraw.Draw(picture)
        if pose.get("whip"):
            draw.line([at(p) for p in pose["whip"]], fill=ink, width=int(k * 0.9))
        for dot in pose.get("dots", []):
            x, y = at(dot)
            draw.ellipse((x - 2 * k, y - 2 * k, x + 2 * k, y + 2 * k), fill=(255, 210, 60))
    return pictures


def main() -> None:
    rows = json.loads(Path(sys.argv[1]).read_text(encoding="utf8"))
    k = float(sys.argv[3]) if len(sys.argv) > 3 else 4.0
    if len(sys.argv) > 4:
        global BOX
        BOX = tuple(float(v) for v in sys.argv[4].split(","))
    w, h = int((BOX[2] - BOX[0]) * k), int((BOX[3] - BOX[1]) * k) + GAP
    size = (w * max(len(r) for r in rows), h * len(rows))
    sheets = [Image.new("RGB", size, "white"), Image.new("RGB", size, "white")]
    font = ImageFont.truetype("msjh.ttc", 15)
    for y, row in enumerate(rows):
        for x, pose in enumerate(row):
            for sheet, image in zip(sheets, cell(pose, k)):
                sheet.paste(image, (x * w, y * h))
                ImageDraw.Draw(sheet).text((x * w + 6, (y + 1) * h - GAP + 1), f"{x + 1}. {pose['name']}", (20, 20, 20), font)
    for sheet, kind in zip(sheets, ("color", "shape")):
        sheet.save(f"{sys.argv[2]}-{kind}.png")


if __name__ == "__main__":
    main()
