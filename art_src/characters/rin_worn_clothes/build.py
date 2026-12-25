"""Rin's battered top and waist (NE-666): the whole clothes with grime and scuffs. The tears stay on the jacket and the legs.

Reads the whole parts (torso, pelvis) and writes torso_dmg and pelvis_dmg with their normal maps next to them.
Run from the repository root: python art_src/characters/rin_worn_clothes/build.py
"""
from pathlib import Path

import numpy as np
from PIL import Image

PARTS = Path("art/characters/rin/parts")
# The top is cut straight where it lies on the waist: its grime fades out over these last rows, or the cut shows as a line.
CUT_FADE = {"torso": 48}
GRIME = np.array([0.46, 0.42, 0.40])
# Scuffs in part pixels: centre, half length, half width, degrees.
SCUFFS = {
    "torso": [((184, 300), 30, 9, 62), ((78, 78), 20, 6, 8), ((188, 372), 26, 8, 80), ((70, 398), 22, 5, -10)],
    "pelvis": [((58, 104), 30, 9, 34), ((108, 142), 26, 7, 60)],
}


def clouds(shape, seed):
    """Soft blotches from 0 to 1 at two sizes."""
    rng = np.random.default_rng(seed)
    total = np.zeros(shape)
    for cell, weight in ((46, 0.6), (15, 0.4)):
        small = rng.random((shape[0] // cell + 3, shape[1] // cell + 3))
        big = Image.fromarray((small * 255).astype(np.uint8)).resize((shape[1], shape[0]), Image.BICUBIC)
        total += np.asarray(big) / 255.0 * weight
    return total


def scuff(shape, seed, centre, length, width, degrees):
    """One rubbed patch: fine broken streaks along one direction, fading out at the ends."""
    ys, xs = np.mgrid[0:shape[0], 0:shape[1]].astype(float)
    turn = np.radians(degrees)
    along = (xs - centre[0]) * np.cos(turn) + (ys - centre[1]) * np.sin(turn)
    across = -(xs - centre[0]) * np.sin(turn) + (ys - centre[1]) * np.cos(turn)
    grain = np.random.default_rng(seed).random((64, 24))
    column = np.clip((along / length + 1.0) * 0.5 * 23.0, 0, 22.99)
    row = np.clip((across / width + 1.0) * 0.5 * 63.0, 0, 62.99).astype(int)
    left = column.astype(int)
    streak = grain[row, left] * (1.0 - column + left) + grain[row, left + 1] * (column - left)
    inside = np.clip(1.0 - (along / length) ** 2 - (across / width) ** 2, 0.0, 1.0) ** 0.6
    return np.clip((streak - 0.5) * 3.0, 0.0, 1.0) * inside


for index, (name, patches) in enumerate(SCUFFS.items()):
    picture = np.asarray(Image.open(PARTS / f"{name}.png").convert("RGBA")).astype(float) / 255.0
    rgb, alpha = picture[..., :3], picture[..., 3:]
    shape = rgb.shape[:2]
    grain = np.random.default_rng(90 + index).random(shape)
    dirt = np.clip((clouds(shape, 11 + index) + (grain - 0.5) * 0.16 - 0.5) * 3.2, 0.0, 1.0) * 0.55
    for number, patch in enumerate(patches):
        dirt = np.maximum(dirt, scuff(shape, 30 + index * 10 + number, *patch) * 0.9)
    if name in CUT_FADE:
        dirt *= np.clip((shape[0] - 1.0 - np.arange(shape[0])) / CUT_FADE[name], 0.0, 1.0)[:, None]
    # The light strips keep their colour: the glow is drawn on top of them.
    strip = np.clip((np.minimum(rgb[..., 1], rgb[..., 2]) - rgb[..., 0] - 0.15) * 6.0, 0.0, 1.0)
    dirt = (dirt * (1.0 - strip))[..., None]
    rgb = rgb * (1.0 - dirt + GRIME * dirt)
    Image.fromarray((np.concatenate([rgb.clip(0, 1), alpha], 2) * 255 + 0.5).astype(np.uint8)).save(PARTS / f"{name}_dmg.png", optimize=True)
    Image.open(PARTS / f"{name}_n.png").save(PARTS / f"{name}_dmg_n.png", optimize=True)
