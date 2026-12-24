"""Cuts the drawn booth (NE-621) into the pieces the game puts together. usage: D:/ComfyUI/.venv/Scripts/python.exe cut.py
booth: frame, inside and phone without the handset. handset: the handset on its hook with its cable. lit: what the lamp under the roof adds, drawn on top with the brightness of the moment."""
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[2] / "art/props/phone_booth"
sys.path.insert(0, str(HERE.parents[2] / "tools/assets"))
from depth_normals import depth_normal_map  # noqa: E402

BOX = (122, 64, 582, 1474)  # the booth in source.png
HANDSET = (240, 515, 303, 775)  # handset, hook and cable
DOORWAY = (190, 262, 498, 1440)
SIGN = (217, 147, 489, 203)
SCALE = 0.5

source = np.array(Image.open(HERE / "source.png").convert("RGB"))
h, w = source.shape[:2]

# The plain background goes; the pale rim it left along the straight sides goes with it.
flood = source.copy()
mask = np.zeros((h + 2, w + 2), np.uint8)
for seed in ((5, 5), (w - 6, 5), (5, h - 6), (w - 6, h - 6), (w // 2, 5), (w // 2, h - 6)):
    cv2.floodFill(flood, mask, seed, (255, 0, 255), (9,) * 3, (9,) * 3, cv2.FLOODFILL_FIXED_RANGE | (255 << 8) | cv2.FLOODFILL_MASK_ONLY)
solid = cv2.morphologyEx((mask[1:-1, 1:-1] == 0).astype(np.uint8), cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
solid = cv2.erode(solid, np.ones((5, 5), np.uint8))
alpha = cv2.GaussianBlur(solid.astype(np.float32), (3, 3), 0)

inner = cv2.erode(solid, np.ones((11, 11), np.uint8))
rim = ((solid == 1) & (inner == 0) & (source.max(axis=2) > 80)).astype(np.uint8)
rim[:135] = 0  # the light on the edge of the roof belongs there
source = cv2.inpaint(source, cv2.dilate(rim, np.ones((3, 3), np.uint8)) | (1 - solid), 4, cv2.INPAINT_TELEA)

# The handset: what is darker than the wall behind it, left of the phone.
x0, y0, x1, y1 = HANDSET
wall = source.copy()
column = cv2.GaussianBlur(source[y0:y1, x0 - 12:x0 - 2].astype(np.float32).mean(axis=1, keepdims=True), (1, 9), 0)
wall[y0:y1, x0:x1] = np.clip(column + np.random.default_rng(1).normal(0, 1.2, (y1 - y0, x1 - x0, 1)), 0, 255).astype(np.uint8)
gap = np.abs(source.astype(np.float32) - wall).max(axis=2)
piece = np.zeros((h, w), np.float32)
outline = np.array([(270, 524), (281, 521), (289, 523), (294, 528), (296, 538), (296, 552), (293, 558), (289, 559), (288, 575), (288, 608), (291, 609), (296, 616), (298, 624),
                    (296, 632), (290, 640), (284, 642), (272, 642), (264, 637), (260, 630), (259, 622), (261, 614), (266, 608), (267, 600), (266, 560), (262, 556), (259, 546),
                    (259, 536), (262, 528)], np.int32)  # its own shape: the dark handle and the dark wall are too close to tell apart by colour
shape = cv2.GaussianBlur(cv2.fillPoly(np.zeros((h, w), np.float32), [outline], 1.0), (3, 3), 0)
piece[y0:y1, x0:x1] = np.clip((gap[y0:y1, x0:x1] - 7) / 8, 0, 1)

piece *= cv2.boxFilter((piece > 0.5).astype(np.float32), -1, (5, 5)) > 0.45  # without specks of rust
piece[:642, :288] = piece[642:, 292:] = 0  # above the cable only the handset and the hook, below it only the cable
piece[560:642] = 0
piece = np.maximum(piece, shape)
cover = cv2.GaussianBlur(cv2.dilate(piece, np.ones((13, 13), np.uint8)), (9, 9), 0)[..., None]  # only where the handset hung
cover[:, x1:] = 0
body = (source * (1 - cover) + wall * cover).astype(np.uint8)
body[624:638, 327:384] = (34, 38, 50)  # the little plate carried marks that looked like letters

# The light: strongest under the roof, fading to the floor, and the lamp glass itself.
lit = np.zeros((h, w), np.float32)
dx0, dy0, dx1, dy1 = DOORWAY
lit[dy0:dy1, dx0:dx1] = (np.linspace(1, 0, dy1 - dy0) ** 1.6)[:, None] * 0.75
tone = body.astype(np.float32).mean(axis=2) / 60
lit *= np.clip(tone, 0.25, 1.3)
sx0, sy0, sx1, sy1 = SIGN
lit[sy0:sy1, sx0:sx1] = 1
lit = cv2.GaussianBlur(lit, (5, 5), 0) * solid


def save(name, rgb, a, box=BOX):
    bx0, by0, bx1, by1 = box
    image = Image.fromarray(np.dstack([rgb, (np.clip(a, 0, 1) * 255).astype(np.uint8)])[by0:by1, bx0:bx1])
    # Shrink with the colour weighted by its alpha, so no dark or pale rim comes back.
    image = image.convert("RGBa").resize((round((bx1 - bx0) * SCALE), round((by1 - by0) * SCALE)), Image.LANCZOS).convert("RGBA")
    OUT.mkdir(parents=True, exist_ok=True)
    image.save(OUT / f"{name}.png", optimize=True)
    return np.array(image, np.float32) / 255


booth = save("booth", body, alpha)
save("handset", source, piece)
save("lit", np.full_like(source, 255), lit)
Image.fromarray((depth_normal_map(booth, "flat")[..., :3] * 255 + 0.5).astype(np.uint8)).save(OUT / "booth_n.png", optimize=True)

# The same handset for the hand that takes it (weapons.json, handset): lying on its side, mouthpiece and cable end to the right, cups facing down.
hx0, hy0, hx1, hy1 = 252, 518, 300, 646
grip = np.dstack([np.clip(source * 1.9 + 14, 0, 255).astype(np.uint8), (shape * 255).astype(np.uint8)])[hy0:hy1, hx0:hx1]
grip = np.flipud(np.rot90(grip))
HELD = HERE.parents[2] / "art/weapons"
Image.fromarray(grip).save(HELD / "handset.png", optimize=True)
Image.fromarray((depth_normal_map(grip.astype(np.float32) / 255, "pillow")[..., :3] * 255 + 0.5).astype(np.uint8)).save(HELD / "handset_n.png", optimize=True)
print("handset", grip.shape)
