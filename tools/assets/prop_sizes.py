#!/usr/bin/env python3
"""擺設的大小由真實高度換算；寫會動的真的有動態（BG-124）。

    python tools/assets/prop_sizes.py --check                 # 關卡用到的每一種：有沒有寫真實高度、差超過 15% 就失敗
    python tools/assets/prop_sizes.py --apply <id> [<id> ...] # 照 data/environment/prop_reality.json 的 m 重算 .tres

主角站立 58 世界像素＝1.7 公尺。大小改了，掛在圖上的位置（燈、噴口、平台、看板字）跟著同比例移動；
擺動幅度不變（風吹多遠和東西多大無關）。還沒修到的那一種寫 "later": true，修好就要拿掉。
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scene_motion"))
import inventory  # noqa: E402
from prop_survey import KINDS, METRES, REALITY, ROOT, SIZE_SLACK, placements, props, reacting

SCALED = ("size", "light_offset", "platform", "backstop", "steam_offset", "steam_wisp_size", "caption_rect")


def alive(prop: str) -> bool:
    """這件擺設的資料裡有沒有自己會動或碰到有反應的東西。"""
    row = MOTION[prop]
    return any(row[field] for field in inventory.LABELS) or any(row.get(k) for k in ("sway", "parts", "nudge", "critter")) or prop in RAIN_WINDOWS \
        or bool(re.search(r"^(spin_region|glow_scan|caption|impacts) = ", (ROOT / DATA[prop]["file"]).read_text(encoding="utf-8"), re.M))


def check(data: dict, used, truths: dict) -> list[str]:
    found = []
    for prop in sorted(used):
        if prop not in data:
            continue  # 沒有這件擺設由關卡檢查報
        truth = truths.get(prop)
        if truth is None:
            found.append(f"{prop}：{REALITY.name} 沒有寫真實高度（m）、為什麼在這裡（why）、動靜（kind）")
            continue
        metres = data[prop]["size"][1] * METRES
        off = abs(metres / truth["m"] - 1) > SIZE_SLACK
        if off and not truth.get("later"):
            found.append(f"{prop}：現在 {metres:.2f} 公尺，應該 {truth['m']} 公尺；跑 prop_sizes.py --apply {prop}")
        elif not off and truth.get("later"):
            found.append(f"{prop}：大小已經對了，把 later 拿掉")
        if truth["kind"] in ("moves", "reacts") and not truth.get("todo") and not alive(prop):
            found.append(f"{prop}：寫了{KINDS[truth['kind']]}，資料裡沒有任何動態；加上動態，或寫成靜止")
    for area, kinds in reacting().items():
        for prop in sorted(kinds & set(truths) & set(data)):
            missing = [label for key, label in (("who", "誰放的（who）"), ("use", "平常拿來做什麼（use）")) if not truths[prop].get(key)]
            if not data[prop]["impacts"] and not truths[prop].get("no_impact"):
                missing.append("打起來會怎樣（.tres 的 impacts，或 no_impact 寫為什麼沒有反應）")
            found += [f"{area} {prop}：沒有寫{'、'.join(missing)}；答不出誰放的就拿掉"] if missing else []
    found += [f"{prop}：{REALITY.name} 有寫，關卡裡沒有用到" for prop in sorted(set(truths) - set(used))]
    return found


def apply(path: Path, metres: float) -> tuple[float, float]:
    raw = path.read_bytes().decode("utf-8")
    old = float(re.search(r"^size = Vector2\([^,]+, ([^)]+)\)", raw, re.M).group(1))
    new = round(metres / METRES)
    ratio = new / old
    for key in SCALED:
        def scale(m: re.Match) -> str:
            values = [float(v) * ratio for v in m.group(2).split(",")]
            values = [round(v, 1 if key == "size" else 2) for v in values]
            return f"{m.group(1)}({', '.join(f'{v:g}' for v in values)})"
        raw = re.sub(rf"^({key} = (?:Vector2|Rect2))\(([^)]*)\)", scale, raw, flags=re.M)
    path.write_bytes(raw.encode("utf-8"))
    return old, new


DATA = props()
MOTION = {row["id"]: row for row in inventory.read_props()}
RAIN_WINDOWS = json.loads((ROOT / "data/environment/rain_windows.json").read_text(encoding="utf-8"))["props"]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--apply", nargs="+", default=[])
    args = ap.parse_args()
    data, truths = DATA, json.loads(REALITY.read_text(encoding="utf-8"))
    for prop in args.apply:
        old, new = apply(ROOT / data[prop]["file"], truths[prop]["m"])
        print(f"[prop_sizes] {prop}：高 {old:g} → {new:g} 像素（{truths[prop]['m']} 公尺）")
    if args.check:
        found = check(data, placements()[0], truths)
        for line in found:
            print(f"[prop_sizes] {line}", file=sys.stderr)
        waiting = sum(1 for t in truths.values() if t.get("later"))
        print(f"[prop_sizes] {len(truths)} 種，{len(found)} 個問題，{waiting} 種還沒修到")
        return 1 if found else 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
