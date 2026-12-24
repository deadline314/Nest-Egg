"""Paint the steel door frame for the factory: old pale paint, chipped to the metal, so the frame stands off a dark sheet wall.

python tools/assets/paint_door_frame.py    writes door_parts__factory_frame{,_n}.png next to the steel one
"""
import shutil

import numpy as np
from PIL import Image, ImageFilter

PARTS = "art/environment/scene_props/door_parts/door_parts__"
PAINT = (0.56, 0.55, 0.47)
CHIPPED = 0.70
"""How much of the paint is left: noise above this shows bare steel."""
BOLTS = ((22, 93), (22, 546), (296, 93), (296, 546), (52, 15), (262, 15))
SEED = 7


def paint(frame):
    im = np.asarray(frame).astype(float) / 255
    h, w = im.shape[:2]
    rgb = im[..., :3]
    light = rgb @ [0.3, 0.59, 0.11]
    y, x = np.mgrid[0:h, 0:w]
    face = (((x > 10) & (x < 37)) | ((x > 283) & (x < 308)) | ((y > 9) & (y < 38) & (x > 10) & (x < 308))) & (y < 655)
    bare = (abs(x - 156) < 17) & (y < 40)  # the lamp housing
    for cx, cy in BOLTS:
        bare |= (abs(x - cx) < 13) & (abs(y - cy) < 13)
    bare |= (rgb[..., 0] > rgb[..., 2] * 1.25) & (light > 0.1)  # rust stays rust
    rng = np.random.default_rng(SEED)
    noise = sum(np.asarray(Image.fromarray((rng.random((h // s + 2, w // s + 2)) * 255).astype("uint8")).resize((w, h), Image.BICUBIC)) / 255.0 * k
                for s, k in ((26, 0.5), (9, 0.32), (4, 0.18)))
    edge = np.minimum.reduce([abs(x - 10), abs(x - 37), abs(x - 283), abs(x - 308)]).clip(0, 8) / 8
    chipped = noise + 0.10 * (1 - edge) + 0.13 * np.clip((y - 520) / 140, 0, 1) > CHIPPED  # worn first on corners and near the floor
    on = face & ~bare & ~chipped
    cover = np.asarray(Image.fromarray((on * 255).astype("uint8")).filter(ImageFilter.GaussianBlur(0.6)))[..., None] / 255.0
    out = im.copy()
    out[..., :3] = rgb * (1 - cover) + np.array(PAINT) * np.clip(0.30 + light * 3.1, 0.25, 1.15)[..., None] * cover
    lip = chipped & face & ~bare & ~np.roll(chipped, 1, 0)
    out[lip, :3] *= 0.55
    return Image.fromarray((out.clip(0, 1) * 255).round().astype("uint8"), "RGBA")


if __name__ == "__main__":
    paint(Image.open(PARTS + "steel_frame.png").convert("RGBA")).save(PARTS + "factory_frame.png", optimize=True)
    shutil.copyfile(PARTS + "steel_frame_n.png", PARTS + "factory_frame_n.png")
