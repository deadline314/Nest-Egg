"""The chaser's run sheet (ST-89): run_sheet.gd draws it, this closes the bare patch the stretched arm leaves on his chest and writes the game file.

    python art_src/film/opening/run_sheet.py <png from run_sheet.gd>
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[3] / "art/film/opening/s2_gunner.webp"
CELL = (420, 440)
SHIRT = (150, 132, 108)

sheet = np.array(Image.open(sys.argv[1]).convert("RGBA"))
for top in range(0, sheet.shape[0], CELL[1]):
    for left in range(0, sheet.shape[1], CELL[0]):
        chest = sheet[top + 120:top + 260, left + 150:left + 245]
        rgb = chest[..., :3].astype(int)
        grey = (np.ptp(rgb, axis=2) < 26) & (rgb.min(axis=2) > 125) & (chest[..., 3] > 0)
        chest[grey, :3] = SHIRT
Image.fromarray(sheet).save(OUT, quality=92, method=6)
