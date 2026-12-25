#!/usr/bin/env python3
"""把一張地圖每個站得上去的東西圈起來，寫「是什麼、為什麼在這裡」（BG-163 的驗收圖）。

用法：python tools/level/label_stands.py <stands 情境的截圖資料夾> <輸出.jpg>
截圖：python tools/remote_run.py shot --scenario=stands --level=ch5_back_alley
"""
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
WIDTH, TILE, GOLD = 1920, 16, (255, 196, 66)


def things(level):
    """[(世界座標的框, 名稱, 為什麼)]，由左到右；沒寫是什麼的平台也列出來，標「沒寫」。"""
    data = json.loads((ROOT / f"data/levels/{level}_map.json").read_text(encoding="utf-8"))
    kinds = json.loads((ROOT / "data/environment/stands.json").read_text(encoding="utf-8"))["kinds"]
    found = []
    for stand in data.get("stands", []):
        kind = kinds[stand["kind"]]
        if kind.get("hold") != "beam":
            found.append(((stand["x0"] * TILE, stand["y"] * TILE, (stand["x1"] + 1) * TILE, stand["y"] * TILE + kind["height"]), kind["name"], stand["why"]))
    for slope in data.get("slopes", []):
        found.append(((slope["x0"] * TILE, min(slope["y0"], slope["y1"]) * TILE, (slope["x1"] + 1) * TILE, max(slope["y0"], slope["y1"]) * TILE), kinds[slope["kind"]]["name"] if "kind" in slope else "斜坡", slope["why"]))
    return sorted(found)


def font(size):
    for name in ("C:/Windows/Fonts/msjh.ttc", "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc"):
        if Path(name).exists():
            return ImageFont.truetype(name, size)
    return ImageFont.load_default(size)


def main(folder, out):
    folder = Path(folder)
    info = json.loads((folder / "strips.json").read_text(encoding="utf-8"))
    everything, number, rows = things(info["level"]), 0, []
    for strip in info["strips"]:
        picture = Image.open(folder / strip["file"]).convert("RGB")
        scale = WIDTH / strip["width"]
        picture = picture.resize((WIDTH, round(picture.height * WIDTH / picture.width)), Image.LANCZOS)
        pen, lines = ImageDraw.Draw(picture), []
        for entry in list(everything):
            (x0, y0, x1, y1), name, why = entry
            if not strip["x"] <= (x0 + x1) / 2 < strip["x"] + strip["width"]:
                continue
            everything.remove(entry)
            number += 1
            box = [(x0 - strip["x"]) * scale - 4, (y0 - strip["y"]) * scale - 4, (x1 - strip["x"]) * scale + 4, (y1 - strip["y"]) * scale + 4]
            pen.rounded_rectangle(box, 10, outline=GOLD, width=3)
            middle, top = (box[0] + box[2]) / 2, box[1] - 20
            pen.ellipse([middle - 18, top - 18, middle + 18, top + 18], fill=GOLD)
            pen.text((middle, top), str(number), font=font(22), fill=(20, 20, 20), anchor="mm")
            lines.append(f"{number}　{name}：{why}")
        rows.append((picture, lines))
    assert info.get("some") or not everything, f"沒拍到：{everything}"
    tall = [(len(lines) + 1) // 2 * 38 + 24 for _, lines in rows]
    sheet = Image.new("RGB", (WIDTH, sum(p.height for p, _ in rows) + sum(tall)), (18, 19, 24))
    pen, y = ImageDraw.Draw(sheet), 0
    for (picture, lines), space in zip(rows, tall):
        sheet.paste(picture, (0, y))
        half = (len(lines) + 1) // 2
        for i, line in enumerate(lines):
            pen.text((24 + i // half * 960, y + picture.height + 12 + i % half * 38), line, font=font(24), fill=(230, 230, 234))
        y += picture.height + space
    sheet.save(out, quality=88)
    print(out, sheet.size, f"{number} 樣")


if __name__ == "__main__":
    main(*sys.argv[1:3])
