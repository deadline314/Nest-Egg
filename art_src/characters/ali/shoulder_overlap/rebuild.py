"""Rebuild Ali's raised collar, the seated and walking shoulder overlaps and the side of the tunic behind the arm."""

from hashlib import sha256
from io import BytesIO
from pathlib import Path
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt


ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT / "tools/comfyui"))
from part_overlap import approved_pixels, extend_pixels, plain_cloth
from registered_layers import write_registered_file


SOURCE_SHA256 = "99cfbbf2c9dfba1bd28a7a75e4dfe8935ba89a5923eea9e19ab9e93c9305d718"
COLLAR_PIXELS_SHA256 = "c66ac558f33c97139301943fc6530be30dc4391a2ddc80fd1ab238b0e9d29a07"
# NE-250's approved raised-sleeve positions in the original illustration.
COLLAR_REGIONS = (
    (428, 431, 199, 203), (429, 432, 196, 199), (429, 432, 197, 200),
    (434, 437, 198, 201), (436, 439, 196, 199), (444, 447, 195, 198),
)
SEATED_CONTACT = ((434.1, 194.0, 1.55),)
WALKING_CONTACT = ((359.45, 411.2, 1.65), (359.60, 417.5, 1.65))
# The torso was cut out together with a whole short sleeve: it stayed behind her back as soon as the arm moved.
BACK = ((337.5, 228), (330, 242), (325, 262), (325, 290), (331, 318), (339, 345), (348, 372), (356, 394), (360, 404))
SLEEVE = ((*BACK, (358, 406), (300, 406), (300, 228)),)
HAIR_SPECKS = (((428.5, 180), (456, 180), (456, 202), (432, 202), (429, 199)),)  # loose dots in front of the throat
TUNIC_SIDE = (
    {"poly": (*BACK, (396, 402), (397, 352), (409, 330), (415, 300), (412, 268), (402, 244), (362, 226)), "color": (128, 157, 147)},
    {"poly": (*BACK, (372, 404), (366, 388), (355, 362), (346, 335), (338, 305), (333, 275), (334, 250)), "color": (77, 105, 103)},
    {"line": BACK, "width": 2.4, "color": (28, 34, 34)},
)


def build(work: Path) -> bytes:
    source = work / "07_refined/torso.png"
    original = approved_pixels(source, SOURCE_SHA256)
    alpha = original[:, :, 3]
    distances, (source_y, source_x) = distance_transform_edt(alpha < 210, return_indices=True)
    collar = original.copy()
    for left, right, top, bottom in COLLAR_REGIONS:
        region = np.s_[top:bottom, left:right]
        replace = (alpha[region] < 128) & (distances[region] < 8)
        local = collar[region]
        local[replace] = original[source_y[region][replace], source_x[region][replace]]
    if sha256(collar.tobytes()).hexdigest() != COLLAR_PIXELS_SHA256:
        raise ValueError(f"{source}: reconstructed raised sleeve differs from the approved pixels")
    del distances, source_y, source_x
    with BytesIO() as out:
        torso = extend_pixels(collar, SEATED_CONTACT + WALKING_CONTACT)
        Image.fromarray(plain_cloth(np.asarray(torso), erase=SLEEVE + HAIR_SPECKS, paint=TUNIC_SIDE)).save(out, format="PNG")
        return out.getvalue()


if __name__ == "__main__":
    work = Path(__file__).resolve().parents[1]
    write_registered_file(work / "overrides/refined/torso.png", build(work))
