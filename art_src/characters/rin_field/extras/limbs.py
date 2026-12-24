"""Rin's arms and legs without what the cutting left on them (NE-626). Works on the cut parts and keeps the results as overrides for the next build:
- thigh: the patch where the holster was taken off had another colour than the leg around it and stood out behind the leg; a scrap of the suit hung on the front of the hip
- pelvis: a corner with a straight lower edge in front of the hip
- shin: ended in a dark shape as wide as the boot, painted over it; now it is a leg that goes down into the boot (the boot is drawn in front)
- boot, sleeves: pieces of the white background between the laces and the folds
usage: D:/ComfyUI/.venv/Scripts/python.exe limbs.py [folder with the parts as they were cut]   (default: the parts in the game; once, before anything else is done to them)"""
import sys
from pathlib import Path

import cv2
import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
sys.path.insert(0, str(ROOT / "tools/assets"))
from clean_rims import clean, peel   # noqa: E402
from fit_joints import edges, moved  # noqa: E402

PARTS = ROOT / "art/characters/rin/parts"
SOURCE = Path(sys.argv[1]) if len(sys.argv) > 1 else PARTS
PATCH = [(8, 172.5), (44, 174), (80, 177.5), (98, 180), (103, 186), (103.5, 192), (160, 197), (160, 271.5), (92, 269), (87, 290), (80, 297), (34, 298), (8, 298)]
BACK = [(-1, 150), (16, 150), (16.5, 172), (15.6, 215), (17.6, 262), (20.5, 290), (23.5, 312), (-1, 312)]   # what lies behind the leg's own outline
SCRAP = [(158.5, 44), (180, 30), (180, 126), (161, 126), (159, 100)]   # a piece of the suit on the front of the hip
HOLE = (70, 118)
FOLD = (108, 152)   # rows of the corner below the buttock
LACES = [(72, 24), (128, 24), (128, 100), (96, 110), (72, 60)]   # the loops with white between them
CALF_END = 285   # the row where the stocking disappears into the boot
KNEE_BACK = (400, 435, 21.6)   # rows of the thigh and the column its back edge ends at, where the shin goes on
GROIN = [(163.8, 97), (160.5, 104), (155, 112), (148.6, 121), (190, 121), (190, 97)]   # a corner of the pelvis with a straight lower edge; it stuck out in front of the bent hip
FRONT = (194, 276)   # rows where the front edge lost its outline


def read(name):
    return cv2.imdecode(np.fromfile(SOURCE / f"{name}.png", np.uint8), cv2.IMREAD_UNCHANGED)


def area(shape, points):
    mask = np.zeros(shape[:2], np.uint8)
    cv2.fillPoly(mask, [np.int32(np.round(np.array(points) * 16))], 1, shift=4)
    return mask


def even_out(rgba):
    """Moves the patch to the colours around it: the step at its border is spread smoothly over the inside, what is drawn on it stays."""
    solid = (rgba[..., 3] > 128).astype(np.uint8)
    patch = area(rgba.shape, PATCH) & solid
    ring = cv2.dilate(patch, np.ones((5, 5), np.uint8)) & cv2.dilate(1 - patch, np.ones((5, 5), np.uint8)) & solid
    colour = rgba[..., :3].astype(np.float32)
    inner, outer = (patch & (1 - ring)).astype(np.float32), ((1 - patch) & (1 - ring) & solid).astype(np.float32)

    def near(weight):
        total = cv2.GaussianBlur(weight, (0, 0), 2.2)
        return cv2.GaussianBlur(colour * weight[..., None], (0, 0), 2.2) / np.maximum(total, 1e-5)[..., None], total
    (inside, a), (outside, b) = near(inner), near(outer)
    step = outside - inside
    fixed = (ring > 0) & (a > 1e-3) & (b > 1e-3)
    region = (patch > 0) | (ring > 0)
    field = np.where(fixed[..., None], step, 0).astype(np.float32)
    field[region & ~fixed] = step[fixed].mean(axis=0)
    inside_leg = region.astype(np.float32)
    for _ in range(4000):   # a membrane held at the border; the edge of the leg is free
        total = cv2.blur(inside_leg, (3, 3))
        smooth = cv2.blur(field * inside_leg[..., None], (3, 3)) / np.maximum(total, 1e-5)[..., None]
        field = np.where((region & ~fixed)[..., None], smooth, field)
    moved = colour + field * (patch & (1 - ring))[..., None]
    result = cv2.inpaint(np.clip(moved, 0, 255).astype(np.uint8), ring, 3, cv2.INPAINT_TELEA)
    seam = cv2.dilate(ring, np.ones((15, 5), np.uint8)) & cv2.erode(solid, np.ones((3, 11), np.uint8))   # the rest of the line across the leg
    soft = cv2.GaussianBlur(result, (1, 41), 0.1, sigmaY=8)
    share = cv2.GaussianBlur(seam.astype(np.float32), (0, 0), 3)[..., None]
    result = (result * (1 - share) + soft * share)
    grain = np.random.default_rng(1).normal(0, 0.6, rgba.shape[:2])[..., None] * ring[..., None]
    rgba[..., :3] = np.clip(result + grain, 0, 255).astype(np.uint8)


def even_edge(rgba, side, rows, size):
    """Moves one edge (0 left, 1 right) of these rows onto a smooth line through them; what is drawn at the edge moves along."""
    was = np.stack(edges(rgba[..., 3] / 255.0))[:, rows]
    line = cv2.GaussianBlur(cv2.medianBlur(was[side].reshape(1, -1).astype(np.float32), 5), (0, 0), size, borderType=cv2.BORDER_REPLICATE)[0]
    ends = np.minimum(np.arange(len(line)), np.arange(len(line))[::-1]) / (2 * size)
    now = was.copy()
    now[side] += (line - was[side]) * np.clip(ends, 0, 1)
    return moved(rgba, was, now, rows.start)


def straight_edge(rgba, first, last, end):
    """The left edge of these rows on a straight line that arrives at column `end`: the back of the thigh turned outward at its cut end, and that stood out as a thorn behind the bent knee."""
    rows = slice(first, last)
    was = np.stack(edges(rgba[..., 3] / 255.0))[:, rows]
    now = was.copy()
    now[0] = np.linspace(was[0, 0], end, last - first)
    return moved(rgba, was, now, first)


def thigh(name):
    picture = read(name)
    if name == "leg_upper":
        even_out(picture)
    alpha = picture[..., 3]
    alpha[area(picture.shape, BACK) > 0] = 0
    left = edges(alpha / 255.0)[0]   # under the buttock a corner stood out; the outline goes straight on
    a, b = FOLD
    along = np.linspace(0, 1, b - a + 1)
    slope = [np.polyfit(np.arange(8), left[k], 1)[0] * (b - a) for k in (slice(a - 7, a + 1), slice(b, b + 8))]
    curve = (2 * along**3 - 3 * along**2 + 1) * left[a] + (along**3 - 2 * along**2 + along) * slope[0] + (3 * along**2 - 2 * along**3) * left[b] + (along**3 - along**2) * slope[1]
    for y, x in zip(range(a, b + 1), curve):
        cut = int(np.ceil(x))
        if cut > left[y]:
            alpha[y, :cut] = 0
            for k, share in enumerate((1.0, 0.8, 0.4)):
                picture[y, cut + k, :3] = (picture[y, cut + k, :3] * (1 - share) + np.array([24, 16, 14]) * share).astype(np.uint8)
    alpha[area(picture.shape, SCRAP) > 0] = 0
    picture = peel(picture)
    solid = cv2.morphologyEx((picture[..., 3] > 128).astype(np.uint8), cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9)))
    middle = slice(140, 330)
    picture[middle, :, 3][solid[middle] == 0] = 0
    picture = even_edge(picture, 1, slice(130, 340), 12)
    for y in range(*FRONT):   # the outline goes on: two dark pixels, a softer third one
        x = np.nonzero(picture[y, :, 3] > 128)[0].max()
        for k, share in enumerate((1.0, 0.85, 0.35)):
            picture[y, x - k, :3] = (picture[y, x - k, :3] * (1 - share) + np.array([24, 16, 14]) * share).astype(np.uint8)
    return clean(straight_edge(picture, *KNEE_BACK))


def shin(name):
    """Below the top of the boot the leg goes on, a little narrower towards its round end at the ankle."""
    picture = peel(read(name))
    if name.endswith("_dmg"):   # a grey hole in the bare skin
        picture[..., :3] = cv2.inpaint(picture[..., :3].copy(), cv2.circle(np.zeros(picture.shape[:2], np.uint8), HOLE, 7, 1, -1), 3, cv2.INPAINT_TELEA)
    height, width = picture.shape[:2]
    left, right = np.stack(edges(picture[..., 3] / 255.0))[:, CALF_END - 6:CALF_END].mean(axis=1)
    last = height - 4
    x = np.tile(np.arange(width, dtype=np.float32), (height, 1))
    y = np.tile(np.arange(height, dtype=np.float32)[:, None], (1, width))
    centre, half = (left + right) / 2, (right - left) / 2
    for row in range(CALF_END, height):
        down = (row - CALF_END) / (last - CALF_END)
        wide = half * (1 - 0.12 * down) * np.sqrt(max(1e-4, 1 - max(0.0, (row - (last - half)) / half) ** 2)) if row < last else 1e-3
        x[row] = centre + (np.arange(width) - centre) * half / max(wide, 1e-3)
        y[row] = CALF_END - 3
    out = cv2.remap(picture, x, y, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)
    out[:CALF_END] = picture[:CALF_END]
    return clean(out)


def pelvis(name):
    picture = read(name)
    picture[..., 3][area(picture.shape, GROIN) > 0] = 0
    return picture


def without_crumbs(picture, size=40):
    count, label, stats, _ = cv2.connectedComponentsWithStats((picture[..., 3] > 60).astype(np.uint8), connectivity=8)
    for k in range(1, count):
        if stats[k, cv2.CC_STAT_AREA] < size:
            picture[cv2.dilate((label == k).astype(np.uint8), np.ones((5, 5), np.uint8)) > 0, 3] = 0
    return picture


def save(name, picture):
    if name.startswith("leg_"):   # loose dots and one-pixel threads beside the outline
        solid = (picture[..., 3] > 0).astype(np.uint8)
        body = cv2.dilate(cv2.morphologyEx(solid, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)), np.ones((3, 3), np.uint8))
        picture[(solid == 1) & (body == 0), 3] = 0
    data = cv2.imencode(".png", picture, [cv2.IMWRITE_PNG_COMPRESSION, 9])[1]
    data.tofile(PARTS / f"{name}.png")
    data.tofile(HERE.parent / "overrides" / f"{name}.png")
    print(name, "done")


if __name__ == "__main__":
    for name in ("leg_upper", "leg_upper_dmg"):
        save(name, thigh(name))
    for name in ("leg_lower", "leg_lower_dmg"):
        save(name, shin(name))
    for name in ("pelvis", "pelvis_dmg"):
        save(name, pelvis(name))
    foot = read("foot")
    save("foot", without_crumbs(clean(peel(foot, 40, area(foot.shape, LACES) > 0))))
    for name in ("jacket_sleeve_upper", "jacket_sleeve_lower", "jacket_sleeve_upper_far", "jacket_sleeve_lower_far", "jacket_sleeve_lower_far_plain"):
        sleeve = read(name)
        save(name, without_crumbs(clean(peel(sleeve, 40, np.ones(sleeve.shape[:2], bool)))))
    for name in ("leg_upper_sit", "leg_upper_dmg_sit"):
        save(name, clean(peel(read(name))))
