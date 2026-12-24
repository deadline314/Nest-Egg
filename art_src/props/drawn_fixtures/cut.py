"""Cuts the drawn fixtures (NE-623) into game textures with normals. usage: D:/ComfyUI/.venv/Scripts/python.exe cut.py [out folder]
walkway: the whole span, taken piece by piece by the game. radio: with handle and antenna. alcove: the frame around the dark hole.
strips: the strips alone, a little see-through. torn_cable: the split end, pointing right. cable: its sheath straightened, repeats along x.
release_shackle: the orange link that marks everything a shot can cut loose; already cut out, only gets a normal."""
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else HERE.parents[2] / "art/props/drawn_fixtures"
sys.path.insert(0, str(HERE.parents[2] / "tools/assets"))
from depth_normals import depth_normal_map  # noqa: E402


def cut(name, threshold=26):
    """The picture without its plain background (colour difference from the corner, holes included)."""
    rgb = np.array(Image.open(HERE / f"{name}.png").convert("RGB"))
    away = np.abs(rgb.astype(np.int16) - rgb[4, 4].astype(np.int16)).max(axis=2)
    solid = cv2.morphologyEx((away > threshold).astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    core = cv2.erode(solid, np.ones((3, 3), np.uint8))
    rgb = cv2.inpaint(rgb, (1 - core).astype(np.uint8) & cv2.dilate(solid, np.ones((5, 5), np.uint8)), 3, cv2.INPAINT_TELEA)  # no pale rim
    return rgb, cv2.GaussianBlur(core.astype(np.float32), (3, 3), 0)


def save(name, rgb, alpha, size):
    """Shrinks with the colour weighted by the alpha, so nothing of the background comes back at the edges."""
    a = cv2.resize(alpha, size, interpolation=cv2.INTER_AREA)
    c = cv2.resize(rgb.astype(np.float32) * alpha[..., None], size, interpolation=cv2.INTER_AREA) / np.maximum(a, 1e-3)[..., None]
    picture = np.dstack([np.clip(c, 0, 255), a * 255]).astype(np.uint8)
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(picture).save(OUT / f"{name}.png", optimize=True)
    normal = depth_normal_map(picture.astype(np.float32) / 255, "pillow")[..., :3]
    Image.fromarray((normal * 255 + 0.5).astype(np.uint8)).save(OUT / f"{name}_n.png", optimize=True)
    print(name, size)


rgb, alpha = cut("walkway")
box = (slice(168, 358), slice(30, 1734))
save("walkway", rgb[box] * 0.92, alpha[box], (1344, 150))

rgb, alpha = cut("radio")
alpha[:, :140] = alpha[:, 905:] = 0
grey = rgb.astype(np.int16)
shadow = (np.arange(rgb.shape[0])[:, None] > 560) & (grey.min(axis=2) > 90)  # its painted shadow on the ground
alpha[shadow] = 0
alpha[590:] = 0
rows, columns = np.where(alpha > 0.5)
box = (slice(rows.min(), rows.max() + 1), slice(columns.min(), columns.max() + 1))
width = columns.max() - columns.min() + 1
save("radio", rgb[box], alpha[box], (152, round(152 * (rows.max() - rows.min() + 1) / width)))

rgb, alpha = cut("curtain")
k = rgb.shape[1] / 553.0  # measured on a picture 553 wide
frame = [round(v * k) for v in (19, 97, 543, 662)]
hole = [round(v * k) for v in (44, 121, 524, 662)]
x0, y0, x1, y1 = frame
hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV)
strip = ((hsv[..., 0] > 14) & (hsv[..., 0] < 42) & (hsv[..., 1] > 40) & (hsv[..., 2] > 60)).astype(np.uint8)
strip[:hole[1] + round(16 * k)] = strip[hole[3]:] = 0
strip[:, :hole[0]] = strip[:, hole[2]:] = 0
strip = cv2.morphologyEx(cv2.morphologyEx(strip, cv2.MORPH_CLOSE, np.ones((7, 7), np.uint8)), cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
alcove = rgb.astype(np.float32).copy()
depth = np.linspace(0.45, 1.0, hole[3] - hole[1])[:, None, None]
inside = alcove[hole[1]:hole[3], hole[0]:hole[2]]
rail = round(20 * k)
inside[rail:] = np.array([20, 26, 34]) * depth[rail:]
solid = np.zeros(rgb.shape[:2], np.float32)
solid[y0:y1, x0:x1] = 1.0
save("alcove", (alcove * 0.8)[y0:y1, x0:x1], solid[y0:y1, x0:x1], (384, 384))
dull = rgb.astype(np.float32)
level = dull.mean(axis=2, keepdims=True)
dull = (level + (dull - level) * 0.3) * np.array([0.92, 0.94, 0.95]) * 0.86
save("strips", dull[y0:y1, x0:x1], (cv2.GaussianBlur(strip.astype(np.float32), (3, 3), 0) * 0.86)[y0:y1, x0:x1], (384, 384))

rgb, alpha = cut("cable")
turn = cv2.getRotationMatrix2D((582.0, 668.0), 69.5, 1.0)
rgb = cv2.warpAffine(rgb, turn, rgb.shape[1::-1], flags=cv2.INTER_AREA)
alpha = cv2.warpAffine(alpha, turn, alpha.shape[1::-1], flags=cv2.INTER_AREA)
box = (slice(668 - 80, 668 + 80), slice(582 - 60, 582 + 180))
save("torn_cable", rgb[box], alpha[box], (96, 64))

# the sheath above the tape, read across the bend; mirrored at the end so it repeats without a seam
rgb, alpha = cut("cable")
rows = np.arange(20, 262)
solid = alpha[rows] > 0.5
middle = np.array([np.where(row)[0].mean() for row in solid])
middle = np.polyval(np.polyfit(rows, middle, 3), rows)
slope = np.gradient(middle)
across = np.linspace(-1.0, 1.0, 40)
half = np.median(solid.sum(axis=1)) * 0.5 * np.cos(np.arctan(slope)).mean() - 1.0
turn = 1.0 / np.hypot(1.0, slope)
xs = (middle[None, :] - across[:, None] * half * turn[None, :]).astype(np.float32)
ys = (rows[None, :] + across[:, None] * half * (slope * turn)[None, :]).astype(np.float32)
sheath = cv2.remap(rgb, xs, ys, cv2.INTER_LINEAR)
sheath = np.concatenate([sheath, sheath[:, ::-1]], axis=1)
save("cable", sheath, np.ones(sheath.shape[:2], np.float32), (256, 32))

picture = np.array(Image.open(HERE / "release_shackle.png").convert("RGBA")).astype(np.float32)
save("release_shackle", picture[..., :3], picture[..., 3] / 255, (picture.shape[1], picture.shape[0]))
