"""Measure where the doorway sits in each generated door frame and write it into data/environment/door_looks.json (BG-84).

The frame pictures (art/environment/scene_props/door_parts/*_frame.png) paint the empty doorway as flat near-black. This finds the
largest dark opaque region that touches neither the left nor the right edge, and stores its box as fractions of the picture
("opening": [x0, y0, x1, y1]) so the door leaf is laid exactly into the hole. The lamp position stays as written in the JSON.
It also cuts the generated roller shutter into a vertically repeating curtain tile and its hazard-striped bottom bar
(door_parts__shutter_tile.png, door_parts__shutter_bar.png), which the gates use.

Usage (project root): python tools/assets/door_openings.py [--check]
--check only prints the measured boxes and exits non-zero when one differs from the JSON by more than 1%.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
LOOKS = ROOT / "data" / "environment" / "door_looks.json"
DARK = 0.07


def opening_box(path: Path) -> list[float]:
    a = np.asarray(Image.open(path).convert("RGBA")).astype(np.float32) / 255.0
    lum = a[..., :3] @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    dark = (a[..., 3] > 0.9) & (lum < DARK)
    labels, count = ndimage.label(dark)
    if count == 0:
        raise ValueError(f"{path}: no dark doorway found")
    h, w = dark.shape
    best, best_area, best_index = None, 0, 0
    for index, sl in enumerate(ndimage.find_objects(labels), start=1):
        ys, xs = sl
        if xs.start == 0 or xs.stop == w:
            continue
        area = int((labels[sl] == index).sum())
        if area > best_area:
            best, best_area, best_index = sl, area, index
    if best is None or best_area < 0.15 * w * h:
        raise ValueError(f"{path}: the dark doorway is too small or touches the sides")
    ys, xs = best
    # 門洞上下常連著門楣下緣或門檻的暗縫：只留「幾乎整列、整欄都是暗的」那一段。
    region = labels[best] == best_index
    rows = np.where(region.mean(axis=1) > 0.7)[0]
    cols = np.where(region.mean(axis=0) > 0.7)[0]
    y0, y1 = ys.start + rows[0], ys.start + rows[-1] + 1
    x0, x1 = xs.start + cols[0], xs.start + cols[-1] + 1
    return [round(float(x0) / w, 4), round(float(y0) / h, 4), round(float(x1) / w, 4), round(float(y1) / h, 4)]


def slice_shutter(path: Path) -> tuple[Path, Path]:
    """Cut the generated shutter picture into a curtain tile that repeats vertically (a whole number of slat periods, found by
    autocorrelation of the row brightness) and the hazard-striped bottom bar (rows from the first strongly yellow row down)."""
    img = Image.open(path).convert("RGBA")
    a = np.asarray(img).astype(np.float32) / 255.0
    rgb = a[..., :3]
    yellow = (rgb[..., 0] > 0.55) & (rgb[..., 1] > 0.45) & (rgb[..., 2] < 0.35) & (a[..., 3] > 0.5)
    rows = np.where(yellow.mean(axis=1) > 0.12)[0]
    if rows.size == 0:
        raise ValueError(f"{path}: no hazard-striped bottom bar found")
    bar_top = max(0, int(rows[0]) - 2)
    lum = (rgb @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)).mean(axis=1)
    start = int(bar_top * 0.1)
    band = lum[start:bar_top - 2] - lum[start:bar_top - 2].mean()
    corr = np.correlate(band, band, mode="full")[band.size - 1:]
    lo = 6
    period = lo + int(np.argmax(corr[lo:band.size // 2]))
    count = max(1, (bar_top - 2 - start) // period)
    tile = img.crop((0, start, img.width, start + count * period))
    bar = img.crop((0, bar_top, img.width, img.height))
    tile_path = path.with_name(path.stem + "_tile.png")
    bar_path = path.with_name(path.stem + "_bar.png")
    tile.save(tile_path, optimize=True)
    bar.save(bar_path, optimize=True)
    print(f"shutter    tile {tile.size} ({count} x {period} px slats)  bar {bar.size}")
    return tile_path, bar_path


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data = json.loads(LOOKS.read_text(encoding="utf-8"))
    bad = 0
    for look_id, spec in data["looks"].items():
        if "leaf" not in spec or "/door_parts/" not in spec["frame"]:  # a ladder or the goods lift has no doorway; the see-through gate posts are measured by hand
            continue
        frame = ROOT / spec["frame"].replace("res://", "")
        box = opening_box(frame)
        old = spec.get("opening")
        print(f"{look_id:10} opening {box}  (was {old})")
        if args.check:
            if old is None or max(abs(a - b) for a, b in zip(box, old)) > 0.01:
                bad += 1
        else:
            spec["opening"] = box
    shutter = ROOT / "art" / "environment" / "scene_props" / "door_parts" / "door_parts__shutter.png"
    if shutter.exists() and not args.check:
        slice_shutter(shutter)
    if not args.check:
        LOOKS.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
