"""Cuts out the reforged heat blade (level 10, NE-655) and makes its game pictures.

Usage (project root): python art_src/weapons/melee_blade_10/build.py [--sheet OUT.jpg]

source.png is the approved drawing on flat grey, vents painted hot. The game lights the vents itself, so here
  1. the grey is flooded away from the border and from the hole in the pommel,
  2. all painted orange becomes plain steel and three smudged vents are replaced by a clean one from the same drawing,
  3. the tones are matched to the first heat blade, so the two read as the same steel,
  4. the spots that were wiped smooth get the grain of the steel next to them,
  5. the vents are written as a separate glow picture: the game decides how many are lit.
Writes art/items/menu/thermal_blade_10{,_glow}.png and art/weapons/melee/melee_blade_10{,_glow}.png.
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[3]
MENU = ROOT / "art/items/menu"
HAND = ROOT / "art/weapons/melee"
HAND_SIZE = (232, 24)            # same canvas as the first blade: 29 x 3 world pixels
HOLE = (104, 291)                # inside the ring of the pommel
VENTS = (789, 841, 893, 947, 1001, 1055, 1110, 1162, 1220, 1277, 1336)  # centre of each vent
VENT_Y = 293.5
CLEAN = 947                      # the vent the smudged ones are copied from
SMUDGED = (789, 841, 1055, 1110, 1336)
# Places where the drawing was wiped smooth (menu picture coordinates), and how far away its own grain is taken from.
WIPED = (((1316, 78, 1482, 102), (0, 31)), ((616, 50, 642, 74), (-34, 0)))
EMBER = (255.0, 132.0, 46.0)
SLOT = ((-22, 6), (-9, -6), (20, -6), (8, 6))  # corners around the centre


def luma(rgb):
    return rgb @ np.array([0.299, 0.587, 0.114])


def cut_out(rgb):
    bg = np.median(rgb[:40].reshape(-1, 3), axis=0)
    flat = np.abs(rgb - bg).max(axis=2) < 17
    marks, _ = ndimage.label(flat)
    edge = np.unique(np.r_[marks[0], marks[-1], marks[:, 0], marks[:, -1], marks[HOLE[1], HOLE[0]]])
    outside = np.isin(marks, edge[edge > 0])
    solid = ndimage.binary_opening(~ndimage.binary_dilation(outside), iterations=1)
    marks, n = ndimage.label(solid)
    solid = marks == 1 + np.argmax(ndimage.sum(solid, marks, range(1, n + 1)))
    return np.asarray(Image.fromarray((solid * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7)), float) / 255.0


def cool(rgb):
    """Orange paint and its glow on the steel become steel of the same drawing."""
    warm = np.clip((rgb[..., 0] - rgb[..., 2] + 2.0) / 14.0, 0.0, 1.0)[..., None]
    grey = np.minimum(luma(rgb), rgb[..., 2] * 1.1)[..., None] * np.array([0.98, 0.99, 1.04])
    return rgb * (1.0 - warm) + grey * warm


def slots(size, scale, at=(0.0, 0.0), grow=0.0):
    big = Image.new("L", (size[0] * 4, size[1] * 4))
    draw = ImageDraw.Draw(big)
    for x in VENTS:
        draw.polygon([((x + dx * (1 + grow) - at[0]) * scale * 4, (VENT_Y + dy * (1 + grow) - at[1]) * scale * 4) for dx, dy in SLOT], fill=255)
    return np.asarray(big.resize(size, Image.LANCZOS), float) / 255.0


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--sheet")
    args = parser.parse_args()
    rgb = np.asarray(Image.open(Path(__file__).with_name("source.png")).convert("RGB"), float)
    alpha = cut_out(rgb)
    steel = cool(rgb)
    y0, y1, half = int(VENT_Y) - 9, int(VENT_Y) + 10, 27
    clean = steel[y0:y1, CLEAN - half:CLEAN + half].copy()
    fade = np.minimum(np.minimum(np.arange(2 * half), np.arange(2 * half)[::-1]) / 5.0, 1.0)[None, :, None]
    rows = np.minimum(np.minimum(np.arange(y1 - y0), np.arange(y1 - y0)[::-1]) / 3.0, 1.0)[:, None, None]
    for x in SMUDGED:
        here = steel[y0:y1, x - half:x + half]
        steel[y0:y1, x - half:x + half] = here + (clean - here) * fade * rows
    inside = slots((rgb.shape[1], rgb.shape[0]), 1.0)[..., None]
    steel *= 1.0 - 0.62 * inside

    old = np.asarray(Image.open(MENU / "thermal_blade.png").convert("RGBA"), float)
    want, have = luma(old[old[..., 3] > 250][:, :3]), luma(steel[alpha > 0.98])
    marks = [2, 25, 50, 75, 95, 99.5]
    value = luma(steel)
    mapped = np.interp(value, np.percentile(have, marks), np.percentile(want, marks))
    steel = np.clip(steel * (mapped / np.maximum(value, 1.0))[..., None], 0, 255)

    ys, xs = np.where(alpha > 0.5)
    box = (int(xs.min()) - 3, int(ys.min()) - 3, int(xs.max()) + 4, int(ys.max()) + 4)
    print("box", box, "size", box[2] - box[0], box[3] - box[1])
    fine = steel - ndimage.gaussian_filter(steel, (4, 4, 0))
    for (x0, top, x1, low), (dx, dy) in WIPED:
        x0, x1, top, low = x0 + box[0], x1 + box[0], top + box[1], low + box[1]
        soft = np.zeros(alpha.shape)
        soft[top + 3:low - 3, x0 + 8:x1 - 8] = 1.0
        soft = ndimage.gaussian_filter(soft, (1.5, 4))[top:low, x0:x1, None]
        steel[top:low, x0:x1] += (fine[top + dy:low + dy, x0 + dx:x1 + dx] - fine[top:low, x0:x1]) * soft
    steel = np.clip(steel, 0, 255)
    menu = Image.fromarray(np.dstack([steel, alpha * 255]).astype(np.uint8), "RGBA").crop(box)
    menu.save(MENU / "thermal_blade_10.png")
    lit = slots(menu.size, 1.0, box[:2], -0.12)
    Image.fromarray(np.dstack([np.full(lit.shape + (3,), EMBER), lit * 255]).astype(np.uint8), "RGBA").save(MENU / "thermal_blade_10_glow.png")

    scale = HAND_SIZE[0] / menu.width
    height = round(menu.height * scale)
    small = menu.convert("RGBa").resize((HAND_SIZE[0], height), Image.LANCZOS).convert("RGBA")
    body = np.asarray(small, float)
    first = np.asarray(Image.open(HAND / "melee_blade.png").convert("RGBA"), float)
    a, b = body[body[..., 3] > 200][:, :3], first[first[..., 3] > 200][:, :3]
    body[..., :3] = np.clip((body[..., :3] - a.mean(0)) * (b.std(0) / a.std(0)) + b.mean(0), 0, 255)
    canvas = Image.new("RGBA", HAND_SIZE)
    top = (HAND_SIZE[1] - height) // 2
    canvas.paste(Image.fromarray(body.astype(np.uint8), "RGBA"), (0, top))
    canvas.save(HAND / "melee_blade_10.png")
    vents = slots(HAND_SIZE, scale, (box[0], box[1] - top / scale), 0.15)
    Image.fromarray(np.dstack([np.full(vents.shape + (3,), EMBER), vents * 255]).astype(np.uint8), "RGBA").save(HAND / "melee_blade_10_glow.png")
    print("vents along the hand picture", [round(float((x - box[0]) * scale), 1) for x in VENTS], "row", round((VENT_Y - box[1]) * scale + top, 1))

    if args.sheet:
        sheet = Image.new("RGB", (1700, 900), (118, 118, 124))
        big = Image.open(MENU / "thermal_blade.png").convert("RGBA")
        sheet.paste(big.resize((1680, 172)), (10, 10), big.resize((1680, 172)))
        sheet.paste(menu, (10, 200), menu)
        orange = Image.new("RGBA", menu.size, (255, 120, 40, 0))
        orange.putalpha(Image.fromarray((lit * 255).astype(np.uint8)))
        hot = Image.alpha_composite(menu, orange)
        sheet.paste(hot, (10, 390), hot)
        for i, name in enumerate(["melee_blade.png", "melee_blade_10.png"]):
            hand = Image.open(HAND / name).convert("RGBA").resize((1392, 144), Image.NEAREST)
            sheet.paste(hand, (10, 580 + i * 155), hand)
        sheet.save(args.sheet, quality=92)


if __name__ == "__main__":
    main()
