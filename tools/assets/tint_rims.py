#!/usr/bin/env python3
"""Turns the pink or purple light down the edge of a character into a shadow of the same cloth (NE-626).

These characters were drawn with neon light from behind, painted into the picture. In the game it is lit from somewhere else, and every part carries
its own coloured line, so joints show as stripes. Coloured pixels near the edge take the colour of the cloth beside them, a little darker; the outline
and coloured things further inside (tape on a helmet) stay.

    D:/ComfyUI/.venv/Scripts/python.exe tools/assets/tint_rims.py <character> ... [--root=<folder of characters>] | --test

The recipe of a character says which: "rim_tint": [texture, ...]; build_character.py runs it after every cut. Running it again changes nothing."""
import json
import sys
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit_joints import read, write  # noqa: E402

HUES = (131, 177)   # purple to pink, as OpenCV counts (0-179)
STRONG = 48         # how colourful (0-255) a pixel must be
BRIGHT = 60         # darker ones are the outline
DEEP = 45           # texture pixels from the edge
SHADE = 0.84


def tint(picture: np.ndarray, hair=False) -> np.ndarray:
    """hair: a head; what is coloured there is hair and gets the colour of the rest of the hair."""
    alpha = picture[..., 3]
    hue, strength, value = cv2.split(cv2.cvtColor(picture[..., :3], cv2.COLOR_BGR2HSV))
    solid = cv2.copyMakeBorder((alpha > 100).astype(np.uint8), 1, 1, 1, 1, cv2.BORDER_CONSTANT)
    depth = cv2.distanceTransform(solid, cv2.DIST_L2, 5)[1:-1, 1:-1]
    rim = (alpha > 0) & (hue >= HUES[0]) & (hue <= HUES[1]) & (strength > STRONG) & (depth <= DEEP)
    line = rim & (value <= BRIGHT)      # the outline itself had a tint as well: it only loses its colour
    rim &= value > BRIGHT
    if not rim.any():
        return picture
    wide = cv2.dilate(rim.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0       # with its soft edge
    wide &= (hue >= HUES[0] - 12) & (value > BRIGHT) & (strength > STRONG * 0.6)
    beside = (alpha > 200) & (cv2.dilate(wide.astype(np.uint8), np.ones((3, 3), np.uint8)) == 0)
    colours, known = np.zeros((*alpha.shape, 3), np.float32), np.zeros(alpha.shape, bool)
    for least, reaches in ((BRIGHT * 1.2, (4, 9, 20)), (BRIGHT * 0.5, (9, 20, 45, 90))):    # dark cloth only where there is no light one near
        cloth = (beside & (value > least)).astype(np.float32)
        for reach in reaches:
            weight = cv2.GaussianBlur(cloth, (0, 0), reach)
            near = cv2.GaussianBlur(picture[..., :3] * cloth[..., None], (0, 0), reach) / np.maximum(weight, 1e-6)[..., None]
            new = ~known & (weight > 0.02)
            colours[new], known = near[new], known | new
    if hair:
        own = (alpha > 200) & (value > 30) & (value < 100) & ~wide
        colours[:], known[:] = np.median(picture[own, :3], axis=0) / SHADE, True
    out = picture.copy()
    change = wide & known
    out[change, :3] = np.round(colours[change] * SHADE)
    out[line, :3] = picture[line, :3].min(axis=-1, keepdims=True)
    return out


def tint_character(folder: Path, names: list[str]) -> list[str]:
    character = json.loads((folder / "character.json").read_text(encoding="utf-8"))
    done = []
    for name in names:
        entry = character["textures"].get(name)
        if entry is None:
            raise SystemExit(f"{folder.name}: rim_tint names {name}, which it has no texture for")
        before = read(folder / entry["file"])
        after = tint(before, name.startswith("head"))
        changed = int((before != after).any(axis=-1).sum())
        if changed:
            write(folder / entry["file"], after)
            done.append(f"{folder.name}/{name}: {changed} coloured pixels now a shadow")
    return done


def test() -> None:
    part = np.full((80, 60, 4), (150, 120, 110, 255), np.uint8)
    part[:, :3, :3], part[:, 3:9, :3] = 10, (220, 90, 250)
    out = tint(part)
    assert (np.abs(out[40, 5, :3].astype(int) - np.array([126, 101, 92])) < 6).all(), out[40, 5]
    assert (out[:, 12:] == part[:, 12:]).all() and (out[:, :2] == part[:, :2]).all() and (tint(out) == out).all()


if __name__ == "__main__":
    if "--test" in sys.argv:
        sys.exit(test())
    base = Path(next((a[7:] for a in sys.argv if a.startswith("--root=")), ROOT / "art/characters"))
    names = [a for a in sys.argv[1:] if not a.startswith("-")]
    if not names:
        sys.exit(__doc__)
    for name in names:
        wanted = json.loads((ROOT / f"tools/comfyui/recipes/{name}.json").read_text(encoding="utf-8")).get("rim_tint", [])
        print("\n".join(tint_character(base / name, wanted)) or f"{name}: nothing to do")
