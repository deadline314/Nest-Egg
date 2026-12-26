"""Make adopted_rgba.png from design_s25702.png: the notch in the outline of the darned elbow is closed, the buttons are plain discs.

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/thorn_mother/01_design/compose.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
S = 4  # drawn four times larger, then reduced, so the new edges are as soft as the old ones
INK, HORN = (22, 20, 20), (92, 72, 48)
SHIFT = 12  # the notch is filled with the knitting this far to its right
ELBOW = [(296, 468), (293.5, 475), (293, 484), (293.5, 494), (295.5, 503), (299, 511)]  # the outline, top to bottom
BUTTONS = [(474, 271), (511, 349), (514, 401), (514, 465), (514, 522), (509.5, 571)]


def layer(size, draw):
    big = Image.new("RGBA", (size[0] * S, size[1] * S), (0, 0, 0, 0))
    draw(ImageDraw.Draw(big))
    return big.resize(size, Image.LANCZOS)


def up(points):
    return [(x * S, y * S) for x, y in points]


image = Image.open(HERE / "design_s25702.png").convert("RGBA")
before = np.asarray(image).copy()
hole = layer(image.size, lambda d: d.polygon(up([(295, 472), (302, 475), (304, 485), (303, 494), (299, 503), (295.5, 503), (293.5, 494), (293, 484)]), fill=(255,) * 4))
knit = image.transform(image.size, Image.AFFINE, (1, 0, SHIFT, 0, 1, 0))
knit.putalpha(hole.getchannel("A"))
image.alpha_composite(knit)
image.alpha_composite(layer(image.size, lambda d: d.line(up(ELBOW), fill=INK + (255,), width=int(2.6 * S), joint="curve")))
for x, y in BUTTONS:
    image.alpha_composite(layer(image.size, lambda d: d.ellipse(up([(x - 3.6, y - 4.4), (x + 3.6, y + 4.4)]), fill=HORN + (255,))))
image.save(HERE / "adopted_rgba.png")
changed = np.argwhere((np.asarray(image) != before).any(-1))
print("changed pixels", len(changed), "x", changed[:, 1].min(), changed[:, 1].max(), "y", changed[:, 0].min(), changed[:, 0].max())
