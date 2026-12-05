#!/usr/bin/env python3
"""同一批固定鏡位修前修後的差異（共用程式改了之後，確認其他區沒有被改壞；BG-124）。

    python tools/visual_clutter/diff.py <修前資料夾> <修後資料夾> --noise <修後再拍一次的資料夾> [--table 輸出.md] [--sheets 輸出資料夾]
    python tools/visual_clutter/diff.py --self-test

三個資料夾都由 capture.tscn 拍。每一格先把七張取中位數（雨、閃爍不算），切成 16×16 的小塊，小塊平均差超過 BLOCK 算「變了」。
同一版程式拍兩次也會變的小塊（走動的人、飄動的布）從結果扣掉；扣完還剩 LIMIT 塊以上的格子列為「要看」，並出修前／修後／變了的位置三張並排。
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

from measure import SIZE, load

CELL = 16
BLOCK = 4.0   # 0～255 的平均差
LIMIT = 4     # 一格畫面 3600 塊


def blocks(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    delta = np.abs(a.astype(np.float32) - b.astype(np.float32)).max(axis=-1)
    rows, cols = delta.shape[0] // CELL, delta.shape[1] // CELL
    return delta[: rows * CELL, : cols * CELL].reshape(rows, CELL, cols, CELL).mean(axis=(1, 3))


def changed(before: np.ndarray, after: np.ndarray, again: np.ndarray) -> tuple[np.ndarray, int]:
    """(扣掉雜訊後變了的小塊, 同一版拍兩次就會變的小塊數)。雜訊往外擴一塊，走動的人每次位置差一點。"""
    noise = blocks(after, again) > BLOCK
    moved = np.minimum(blocks(before, after), blocks(before, again)) > BLOCK
    return moved & ~ndimage.binary_dilation(noise, iterations=1), int(noise.sum())


def sheet(before: np.ndarray, after: np.ndarray, mask: np.ndarray, out: Path) -> None:
    marked = after // 3
    big = np.kron(mask, np.ones((CELL, CELL), bool))
    marked[: big.shape[0], : big.shape[1]][big] = after[: big.shape[0], : big.shape[1]][big]
    page = Image.new("RGB", (SIZE[0] * 3 + 16, SIZE[1]), (60, 60, 60))
    for i, image in enumerate((before, after, marked)):
        page.paste(Image.fromarray(image), (i * (SIZE[0] + 8), 0))
    out.parent.mkdir(parents=True, exist_ok=True)
    page.save(out, quality=88)


def self_test() -> None:
    wall = np.full((SIZE[1], SIZE[0], 3), 60, np.uint8)
    walker = wall.copy()
    walker[300:420, 200:240] = 200
    assert changed(wall, wall, wall)[0].sum() == 0
    assert changed(wall, walker, wall)[0].sum() == 0, "只有走動的人不算"
    broken = wall.copy()
    broken[:, 640:648] = 200  # 一條細線
    assert changed(wall, broken, broken)[0].sum() >= LIMIT, "多一條細線要抓到"
    print("ok")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("before", nargs="?", type=Path)
    ap.add_argument("after", nargs="?", type=Path)
    ap.add_argument("--noise", type=Path)
    ap.add_argument("--table", type=Path)
    ap.add_argument("--sheets", type=Path)
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args()
    if args.self_test:
        self_test()
        return 0
    if args.after is None or args.noise is None:
        ap.error("要給修前、修後與 --noise 三個資料夾")
    before, after, again = load(args.before), load(args.after), load(args.noise)
    missing = [key for key in after if key not in before or key not in again]
    rows = []
    for key in after:
        if key in missing:
            continue
        mask, noise = changed(before[key]["still"], after[key]["still"], again[key]["still"])
        rows.append((int(mask.sum()), noise, key))
        if args.sheets and mask.sum() >= LIMIT:
            sheet(before[key]["still"], after[key]["still"], mask, args.sheets / f"{key}.jpg")
    rows.sort(reverse=True)
    look = [row for row in rows if row[0] >= LIMIT]
    lines = [f"比對 {len(rows)} 格；變了 {LIMIT} 塊以上、要逐張看的 {len(look)} 格；沒有對到的 {len(missing)} 格。", "",
             "| 格子 | 變了的小塊（共 3600） | 同一版拍兩次就會變的小塊 |", "|---|---|---|"]
    lines += [f"| {key} | {count} | {noise} |" for count, noise, key in rows if count]
    text = "\n".join(lines) + "\n"
    if args.table:
        args.table.write_text(text, encoding="utf-8")
    print(text)
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())
