"""The seated thigh ends in a straight cut across the shin of the same trousers: no bevel along that cut, or it lights up as a line across the leg (NE-661).

    python art_src/characters/sit_knee_normals.py        the recipes call it (normal_rebuilds), after the normals are painted
"""
from pathlib import Path

import numpy as np
from PIL import Image

BEVEL = 8  # columns the bevel reaches into the part
BELOW_KNEE = 0.74  # share of the part's length after which the back edge is the cut and no longer the fold of the knee
SEATED = ("egret", "flyer_mother", "janus", "ch2_window_clerk", "guest_chen", "guest_hong", "guest_zheng")
CHARACTERS = Path(__file__).resolve().parents[2] / "art/characters"


def flat_cut(normal: np.ndarray) -> np.ndarray:
    out = normal.copy()
    solid = normal[..., 3] > 0
    for y in range(int(len(normal) * BELOW_KNEE), len(normal)):
        if not solid[y].any():
            continue
        left = np.flatnonzero(solid[y])[0]
        if left + BEVEL < normal.shape[1] and solid[y, left + BEVEL]:
            out[y, left:left + BEVEL, :3] = normal[y, left + BEVEL, :3]
    return out


if __name__ == "__main__":
    for skin in SEATED:
        path = CHARACTERS / skin / "parts/leg_front_upper_sit_n.png"
        before = np.array(Image.open(path).convert("RGBA"))
        after = flat_cut(before)
        assert np.array_equal(before[..., 3], after[..., 3])
        if (before != after).any():
            Image.fromarray(after).save(path)
        print(f"{skin}: flat cut, {int((before != after).any(axis=2).sum())} pixels")
