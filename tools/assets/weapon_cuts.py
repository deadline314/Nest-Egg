"""武器大圖拆開時哪些邊是切面（NE-614）：讀 data/ui/loadout_stage.json 的接縫和大圖的透明度，寫 data/ui/weapon_cuts.json。
用法：python tools/assets/weapon_cuts.py；改過接縫或大圖以後重跑。--check 只比對，不一樣就失敗。
每一筆 [x1, y1, x2, y2, 往外的方向 dx, dy, 出插榫的位置, 接的位置, 有沒有插榫]；位置空字串是槍身，往旁邊滑開的切面沒有插榫。"""
import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "data/ui/weapon_cuts.json"
SOLID, INSIDE, SHORT = 200, 4, 18


def owner_at(seams, x, y):
    found = ""
    for slot, seam in seams.items():
        if any(r[0] <= x < r[2] and r[1] <= y < r[3] for r in seam["rects"]):
            found = slot
    return found


def cuts_of(seams, alpha):
    width, height = alpha.size
    px = alpha.load()
    lines = {(axis, r[k]) for s in seams.values() for r in s["rects"] for axis, k in ((0, 0), (0, 2), (1, 1), (1, 3))}
    found = []
    for axis, at in sorted(lines):
        if not INSIDE < at < alpha.size[axis] - INSIDE:
            continue
        run = None
        for t in range((height if axis == 0 else width) + 1):
            pair = None
            if t < (height if axis == 0 else width):
                before, after = ((at - INSIDE, t), (at + INSIDE - 1, t)) if axis == 0 else ((t, at - INSIDE), (t, at + INSIDE - 1))
                if px[before] > SOLID and px[after] > SOLID:
                    names = owner_at(seams, *before), owner_at(seams, *after)
                    pair = names if names[0] != names[1] else None
            if run and run[0] != pair:
                if t - run[1] >= SHORT:
                    found.append(cut(axis, at, run[1], t, *run[0], seams))
                run = None
            if pair and not run:
                run = (pair, t)
    return found


def cut(axis, at, start, end, before, after, seams):
    """直的切面由左邊那塊出插榫（刀身例外，刀莖在刀上）；橫的由下面那塊往上卡。"""
    forward = axis == 0 and after != "blade"
    way = 1 if forward else -1
    giver, taker = (before, after) if forward else (after, before)
    slides = [seams[s]["slide"] for s in (giver, taker) if s]
    tongue = any(abs(s[axis]) > abs(s[1 - axis]) for s in slides)
    ends = [at, start, at, end] if axis == 0 else [start, at, end, at]
    return ends + ([way, 0] if axis == 0 else [0, way]) + [giver, taker, tongue]


def main():
    weapons = json.loads((ROOT / "data/ui/loadout_stage.json").read_text(encoding="utf8"))["weapons"]
    rows = []
    for name, seams in weapons.items():
        with Image.open(ROOT / f"art/items/menu/{name}.png") as image:
            cuts = cuts_of(seams, image.convert("RGBA").getchannel("A"))
        rows.append(f'\t"{name}": [\n' + ",\n".join("\t\t" + json.dumps(c) for c in cuts) + "\n\t]")
    text = '{\n\t"_doc": "tools/assets/weapon_cuts.py 算出來的，不要手改",\n' + ",\n".join(rows) + "\n}\n"
    if "--check" in sys.argv:
        if OUT.read_text(encoding="utf8") != text:
            sys.exit("[weapon_cuts] data/ui/weapon_cuts.json 和接縫對不上，重跑 python tools/assets/weapon_cuts.py")
        return
    OUT.write_text(text, encoding="utf8", newline="\n")
    print({n: len(json.loads("{" + r + "}")[n]) for n, r in zip(weapons, rows)})


main()
