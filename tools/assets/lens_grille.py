"""Give a lamp's lens a readable grille and a falloff so it does not read as a flat white block at game scale (NE-462).

Usage: python tools/assets/lens_grille.py <png> [<png> ...] [--min-area 400] [--bars 0.4] [--dry-run]

For each image (and its `_glow.png` next to it, when there is one) every bright connected area larger than
`--min-area` pixels is treated as a lens: inside it the light falls off from the centre to 0.6 at the edges, and dark
bars are cut across it - cross slats along the length of long lenses (street heads, tubes), a two-by-two grid on
squarish heads (floodlights). Only the lens pixels change; the housing is left alone. Run it once per image (it is not
idempotent); keep the originals in git so it can be redone.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage


def lens_mask(rgba: np.ndarray, min_area: int) -> list[np.ndarray]:
    bright = (rgba[..., :3].min(axis=2) > 200) & (rgba[..., 3] > 200)
    labels, count = ndimage.label(ndimage.binary_closing(bright, iterations=2))
    return [labels == i for i in range(1, count + 1) if (labels == i).sum() >= min_area]


def grille(region: np.ndarray, bar_level: float) -> np.ndarray:
    """Per-pixel multiplier for one lens: falloff plus bars."""
    ys, xs = np.nonzero(region)
    left, right, top, bottom = xs.min(), xs.max(), ys.min(), ys.max()
    w, h = right - left + 1, bottom - top + 1
    yy, xx = np.mgrid[0:region.shape[0], 0:region.shape[1]]
    cx, cy = (left + right) / 2.0, (top + bottom) / 2.0
    dist = np.maximum(np.abs(xx - cx) / (w / 2.0), np.abs(yy - cy) / (h / 2.0))
    mult = 1.0 - 0.4 * np.clip(dist, 0.0, 1.0) ** 1.5
    bar = max(2.0, min(w, h) * 0.06)
    if w > h * 2.2:          # long lens: cross slats along its length
        slats = max(3, int(round(w / h)))
        for k in range(1, slats):
            mult = np.where(np.abs(xx - (left + w * k / slats)) < bar, mult * bar_level, mult)
    elif h > w * 2.2:
        slats = max(3, int(round(h / w)))
        for k in range(1, slats):
            mult = np.where(np.abs(yy - (top + h * k / slats)) < bar, mult * bar_level, mult)
    else:                    # squarish head: two-by-two grid
        for f in (1 / 3, 2 / 3):
            mult = np.where(np.abs(xx - (left + w * f)) < bar, mult * bar_level, mult)
        mult = np.where(np.abs(yy - cy) < bar, mult * bar_level, mult)
    return np.where(region, mult, 1.0)


def process(path: Path, min_area: int, bar_level: float, dry_run: bool) -> bool:
    if not path.exists():
        print(f"FAIL  {path}: missing", file=sys.stderr)
        return False
    rgba = np.asarray(Image.open(path).convert("RGBA")).astype(np.float32)
    regions = lens_mask(rgba.astype(np.uint8), min_area)
    if not regions:
        print(f"skip  {path.name}: no lens brighter than 200 and larger than {min_area} px")
        return True
    mult = np.ones(rgba.shape[:2], np.float32)
    for region in regions:
        mult *= grille(region, bar_level)
    glow_path = path.with_name(path.stem + "_glow.png")
    print(f"ok    {path.name}: {len(regions)} lens(es){' + glow' if glow_path.exists() else ''}")
    if dry_run:
        return True
    rgba[..., :3] *= mult[..., None]
    Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), "RGBA").save(path)
    if glow_path.exists():
        glow = np.asarray(Image.open(glow_path).convert("RGBA")).astype(np.float32)
        if glow.shape[:2] == mult.shape:
            glow[..., :3] *= mult[..., None]
            Image.fromarray(np.clip(glow, 0, 255).astype(np.uint8), "RGBA").save(glow_path)
    return True


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("images", nargs="+")
    ap.add_argument("--min-area", type=int, default=400)
    ap.add_argument("--bars", type=float, default=0.4, help="brightness kept under a bar (0-1)")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    ok = all([process(Path(p), args.min_area, args.bars, args.dry_run) for p in args.images])
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
