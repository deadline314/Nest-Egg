"""The courier's run and leap (ST-89): the legs of s2_run and the reaching arm of s2_leap are bent like a puppet, one cell a pose.

    python art_src/film/opening/courier_sheet.py

Writes s2_courier.webp (12 cells of running, 14 of the leap) and s2_courier_lit.webp, the same cells with only the side
the torch behind him reaches. Standing straight he is as tall as the gunner (TALL). Prints SPAN, HIP and HAND for courier.gd.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

HERE = Path(__file__).resolve().parent
ART = HERE.parents[2] / "art/film/opening"
CELL, FEET, COLUMNS = (420, 440), (200, 416), 6
TALL = 330.0
RUN, LEAP = 12, 14
THIN = 4.0                              # fewer source pixels than this under one on the sheet: the edge of a part
SIZE = TALL / 1070.0                    # his height in s2_run, straightened
LEAP_SIZE = SIZE * 0.89                 # s2_leap is drawn a little larger

# s2_run, in its own pixels
HIP, KNEE, ANKLE = np.array([708.0, 440.0]), np.array([640.0, 655.0]), np.array([500.0, 885.0])
NEAR_LEG = [(630, 402), (668, 398), (735, 404), (772, 430), (788, 498), (762, 552), (728, 628), (694, 696), (640, 762), (604, 812), (574, 926), (590, 1040), (380, 1040), (380, 900), (440, 850), (560, 650), (616, 540), (617, 470)]
ALL_LEGS = NEAR_LEG[:5] + [(822, 508), (940, 640), (940, 1040), (380, 1040), (380, 900), (440, 850), (560, 650), (616, 540), (617, 470)]
# s2_leap
LEAP_HIP, SHOULDER, ELBOW = np.array([652.0, 452.0]), np.array([850.0, 268.0]), np.array([985.0, 258.0])
LEAP_LEGS = [(180, 520), (520, 520), (505, 478), (560, 438), (600, 408), (642, 436), (700, 446), (786, 450), (800, 392), (1290, 370), (1290, 960), (180, 960)]
LEAP_ARM = [(838, 250), (866, 262), (930, 240), (990, 222), (1190, 180), (1200, 270), (1050, 300), (930, 322), (838, 340)]

# thigh and knee through one stride: phase, thigh from straight down (forward is +), knee bend, foot tilt (toe down is +)
STRIDE = [(0.0, 30, 14, -12), (0.15, 6, 32, 0), (0.35, -25, 12, 28), (0.50, -14, 80, 40), (0.65, 22, 112, 25), (0.80, 56, 84, 5), (0.92, 44, 28, -10), (1.0, 30, 14, -12)]
PUSH = 0.35                             # the foot leaves the ground here
# the leap: when, body, upper arm, elbow, leading thigh and knee, trailing thigh and knee, trailing foot
FLIGHT = [(0.0, -16, 62, 34, 66, 92, -28, 6, 34), (0.16, -12, 24, 18, 82, 62, -42, 10, 44), (0.36, -5, 0, 2, 84, 20, -52, 16, 46),
          (0.56, 3, -8, 0, 76, 12, -48, 34, 40), (0.76, 13, -30, -4, 58, 34, -26, 62, 30), (1.0, 22, -44, -6, 40, 58, 2, 74, 20)]


def between(keys, at):
    keys = np.array(keys, float)
    k = min(np.searchsorted(keys[:, 0], at, side="right") - 1, len(keys) - 2)
    u = (at - keys[k, 0]) / (keys[k + 1, 0] - keys[k, 0])
    return keys[k, 1:] + (keys[k + 1, 1:] - keys[k, 1:]) * u


def rotate(points, about, degrees):          # clockwise on the screen
    a = np.radians(degrees)
    d = points - about
    return about + np.stack([d[..., 0] * np.cos(a) - d[..., 1] * np.sin(a), d[..., 0] * np.sin(a) + d[..., 1] * np.cos(a)], -1)


def cut(image, outline, keep=True):
    mask = Image.new("L", image.size)
    ImageDraw.Draw(mask).polygon(outline, fill=255)
    mask = np.array(mask.filter(ImageFilter.GaussianBlur(1.2)), float) / 255.0
    out = np.array(image, float)
    out[..., 3] *= mask if keep else 1.0 - mask
    return out


class Piece:
    """Every pixel of a part and where it goes; three source pixels to one on the sheet, so dropping them leaves no holes."""

    def __init__(self, pixels):
        y, x = np.nonzero(pixels[..., 3] > 4)
        self.at = np.stack([x, y], -1).astype(float)
        self.colour = pixels[y, x] / 255.0

    def draw(self, cell, moved, shade=1.0):
        width, height = CELL
        total, weight = np.zeros((height * width, 4)), np.zeros(height * width)
        colour = self.colour.copy()
        colour[:, :3] *= colour[:, 3:] * shade
        low = np.floor(moved).astype(int)
        part = moved - low
        for dx in (0, 1):
            for dy in (0, 1):
                x, y = low[:, 0] + dx, low[:, 1] + dy
                w = np.abs(1 - dx - part[:, 0]) * np.abs(1 - dy - part[:, 1])
                inside = (x >= 0) & (x < width) & (y >= 0) & (y < height)
                index = y[inside] * width + x[inside]
                weight += np.bincount(index, w[inside], width * height)
                for c in range(4):
                    total[:, c] += np.bincount(index, w[inside] * colour[inside, c], width * height)
        over = (total / np.maximum(weight, THIN)[:, None]).reshape(height, width, 4)
        cell[:] = over + cell * (1.0 - over[..., 3:])


def along(points, a, b):
    d = b - a
    return (points - a) @ d / np.linalg.norm(d)


def smooth(low, high, x):
    u = np.clip((x - low) / (high - low), 0, 1)
    return u * u * (3 - 2 * u)


run, leap = Image.open(ART / "s2_run.webp").convert("RGBA"), Image.open(HERE / "s2_leap.webp").convert("RGBA")
leg = Piece(cut(run, NEAR_LEG))
seat = cut(run, NEAR_LEG)
seat[..., 3] *= 1.0 - smooth(30, 70, np.hypot(*(np.mgrid[0:run.height, 0:run.width][::-1] - np.array([708, 455])[:, None, None])) - 20)
seat = Piece(seat)
run_body = Piece(cut(run, ALL_LEGS, False))
leap_rest = cut(leap, LEAP_LEGS, False)
arm_mask = cut(leap, LEAP_ARM)
arm = Piece(arm_mask)
body_pixels = leap_rest.copy()
body_pixels[..., 3] = np.where((np.mgrid[0:leap.height, 0:leap.width][1] > 905) & (arm_mask[..., 3] > 0), 0, body_pixels[..., 3])
spots, count = ndimage.label(body_pixels[..., 3] > 4)          # crumbs the cut leaves by the coat tail
body_pixels[..., 3] *= spots == 1 + np.argmax(ndimage.sum_labels(np.ones(spots.shape), spots, range(1, count + 1)))
leap_body = Piece(body_pixels)

THIGH = np.degrees(np.arctan2(*(KNEE - HIP)))           # as drawn, forward is +
SHIN = np.degrees(np.arctan2(*(ANKLE - KNEE)))
AT_KNEE, AT_ANKLE = along(leg.at, HIP, KNEE) - np.linalg.norm(KNEE - HIP), along(leg.at, KNEE, ANKLE) - np.linalg.norm(ANKLE - KNEE)


def bend_leg(points, thigh, knee, foot):
    """thigh from straight down, knee bend, toe down; in s2_run's pixels, the hip stays."""
    shin = thigh - knee
    turn_thigh, turn_shin = THIGH - thigh, SHIN - shin
    upper = rotate(points, HIP, turn_thigh)
    knee_at = rotate(KNEE, HIP, turn_thigh)
    lower = rotate(points + knee_at - KNEE, knee_at, turn_shin)
    ankle_at = rotate(ANKLE + knee_at - KNEE, knee_at, turn_shin)
    toe = rotate(points + ankle_at - ANKLE, ankle_at, foot - 8.0)
    a, b = smooth(-45, 45, AT_KNEE)[:, None], smooth(-14, 14, AT_ANKLE)[:, None] * (AT_KNEE > 60)[:, None]
    return (upper * (1 - a) + lower * a) * (1 - b) + toe * b


def pose(near, far, hip, body, tilt):
    cell = np.zeros((CELL[1], CELL[0], 4))
    place = lambda points: (points - HIP) * SIZE + hip
    leg.draw(cell, place(bend_leg(leg.at, *far) + np.array([14.0, -4.0])), 0.66)
    seat.draw(cell, place(rotate(seat.at, HIP, tilt)))
    leg.draw(cell, place(bend_leg(leg.at, *near)))
    body(cell)
    return cell


solid = leg.colour[:, 3] > 0.5
lowest = lambda angles: bend_leg(leg.at, *angles)[solid][:, 1].max() - HIP[1]
cells, hips, hands = [], [], []
stance = [bend_leg(leg.at, *between(STRIDE, p)) for p in (0.02, PUSH - 0.02)]
under = [np.median(s[AT_ANKLE > 30][:, 0]) for s in stance]
span = (under[0] - under[1]) * SIZE / (PUSH - 0.04)
for i in range(RUN):
    phase = i / RUN
    near, far = between(STRIDE, phase), between(STRIDE, (phase + 0.5) % 1.0)
    step = phase % 0.5
    if step <= PUSH:                    # one foot on the ground carries him; between steps he floats a little
        up = lowest(near if phase < 0.5 else far)
    else:
        u = (step - PUSH) / (0.5 - PUSH)
        up = lowest(between(STRIDE, PUSH)) * (1 - u) + lowest(between(STRIDE, 0.0)) * u + 60.0 * u * (1 - u)
    hip = np.array([FEET[0], FEET[1] - up * SIZE])
    sway = 3.0 * np.sin(phase * 4 * np.pi)
    cells.append(pose(near, far, hip, lambda cell: run_body.draw(cell, (rotate(run_body.at, HIP, 4 + sway) - HIP) * SIZE + hip), 4 + sway))
    hips.append(hip)
for i in range(LEAP):
    body, upper, elbow, *legs = between(FLIGHT, i / (LEAP - 1))
    near, far = (legs[2], legs[3], legs[4]), (legs[0], legs[1], -20.0 + 0.2 * legs[1])
    hip = np.array([FEET[0], FEET[1] - lowest(between(STRIDE, PUSH)) * SIZE])
    place = lambda points: (rotate(points, LEAP_HIP, body) - LEAP_HIP) * LEAP_SIZE + hip
    bent = rotate(arm.at, ELBOW, elbow)
    fold = smooth(-22, 22, along(arm.at, SHOULDER, ELBOW) - np.linalg.norm(ELBOW - SHOULDER))[:, None]
    reach = rotate(arm.at * (1 - fold) + bent * fold, SHOULDER, upper)

    def draw_body(cell):
        arm.draw(cell, place(reach), 0.86)
        leap_body.draw(cell, place(leap_body.at))

    cells.append(pose(near, far, hip, draw_body, body + 18))
    hips.append(hip)
    hands.append(place(rotate(rotate(np.array([1150.0, 215.0]), ELBOW, elbow), SHOULDER, upper)) - FEET)

rows = -(-len(cells) // COLUMNS)
sheet, lit = np.zeros((CELL[1] * rows, CELL[0] * COLUMNS, 4)), np.zeros((CELL[1] * rows, CELL[0] * COLUMNS, 4))
for k, cell in enumerate(cells):
    top, left = k // COLUMNS * CELL[1], k % COLUMNS * CELL[0]
    alpha = cell[..., 3]
    straight = np.where(alpha[..., None] > 0.004, cell[..., :3] / np.maximum(alpha, 0.004)[..., None], 0)
    sheet[top:top + CELL[1], left:left + CELL[0]] = np.dstack([straight, alpha])
    # the torch is behind him: the light falls off from the edge that faces left, and his own folds break it up
    near_edge = np.zeros(CELL[::-1])
    for reach_px, share in ((5, 0.5), (14, 0.3), (30, 0.2)):
        blurred = np.array(Image.fromarray((alpha * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(reach_px / 2)), float) / 255
        shifted = np.zeros_like(blurred)
        shifted[:, reach_px:] = blurred[:, :-reach_px]
        near_edge += share * np.clip(1.0 - shifted, 0, 1)
    bright = straight.mean(-1)
    side = np.clip(near_edge * 1.5, 0, 1) * (0.35 + 0.65 * smooth(0.10, 0.42, bright))
    lit[top:top + CELL[1], left:left + CELL[0]] = np.dstack([np.clip(straight * 1.15 + 0.05, 0, 1), alpha * side])
for name, picture in (("s2_courier", sheet), ("s2_courier_lit", lit)):
    Image.fromarray((np.clip(picture, 0, 1) * 255 + 0.5).astype(np.uint8)).save(ART / f"{name}.webp", quality=92, method=6)
print("SPAN", round(span, 1))
print("HAND", [tuple(np.round(h).astype(int).tolist()) for h in hands])
print("HIP", [int(round(h[1] - FEET[1])) for h in hips])
