#!/usr/bin/env python3
"""把會躺倒在地的角色每個身體零件的外輪廓（凸包）寫進 art/rigs/body_outlines.json。

倒地時要知道身體每一段離骨頭多厚（臉朝下是肚子那一側、仰躺是背那一側），遊戲裡讀貼圖像素太慢，所以先算好。
角色清單由 art/motion/*.json 決定：death.keys.set 有值（共用倒法）的都要。重切零件圖之後重跑一次：

    python tools/art/build_body_outlines.py
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "art/rigs/body_outlines.json"
SOLID = 128  # 不透明度到這裡才算身體，邊緣的柔邊不算
HELD = {"riot_shield"}  # 手上拿的，不是身體
TOLERANCE = 3.0  # 少於這麼多貼圖像素的小凸起併進直線（換到畫面上約 0.15 像素），點少每格才算得快


def cross(o, a, b):
    return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])


def hull(points):
    """Andrew monotone chain。"""
    points = sorted(set(points))
    if len(points) < 3:
        return points
    halves = []
    for run in (points, points[::-1]):
        half = []
        for p in run:
            while len(half) > 1 and cross(half[-2], half[-1], p) <= 0:
                half.pop()
            half.append(p)
        halves += half[:-1]
    return halves


def simplify(points):
    points = list(points)
    while len(points) > 4:
        cut = []
        for i, p in enumerate(points):
            a, b = points[i - 1], points[(i + 1) % len(points)]
            cut.append(abs(cross(a, b, p)) / max(1e-6, float(np.hypot(b[0] - a[0], b[1] - a[1]))))
        i = int(np.argmin(cut))
        if cut[i] > TOLERANCE:
            break
        points.pop(i)
    return points


def outline(path):
    alpha = np.asarray(Image.open(path).convert("RGBA"))[..., 3] >= SOLID
    corners = []
    for y in np.nonzero(alpha.any(1))[0]:
        row = np.nonzero(alpha[y])[0]
        for x in (int(row[0]), int(row[-1]) + 1):
            corners += [(x, int(y)), (x, int(y) + 1)]
    return [list(p) for p in simplify(hull(corners))]


def build():
    result = {}
    for motion in sorted((ROOT / "art/motion").glob("*.json")):
        keys = json.loads(motion.read_text(encoding="utf8")).get("death", {}).get("keys", {})
        folder = ROOT / "art/characters" / motion.stem
        if not (isinstance(keys, dict) and "set" in keys and (folder / "character.json").exists()):
            continue
        skin = json.loads((folder / "character.json").read_text(encoding="utf8"))
        used = sorted({p["texture"] for p in skin["parts"]} - HELD)
        result[motion.stem] = {
            name: {"size": skin["textures"][name]["size"], "hull": outline(folder / skin["textures"][name]["file"])}
            for name in used
        }
    return result


if __name__ == "__main__":
    data = build()
    lines = []
    for skin_id, parts in data.items():
        rows = ",\n".join("\t\t%s: %s" % (json.dumps(n), json.dumps(v, separators=(",", ":"))) for n, v in parts.items())
        lines.append('\t"%s": {\n%s\n\t}' % (skin_id, rows))
    note = "角色每個身體零件的外輪廓（貼圖像素），倒地貼地用。由 tools/art/build_body_outlines.py 產生，不要手改。"
    OUT.write_text('{\n\t"description": "%s",\n%s\n}\n' % (note, ",\n".join(lines)), encoding="utf8", newline="\n")
    print("skins %d, points %d" % (len(data), sum(len(p["hull"]) for s in data.values() for p in s.values())))
