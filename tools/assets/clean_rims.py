#!/usr/bin/env python3
"""Takes the light rim off cut-out character parts (NE-626): light pixels outside the drawn outline are what is left of the background; they draw a
dashed white line around every part. On dark parts (clothes, boots, legs) they are cut off up to the outline; on light ones (hair, skin, white cloth)
the colour just inside is carried outward instead and the shape stays as it is.

    D:/ComfyUI/.venv/Scripts/python.exe tools/assets/clean_rims.py <character> ...
    D:/ComfyUI/.venv/Scripts/python.exe tools/assets/clean_rims.py --test

A character whose recipe says "clean_rims": true gets this after every cut (build_character.py), so a rebuild cannot bring the rim back.
Look at the result before turning it on: thin strands of hair and drawn rim light count as dots too."""
import sys
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUTLINE = 3.0    # how wide the drawn outline of a dark part is
RIM = 2.0        # how wide the rim is, in texture pixels
BRIGHTER = 26    # a rim pixel this much brighter than the darkest colour near it (0-255) is background
LIGHT = 84       # the darkest channel of a background pixel is brighter than this (0-255); stockings, jacket and boots stay below
SHARE = 0.03     # parts with fewer such pixels than this share of their edge are left alone (drawn rim light is continuous, not dotted)


def rim_of(alpha: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    solid = cv2.copyMakeBorder((alpha > 8).astype(np.uint8), 1, 1, 1, 1, cv2.BORDER_CONSTANT)
    depth = cv2.distanceTransform(solid, cv2.DIST_L2, 5)[1:-1, 1:-1]
    return (depth > 0) & (depth <= RIM), depth


def dotted(rgba: np.ndarray) -> float:
    """The share of the edge made of light dots: brighter than the same spot with single pixels smoothed away."""
    rim, _ = rim_of(rgba[..., 3])
    if rim.sum() < 60:
        return 0.0
    level = rgba[..., :3].max(axis=2)
    smooth = cv2.medianBlur(level, 7)
    return float((rim & (level.astype(int) - smooth > 40) & (rgba[..., 3] > 60)).sum() / rim.sum())


def dark(rgba: np.ndarray) -> bool:
    solid = rgba[..., 3] > 200
    return bool(solid.any()) and float(np.median(rgba[..., :3].max(axis=2)[solid])) < 125


def peel(rgba: np.ndarray, depth=5, inside: np.ndarray | None = None) -> np.ndarray:
    """Cuts away what is light and reaches in from the outside, at most this many pixels deep; anything behind an outline stays,
    except in the area `inside`, where everything light goes."""
    light = (rgba[..., :3].min(axis=2) > LIGHT) | (rgba[..., 3] < 128)
    light = cv2.copyMakeBorder(light.astype(np.uint8), 1, 1, 1, 1, cv2.BORDER_CONSTANT, value=1)
    outside = cv2.copyMakeBorder((rgba[..., 3] < 8).astype(np.uint8), 1, 1, 1, 1, cv2.BORDER_CONSTANT, value=1)
    for _ in range(depth):
        outside = cv2.dilate(outside, np.ones((3, 3), np.uint8)) & light | outside
    gone = outside[1:-1, 1:-1] > 0
    if inside is not None:
        gone |= cv2.dilate(((rgba[..., :3].min(axis=2) > LIGHT) & inside).astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
    # the row of single dark pixels that stood between the light ones goes as well
    solid = cv2.morphologyEx((~gone).astype(np.uint8), cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3)))
    near = cv2.dilate((gone & (rgba[..., 3] > 60)).astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    soft = cv2.GaussianBlur(solid.astype(np.float32), (0, 0), 0.8)
    alpha = np.clip((soft - 0.2) / 0.6, 0, 1) * 255
    out = rgba.copy()
    out[..., 3] = np.where(near, np.minimum(rgba[..., 3], alpha), rgba[..., 3]).astype(np.uint8)
    out[gone & near, 3] = np.minimum(out[gone & near, 3], alpha[gone & near]).astype(np.uint8)
    return out


def clean(rgba: np.ndarray) -> np.ndarray:
    rim, depth = rim_of(rgba[..., 3])
    level = rgba[..., :3].max(axis=2)
    # the colour just inside the rim, carried outward
    inside = ((depth > RIM) & (depth <= RIM + 1.6)).astype(np.float32)
    weight = cv2.GaussianBlur(inside, (0, 0), 1.4)
    carried = cv2.GaussianBlur(rgba[..., :3].astype(np.float32) * inside[..., None], (0, 0), 1.4) / np.maximum(weight, 1e-4)[..., None]
    darkest = cv2.erode(np.where(rgba[..., 3] > 60, level, 255).astype(np.uint8), np.ones((5, 5), np.uint8))
    light = rim & (weight > 1e-3) & (level.astype(int) - np.minimum(darkest, carried.max(axis=2)) > BRIGHTER)
    out = rgba.copy()
    if dark(rgba):   # a dark part has a drawn outline: the gaps in it close, instead of taking the colour behind it
        ring = (depth > 0) & (depth <= OUTLINE)
        near = cv2.erode(np.where(rgba[..., 3] > 60, level, 255).astype(np.uint8), np.ones((5, 5), np.uint8))
        gap = ring & (level.astype(int) - near > 8) & (near < 60)
        share = np.clip((OUTLINE + 0.5 - depth) / 1.5, 0, 1)[..., None]
        line = rgba[..., :3] * (near[..., None] / np.maximum(level, 1)[..., None])
        out[..., :3] = np.where(gap[..., None], rgba[..., :3] * (1 - share) + line * share, out[..., :3]).astype(np.uint8)
        light &= ~gap
    out[..., :3][light] = np.clip(carried[light], 0, 255).astype(np.uint8)
    return out


def clean_character(folder: Path) -> list[str]:
    done = []
    for path in sorted((folder / "parts").glob("*.png")):
        if path.stem.endswith(("_n", "_glow")):
            continue
        rgba = cv2.imdecode(np.fromfile(path, np.uint8), cv2.IMREAD_UNCHANGED)
        if rgba is None or rgba.ndim != 3 or rgba.shape[2] != 4 or min(rgba.shape[:2]) < 8:
            continue
        before = dotted(rgba)
        if before < SHARE:
            continue
        better = clean(peel(rgba) if dark(rgba) else rgba)
        cv2.imencode(".png", better, [cv2.IMWRITE_PNG_COMPRESSION, 9])[1].tofile(path)
        done.append(f"{folder.name}/{path.stem}: {before:.0%} of the edge was dotted, now {dotted(better):.0%}")
    return done


def test() -> None:
    dark_one = np.zeros((60, 40, 4), np.uint8)
    dark_one[6:54, 6:34] = (60, 40, 50, 255)
    dark_one[7:53, 7:33, :3] = 10
    dark_one[9:51, 9:31, :3] = (60, 40, 50)
    dark_one[20:30, 15:20, :3] = 240                     # drawn light inside the outline stays
    dark_one[6:54, 6, :3] = dark_one[6:54, 33, :3] = 230
    better = clean(peel(dark_one))
    seen = better[..., 3] > 60
    assert better[..., :3].min(axis=2)[seen & (np.indices(seen.shape)[1] < 12)].max() < LIGHT and (better[20:30, 15:20] == dark_one[20:30, 15:20]).all()
    assert (better[12:48, 12:28] == dark_one[12:48, 12:28]).all(), "nothing behind the outline changes"
    pale = np.zeros((60, 40, 4), np.uint8)
    pale[6:54, 6:34] = (170, 160, 180, 255)
    pale[6:54:2, 6] = pale[6:54:2, 33] = (250, 250, 250, 255)
    assert (clean(pale)[..., 3] == pale[..., 3]).all(), "the shape of a light part stays"
    print("OK clean_rims")


if __name__ == "__main__":
    if "--test" in sys.argv:
        test()
        sys.exit()
    if not sys.argv[1:]:
        sys.exit(__doc__)
    for folder in [ROOT / "art/characters" / name for name in sys.argv[1:]]:
        if not (folder / "parts").is_dir():
            sys.exit(f"art/characters/{folder.name}/parts does not exist")
        print("\n".join(clean_character(folder)) or f"{folder.name}: nothing to clean")
