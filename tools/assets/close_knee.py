#!/usr/bin/env python3
"""Takes a strap out of the bend of a knee (NE-626).

A strap drawn across the joint is pinched into a dark thorn as soon as the knee bends: about half a leg's width above and below the joint disappears in
the crease. The cloth above and below the strap is stretched until it meets at the joint, where it folds anyway; a pad in front stays where it is.
Both halves of the knee get the same new picture, so they still fit together (fit_joints.py, run it afterwards).

The recipe of the character says where the strap is, in texture pixels from the joint (right and down are positive):
    "knee_strap": {"above": [[x, y], ...], "below": [[x, y], ...], "keep": [[x, y], ...]}
the upper and the lower border of the strap from the back to the front, and the outline of a pad that is drawn on the leg.

    D:/ComfyUI/.venv/Scripts/python.exe tools/assets/close_knee.py <character> ...    (once, on freshly cut parts; build_character.py does it by itself)"""
import json
import sys
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit_joints import Copy, Part, move_edges, pairs, placed, remap, side, write  # noqa: E402

REACH = 80.0   # texture pixels of cloth above and below the strap that are stretched over it
SOFT = 2.5     # over which the two sides run into each other at the joint
SAG = 4.0      # how far that line hangs
WAIST = 14.0   # the leg is laced in this far above and below the strap; without it the back runs straight on


def without_strap(part: Part, upper: Part, lower: Part, strap: dict) -> np.ndarray:
    """This half with the cloth closed over the strap. `upper` and `lower` are the halves as they were."""
    height, width = part.picture.shape[:2]
    x = (np.arange(width) + 0.5) + part.origin[0] / part.scale
    y = np.tile((part.rows / part.scale)[:, None], (1, width))
    above, below = (np.interp(x, *np.array(strap[side], float).T)[None, :] for side in ("above", "below"))
    back, front = side(upper, np.array([0.0]))[:, 0] / part.scale
    fold = SAG * (1 - 2 * np.clip((x - back) / (front - back) * 2 - 1, -1, 1) ** 2)[None, :]   # the line where the two sides meet hangs a little
    top, bottom = above - REACH, below + REACH
    source = {upper: np.where(y > top, top + (y - top) * (above - top) / (fold - top), y), lower: np.where(y < bottom, bottom - (bottom - y) * (bottom - below) / (bottom - fold), y)}
    first, last = np.searchsorted(part.rows / part.scale, [top.min(), bottom.max()])
    rows, layers = part.rows[first:last], []
    goal = outline(upper, lower, strap, rows)
    for half, taken in source.items():
        columns, own_rows = placed(part, half)
        layer = Copy(part)
        layer.maps = {}
        layer.picture = remap(half.picture, columns, (own_rows + taken - y).astype(np.float32))
        change = goal - side(layer, rows)
        move_edges(layer, cv2.GaussianBlur(np.nan_to_num(change), (0, 0), sigmaX=2, sigmaY=0.01), int(first))
        layers.append(layer.picture.astype(np.float32))
    share = np.clip(0.5 + (y - fold) / (2 * SOFT), 0, 1)[..., None]
    alpha = layers[0][..., 3:] * (1 - share) + layers[1][..., 3:] * share
    colour = (layers[0][..., :3] * layers[0][..., 3:] * (1 - share) + layers[1][..., :3] * layers[1][..., 3:] * share) / np.maximum(alpha, 1)
    closed = np.dstack([colour, alpha])
    if strap.get("keep"):
        corners = np.array(strap["keep"], float) - part.origin / part.scale - 0.5
        pad = np.zeros((height, width), np.uint8)
        cv2.fillPoly(pad, [np.int32(np.round(corners * 16))], 255, cv2.LINE_AA, shift=4)
        old = np.where(y[..., None] < 0, *(remap(half.picture, *placed(part, half)).astype(np.float32) for half in (upper, lower)))
        pad = pad[..., None] / 255.0 * (old[..., 3:] / 255.0)
        closed = np.dstack([closed[..., :3] * (1 - pad) + old[..., :3] * pad, np.maximum(closed[..., 3:], old[..., 3:] * (pad > 0))])
    out = np.where(((y > top) & (y < bottom))[..., None], np.round(closed), part.picture)
    return np.clip(out, 0, 255).astype(np.uint8)


def outline(upper: Part, lower: Part, strap: dict, rows: np.ndarray) -> np.ndarray:
    """Both edges of the leg at these heights: the front as it was, the back without the waist the strap made."""
    there = [np.interp(rows, half.rows, line, np.nan, np.nan) for half in (upper, lower) for line in side(half, half.rows)]
    both = np.where(rows < 0, np.where(np.isnan(there[:2]), there[2:], there[:2]), np.where(np.isnan(there[2:]), there[:2], there[2:]))
    start, end = ((strap[k][0][1] + d) * upper.scale for k, d in (("above", -WAIST), ("below", WAIST)))
    ends = [side(half, np.array([row]))[0, 0] for half, row in ((upper, start), (lower, end))]
    inside = (rows > start) & (rows < end)
    both[0, inside] = np.interp(rows[inside], [start, end], ends)
    return both


def close_character(folder: Path, strap: dict, rig_path: Path | None = None) -> list[str]:
    character = json.loads((folder / "character.json").read_text(encoding="utf-8"))
    rig = json.loads((rig_path or ROOT / character["rig"].removeprefix("res://")).read_text(encoding="utf-8"))
    pair = next(p for p in pairs(character, rig) if p["upper"] == "leg_upper")
    scale = float(character["texture_scale"])
    halves = [Part(folder, character["textures"][pair[k]], scale, pair["offsets"][n], joint, False) for n, (k, joint) in enumerate((("upper", pair["joint"]), ("lower", (0, 0))))]
    old = [Copy(half) for half in halves]
    for half in halves:
        half.picture = without_strap(half, *old, strap)
        write(half.path, half.picture)
    return [f"{folder.name}: the strap is out of the bend of the knee"]


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    for name in sys.argv[1:]:
        recipe = json.loads((ROOT / "tools/comfyui/recipes" / f"{name}.json").read_text(encoding="utf-8"))
        if "knee_strap" not in recipe:
            sys.exit(f"tools/comfyui/recipes/{name}.json has no knee_strap")
        print("\n".join(close_character(ROOT / "art/characters" / name, recipe["knee_strap"])))
