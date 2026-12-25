"""Cut Bian's three extra hands out of their sheets and lay them on the character canvas (NE-559).

    python art_src/characters/bian/hands/cut_hands.py        writes overrides/refined/ of bian and bian_uncoated

Every hand keeps the place, size and direction of the approved one (wrist at the palm joint, fingers towards the fingertip joint), so opening and
closing a hand does not move the wrist. The green rod is taken out: what he holds shows above and below the fist. Prints the grasp points for the specs.
"""
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
SCALE = 3.3  # sheet pixels per picture pixel, see generate.py
SPEC = json.loads((ROOT / "tools/comfyui/specs/bian_side.json").read_text(encoding="utf-8"))
PALM, TIP = (np.array(SPEC["joints"][name], float) for name in ("palm", "fingertip"))
# name: sheet, box, wrist centre, centre of the rod inside the fist (box and points in sheet pixels), size correction
HANDS = {
    "hand_left": ("hands_s55921.png", (480, 100, 1020, 420), (497, 299), None, 0.97),
    "hand_grip": ("hands_s55921.png", (10, 440, 450, 930), (32, 726), (358, 720), 1.08),
    "hand_left_grip": ("far_fist_s55922.png", (515, 60, 940, 580), (531, 340), (815, 322), 1.08),
}
SKIN = np.array([181.0, 156.0, 134.0])


def cut(sheet: str, box: tuple) -> np.ndarray:
    page = np.array(Image.open(HERE / sheet).convert("RGBA")).astype(float)
    r, g, b, a = (page[..., i] for i in range(4))
    green = ndimage.binary_dilation(g - np.maximum(r, b) > 26, iterations=2)
    solid = (a > 200) & ~green
    window = np.zeros_like(solid)
    window[box[1]:box[3], box[0]:box[2]] = True
    label, _ = ndimage.label(solid & window)
    sizes = np.bincount(label.ravel())
    sizes[0] = 0
    hand = ndimage.binary_closing(label == sizes.argmax(), iterations=2) & ~green
    nails = hand & (page[..., :3].mean(2) > 178)  # the far hand's nails came out as white as paper
    page[nails, :3] = page[nails, :3] * 0.35 + SKIN * 0.65
    page[..., 1] = np.minimum(page[..., 1], np.maximum(page[..., 0], page[..., 2]))  # green light on the skin beside the rod
    page[..., 3] = hand * 255.0
    colour = page[..., :3]
    near = ndimage.distance_transform_edt(~hand, return_distances=False, return_indices=True)
    page[..., :3] = colour[near[0], near[1]]  # colour runs on under the clear pixels: resampling makes no pale or green rim
    return page


def place(page: np.ndarray, wrist: tuple, factor: float) -> tuple[Image.Image, callable]:
    angle = math.atan2(TIP[1] - PALM[1], TIP[0] - PALM[0])
    turn = np.array([[math.cos(angle), -math.sin(angle)], [math.sin(angle), math.cos(angle)]]) * (factor / SCALE)
    start = PALM - (TIP - PALM) / np.linalg.norm(TIP - PALM) * 5  # a little up the sleeve
    back = np.linalg.inv(turn)
    offset = np.array(wrist, float) - back @ start
    blurred = np.dstack([ndimage.gaussian_filter(page[..., c], 1.0) for c in range(4)])
    matrix = (back[0, 0], back[0, 1], offset[0], back[1, 0], back[1, 1], offset[1])
    layer = Image.fromarray(np.clip(blurred, 0, 255).astype(np.uint8), "RGBA").transform((1024, 1536), Image.AFFINE, matrix, Image.BICUBIC)
    return layer, lambda point: turn @ (np.array(point, float) - np.array(wrist)) + start


if __name__ == "__main__":
    for name, (sheet, box, wrist, rod, factor) in HANDS.items():
        layer, to_canvas = place(cut(sheet, box), wrist, factor)
        for skin in ("bian", "bian_uncoated"):
            folder = ROOT / "art_src/characters" / skin / "overrides/refined"
            folder.mkdir(parents=True, exist_ok=True)
            layer.save(folder / f"{name}.png")
        print(name, layer.getbbox(), "grasp", [round(float(v), 1) for v in to_canvas(rod)] if rod else "-")
