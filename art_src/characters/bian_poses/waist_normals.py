"""The skirt of Bian's coat lies over the waist of the same coat: no bevel along its top, or it lights up as a line across him (NE-559).

    python art_src/characters/bian_poses/waist_normals.py        the recipe calls it (normal_rebuilds), after the normals are painted
"""
from pathlib import Path

import numpy as np
from PIL import Image

BEVEL = 6  # rows the bevel reaches into the part
PART = Path(__file__).resolve().parents[3] / "art/characters/bian/parts/coat_tail_n.png"


def flat_top(normal: np.ndarray) -> np.ndarray:
    out = normal.copy()
    solid = normal[..., 3] > 0
    for x in np.flatnonzero(solid.any(axis=0)):
        top = np.flatnonzero(solid[:, x])[0]
        if top < 3 * BEVEL and solid[top + BEVEL, x]:  # further down it is the back edge
            out[top:top + BEVEL, x, :3] = normal[top + BEVEL, x, :3]
    return out


if __name__ == "__main__":
    before = np.array(Image.open(PART).convert("RGBA"))
    after = flat_top(before)
    assert np.array_equal(before[..., 3], after[..., 3])
    Image.fromarray(after).save(PART)
    print(f"bian: flat waist, {int((before != after).any(axis=2).sum())} pixels")
