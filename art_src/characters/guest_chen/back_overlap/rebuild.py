"""Rebuild the back of Ms Chen's coat behind the arm: the cut left a torn strip there and a loose piece of the hem."""
from __future__ import annotations

from pathlib import Path
import sys

import numpy as np
from PIL import Image

WORK = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(WORK.parents[2] / "tools/comfyui"))
from part_overlap import approved_pixels, plain_cloth

SOURCE_SHA256 = {
    "torso": "52dc4fd683cf2ae10090c68f1ce7ed01caffae76e32f63b055a641e0a95893a4",
    "pelvis": "34602a2bc034b84746df7588317434109832a8e4e13d64a3f96eaaafd7b82b0c",
}
# The line of the back in the portrait, from under the hood to the hem.
BACK = ((368, 351), (363, 375), (361, 400), (361, 450), (362, 500), (366, 540), (371, 572), (370, 605), (366, 642))
INNER = ((402, 642), (404, 600), (410, 572), (425, 540), (424, 522), (408, 490), (401, 455), (392, 420), (372, 351))
CLOTH, SHADE, INK, TROUSERS = (91, 84, 57), (47, 50, 45), (18, 20, 19), (31, 32, 34)
TORN = ((340, 352), (368, 352), (384, 397), (396, 440), (400, 470), (406, 500), (418, 525), (418, 540), (408, 566), (402, 600), (400, 640), (398, 652), (389, 660), (340, 660))
COAT_BACK = (
    {"poly": ((391, 640), (403, 640), (402, 664), (388, 664)), "color": TROUSERS, "adds": True},
    {"poly": (*BACK, *INNER), "color": CLOTH, "adds": True},
    {"poly": (*BACK, (396, 642), (392, 600), (394, 560), (390, 500), (384, 440), (376, 390)), "color": SHADE},
    {"line": BACK, "width": 2.6, "color": INK, "adds": True},
    {"line": ((366, 642), (402, 643)), "width": 2.6, "color": INK, "adds": True},
)
ROWS = {"torso": (0, 600), "pelvis": (575, 700)}


def build(work: Path) -> None:
    for name, digest in SOURCE_SHA256.items():
        source = approved_pixels(work / f"07_refined/{name}.png", digest).copy()
        painted = plain_cloth(source, erase=(TORN,), paint=COAT_BACK)
        first, last = ROWS[name]
        source[first:last] = painted[first:last]
        out = work / f"overrides/refined/{name}.png"
        out.parent.mkdir(parents=True, exist_ok=True)
        Image.fromarray(source).save(out)


if __name__ == "__main__":
    build(WORK)
