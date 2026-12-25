"""Rin's battered top and waist (NE-666): the whole clothes with grime and scuffs. The tears stay on the jacket and the legs.

Reads the whole parts (torso, pelvis) and writes torso_dmg and pelvis_dmg with their normal maps next to them.
Run from the repository root: python art_src/characters/rin_worn_clothes/build.py
"""
from pathlib import Path

import numpy as np
from PIL import Image

PARTS = Path("art/characters/rin/parts")
GRIME = np.array([0.46, 0.42, 0.40])
# The top is cut straight across where it lies on the waist, so the grime is one pattern over both parts as they sit on the
# standing body; one pattern for each part would show the cut as a line. Both parts change in the same step (armor_order).
SHEET = (584, 240)
# Upper left corner of each part on that sheet: column, row.
CORNERS = {"torso": (0, 0), "pelvis": (17, 398)}
# Scuffs on the sheet: centre, half length, half width, degrees.
SCUFFS = [((184, 300), 30, 9, 62), ((78, 78), 20, 6, 8), ((188, 372), 26, 8, 80), ((70, 398), 22, 5, -10), ((75, 502), 30, 9, 34), ((125, 540), 26, 7, 60)]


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


grain = np.random.default_rng(90).random(SHEET)
grime = np.clip((clouds(SHEET, 11) + (grain - 0.5) * 0.16 - 0.5) * 3.2, 0.0, 1.0) * 0.55
for number, patch in enumerate(SCUFFS):
    grime = np.maximum(grime, scuff(SHEET, 30 + number, *patch) * 0.9)

for name, (left, top) in CORNERS.items():
    picture = np.asarray(Image.open(PARTS / f"{name}.png").convert("RGBA")).astype(float) / 255.0
    rgb, alpha = picture[..., :3], picture[..., 3:]
    dirt = np.zeros(rgb.shape[:2])
    on_sheet = grime[top:top + dirt.shape[0], left:left + dirt.shape[1]]
    dirt[:on_sheet.shape[0], :on_sheet.shape[1]] = on_sheet
    # The light strips keep their colour: the glow is drawn on top of them.
    strip = np.clip((np.minimum(rgb[..., 1], rgb[..., 2]) - rgb[..., 0] - 0.15) * 6.0, 0.0, 1.0)
    dirt = (dirt * (1.0 - strip))[..., None]
    rgb = rgb * (1.0 - dirt + GRIME * dirt)
    Image.fromarray((np.concatenate([rgb.clip(0, 1), alpha], 2) * 255 + 0.5).astype(np.uint8)).save(PARTS / f"{name}_dmg.png", optimize=True)
    Image.open(PARTS / f"{name}_n.png").save(PARTS / f"{name}_dmg_n.png", optimize=True)
