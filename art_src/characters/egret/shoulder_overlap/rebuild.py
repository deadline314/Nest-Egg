"""Rebuild Egret's oilskin overlap at the traced shoulder contacts and the side of the coat behind the arm."""

from io import BytesIO
from pathlib import Path
import sys

import numpy as np
from PIL import Image


ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT / "tools/comfyui"))
from part_overlap import approved_pixels, extend_overlap, plain_cloth
from registered_layers import write_registered_file


PARTS = {
    "torso": (
        "aec3e85d1a461e20b7467832bed14aa84deb257c22503049794ff790fc7a2d9d",
        ((457.85, 176.89, 2.6), (463.59, 176.54, 2.65), (469.33, 176.20, 2.55),
         (475.07, 175.85, 2.55), (452.46, 182.98, 2.5)),
        None,
    ),
    "arm_upper": (
        "1c6df6d498a761c1547b6ec69094cdd46ce7232dc085eb489f2f3ce3377eb366",
        ((439.90, 349.43, 2.8), (438.75, 355.07, 2.7), (437.60, 360.70, 2.6),
         (436.46, 366.33, 2.4)),
        440,  # Stop at the original atlas footprint.
    ),
}


# Behind the arm the coat was an armhole blurred into grey, the strap ended in the air and a bright strip was left beside the umbrella.
STRAP = ((414, 444), (404, 454.5), (372, 490), (330, 549))
LIGHT, SHADE, INK, WEB = (109, 109, 107), (60, 63, 63), (22, 24, 25), (37, 37, 35)
COAT_SIDE = (
    {"poly": ((342, 256), (356, 236), (385, 226), (425, 232), (440, 256), (444, 300), (441, 340), (428, 372), (408, 384), (336, 384)), "color": LIGHT},
    {"poly": ((334, 262), (343, 258), (350, 284), (362, 312), (380, 342), (398, 364), (410, 376), (408, 380), (408, 470), (334, 470)), "color": SHADE},
)
STRAP_END = ({"line": STRAP, "width": 15.5, "color": INK}, {"line": STRAP, "width": 12.5, "color": WEB})
BRIGHT_STRIP = (((315, 272), (332.5, 272), (326, 326), (314, 326)),)
PELVIS_SHA256 = "1aff98817baa8ea8a74f6477244c3f781545ae0b6e52f6d5aa9c6e494821c431"


def save_png(image: Image.Image) -> bytes:
    with BytesIO() as stream:
        image.save(stream, format="PNG")
        return stream.getvalue()


def build(work: Path) -> dict[str, bytes]:
    pelvis = approved_pixels(work / "07_refined/pelvis.png", PELVIS_SHA256)
    parts = {"pelvis": save_png(Image.fromarray(plain_cloth(pelvis, paint=STRAP_END)))}
    for name, (digest, contacts, last_column) in PARTS.items():
        source = work / "07_refined" / f"{name}.png"
        image = extend_overlap(source, digest, contacts, last_column=last_column)
        if name == "torso":
            image = Image.fromarray(plain_cloth(np.asarray(image), erase=BRIGHT_STRIP, paint=COAT_SIDE + STRAP_END))
        parts[name] = save_png(image)
    return parts


if __name__ == "__main__":
    work = Path(__file__).resolve().parents[1]
    for name, data in build(work).items():
        write_registered_file(work / "overrides/refined" / f"{name}.png", data)
