"""把 stance_sheet 拍的站姿拼成新舊總覽：每格左邊是原本、右邊是現在。

用法：stance_sheet.py <輸出.jpg> <原本的資料夾> <現在的資料夾> <姿勢> <每列幾格> <每格高> [--feet] [敵人,敵人…]
--feet：只留腳附近那一段放大。敵人名稱取自 data/enemies 的 display_name。
"""
import re
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
FONT = "C:/Windows/Fonts/msjh.ttc"


def names():
    found = {}
    for path in [*ROOT.glob("data/enemies/*.tres"), *ROOT.glob("data/enemies/strike/*.tres")]:
        text = path.read_text(encoding="utf-8")
        got = [re.search(rf'^{key} = &?"(.*)"$', text, re.M) for key in ("id", "display_name")]
        if all(got):
            found[got[0][1]] = got[1][1]
    return found


def main():
    args = [a for a in sys.argv[1:] if a != "--feet"]
    feet = "--feet" in sys.argv
    out, old, new, pose, columns, height = args[0], Path(args[1]), Path(args[2]), args[3], int(args[4]), int(args[5])
    label = names()
    ids = args[6].split(",") if len(args) > 6 else sorted(p.name[: -len(pose) - 5] for p in new.glob(f"*_{pose}.png"))
    cells = []
    font = ImageFont.truetype(FONT, 20)
    for who in ids:
        pair = []
        for folder in (old, new):
            picture = Image.open(folder / f"{who}_{pose}.png").convert("RGB")
            if feet:
                w, h = picture.size
                picture = picture.crop((0, int(h * 0.62), w, h))
            pair.append(picture.resize((max(1, round(picture.width * height / picture.height)), height), Image.LANCZOS))
        cell = Image.new("RGB", (pair[0].width + pair[1].width + 4, height + 30), (18, 20, 24))
        cell.paste(pair[0], (0, 30))
        cell.paste(pair[1], (pair[0].width + 4, 30))
        draw = ImageDraw.Draw(cell)
        draw.text((4, 3), label.get(who, who), font=font, fill=(236, 238, 242))
        draw.text((pair[0].width - 46, 3), "原本", font=font, fill=(150, 156, 166))
        draw.text((cell.width - 46, 3), "現在", font=font, fill=(120, 220, 230))
        cells.append(cell)
    rows = [cells[i : i + columns] for i in range(0, len(cells), columns)]
    width = max(sum(c.width + 10 for c in row) for row in rows)
    sheet = Image.new("RGB", (width, (height + 40) * len(rows)), (8, 9, 12))
    for r, row in enumerate(rows):
        x = 0
        for cell in row:
            sheet.paste(cell, (x, r * (height + 40)))
            x += cell.width + 10
    sheet.save(out, quality=88)
    print(out, sheet.size)


main()
