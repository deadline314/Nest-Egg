"""把電擊犬、監視蜂、偽裝箱、抽水巡檢器的整張圖切開（NE-659）：倒下時頭、腿、箱蓋、輪子才能各自垂下或掉落。

只搬原圖的像素，不重畫：站著的樣子和切開之前逐像素相同（--check 會比）。法線圖用同一組遮罩一起切。
原圖放在 art_src/creatures/<id>/whole/，第一次執行時從遊戲資料夾複製過去。
用法：python art_src/creatures/split_parts.py [--check] [敵人 …]
"""
from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
WORLD = 0.25  # 貼圖像素 → 世界像素
Z = {"body": 0}
# 每一片：範圍（貼圖像素）、關節、圖層；joint_keep＝關節周圍多少像素兩邊都留，轉開時不露縫
SPLITS = {
    "shock_hound": {"from": "body", "joint_keep": 4.0, "pieces": {
        "leg_far_back": ([(48, 36), (49, 44), (36, 47), (43, 63), (32, 63), (27, 49), (27, 43), (36, 36)], (43, 38), -1),
        "leg_far_front": ([(81, 38), (88, 37), (90, 44), (93, 51), (98, 58), (98, 63), (89, 63), (87, 50), (82, 45)], (87, 41), -1),
        "leg_near_back": ([(0, 38), (10, 32), (23, 32), (28, 38), (26, 43), (12, 45), (9, 50), (11, 63), (0, 63)], (23, 37), 1),
        "leg_near_front": ([(89, 38), (93, 38), (103, 55), (114, 60), (114, 63), (98, 63), (98, 58), (92, 48), (90, 43)], (91, 41), 1),
        "head": ([(102, 10), (112, 0), (136, 0), (136, 40), (118, 40), (110, 31), (101, 33)], (102, 22), 1),
    }},
    "drone": {"from": "body", "joint_keep": 5.0, "pieces": {"head": ([(76, 0), (120, 0), (120, 40), (76, 40)], (76, 19), 1)}},
    "mimic": {"from": "open", "joint_keep": 0.0, "pieces": {
        "foot_front": ([(100, 109), (122, 109), (122, 116), (100, 116)], (110, 109), -1),
        "tongue": ([(131, 84), (144, 84), (144, 112), (131, 112)], (130, 90), 1),
        "lid": ([(0, 0), (80, 0), (80, 30), (33, 60), (32, 61), (0, 61)], (14, 61), 1),
    }},
    "pump_inspector": {"from": "track", "joint_keep": 0.0, "pieces": {"wheel": ("circle", (87, 11), 1)}},
}
WHEEL = 9.0
CRUMB = 14  # 比這個小的孤立碎屑是切口剩下的，不留在身體上
HOLE = (24, 26, 31, 255)  # 輪子掉了之後看到的輪艙


def area(size: tuple[int, int], shape: object, joint: tuple[int, int]) -> np.ndarray:
    ys, xs = np.mgrid[0:size[1], 0:size[0]]
    if shape == "circle":
        return np.hypot(xs - joint[0] + 0.5, ys - joint[1] + 0.5) <= WHEEL
    image = Image.new("L", size, 0)
    ImageDraw.Draw(image).polygon(shape, fill=255)
    return np.asarray(image) > 0


def split(creature: str, plan: dict) -> list[dict]:
    out = ROOT / "art/creatures" / creature
    kept = ROOT / "art_src/creatures" / creature / "whole"
    kept.mkdir(parents=True, exist_ok=True)
    (kept / ".gdignore").touch()
    source = plan["from"]
    entries = []
    for suffix in ("", "_n"):
        name = f"{source}{suffix}.png"
        if not (kept / name).exists():
            shutil.copy(out / name, kept / name)
        whole = np.asarray(Image.open(kept / name).convert("RGBA"))
        size = (whole.shape[1], whole.shape[0])
        ys, xs = np.mgrid[0:size[1], 0:size[0]]
        rest = whole.copy()
        taken = np.zeros(whole.shape[:2], bool)
        entries = []
        for piece, (shape, joint, z) in plan["pieces"].items():
            mask = area(size, shape, joint) & ~taken
            taken |= mask
            near = np.hypot(xs - joint[0], ys - joint[1]) <= plan["joint_keep"]
            solid = whole[..., 3] > 200
            image = whole.copy()
            image[~(mask | (near & solid))] = 0
            rest[mask & ~(near & solid)] = 0
            if shape == "circle" and suffix == "":
                rest[mask & solid] = HOLE
            elif shape == "circle":
                rest[mask & solid] = (128, 128, 255, 255)
            rows, cols = np.where(image[..., 3] > 0)
            box = (max(0, cols.min() - 1), max(0, rows.min() - 1), min(size[0], cols.max() + 2), min(size[1], rows.max() + 2))
            Image.fromarray(image).crop(box).save(out / f"{piece}{suffix}.png")
            entries.append({"name": piece, "file": f"{piece}.png", "pivot": [int(joint[0] - box[0]), int(joint[1] - box[1])],
                            "joint": joint, "parent": source, "z": z})
        marks, count = ndimage.label(rest[..., 3] > 0, np.ones((3, 3)))
        for mark in range(1, count + 1):
            if (marks == mark).sum() < CRUMB:
                rest[marks == mark] = 0
        Image.fromarray(rest).save(out / name)
    return entries


def write(creature: str, plan: dict, entries: list[dict]) -> None:
    """把零件插進定義檔：只加新的幾筆，其他文字不動。"""
    path = ROOT / "art/creatures" / f"{creature}.json"
    text = path.read_text(encoding="utf-8")
    data = json.loads(text)
    parent = next(part for part in data["parts"] if part["name"] == plan["from"])
    if any(part["name"] == entries[0]["name"] for part in data["parts"]):
        return
    lines = []
    for entry in entries:
        joint = entry.pop("joint")
        entry["pos"] = [round((joint[axis] - parent["pivot"][axis]) * WORLD, 3) for axis in (0, 1)]
        lines.append("  " + json.dumps(entry, ensure_ascii=False))
    end = text.index("\n ],", text.index('"parts"'))
    path.write_text(text[:end] + ",\n" + ",\n".join(lines) + text[end:], encoding="utf-8", newline="\n")


def check(creature: str, plan: dict) -> int:
    """疊回原位和原圖比，回傳不一樣的像素數。"""
    out = ROOT / "art/creatures" / creature
    data = json.loads((ROOT / "art/creatures" / f"{creature}.json").read_text(encoding="utf-8"))
    whole = Image.open(ROOT / "art_src/creatures" / creature / "whole" / f"{plan['from']}.png").convert("RGBA")
    parent = next(part for part in data["parts"] if part["name"] == plan["from"])
    pieces = [part for part in data["parts"] if part["name"] in plan["pieces"]] + [parent]
    canvas = Image.new("RGBA", whole.size)
    for part in sorted(pieces, key=lambda part: part["z"] if part is not parent else 0):
        joint = plan["pieces"][part["name"]][1] if part is not parent else part["pivot"]
        layer = Image.new("RGBA", whole.size)
        layer.paste(Image.open(out / part["file"]).convert("RGBA"), (joint[0] - part["pivot"][0], joint[1] - part["pivot"][1]))
        canvas.alpha_composite(layer)
    a, b = np.asarray(canvas).astype(int), np.asarray(whole).astype(int)
    return int((np.abs(a * (a[..., 3:] > 0) - b * (b[..., 3:] > 0)).max(axis=2) > 2).sum())


if __name__ == "__main__":
    only = [word for word in sys.argv[1:] if word in SPLITS]
    for creature, plan in SPLITS.items():
        if only and creature not in only:
            continue
        if "--check" not in sys.argv:
            write(creature, plan, split(creature, plan))
        print(creature, "站著時和原圖不同的像素：", check(creature, plan))
