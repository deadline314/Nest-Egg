"""Cuts the requested drawings out of their plain background and delivers them at the size that was asked for.
usage: D:/ComfyUI/.venv/Scripts/python.exe cut.py <folder with the drawings> <out folder> [name ...]"""
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

END = 1096  # where the burnt ladder stops (pixels of the drawing)
SRC, OUT = Path(sys.argv[1]), Path(sys.argv[2])
# name: (seed, file name, box the picture has to fit in, darkest grey that still counts as cast shadow)
ITEMS = {
    "dock_hook": (24012, "NE-613-dock-hook", (80, 128), 150),
    "blue_slippers": (24021, "NE-613-blue-slippers", (144, 56), 150),
    "ward_list": (24061, "NE-613-ward-list", (112, 80), 175),
    "burnt_ladder": (24076, "NE-605-burnt-ladder", (424, 60), 200),
    "ladders_down": (24072, "NE-605-ladders-down", (856, 110), 200),
    "boot_hooks": (24032, "NE-605-boot-hooks", (224, 256), 150),
    "glue_pot": (24077, "NE-605-glue-pot", (56, 64), 150),
    "request_book": (24074, "NE-605-request-book", (128, 88), 150),
    "request_slips": (24075, "NE-605-request-slips", (84, 64), 170),
    "closed_safe": (24042, "BG-148-E1", (328, 360), 170),
    "pallet_rack": (24051, "BG-148-E2", (896, 832), 180),
    "blue_container": (24052, "BG-148-E3", (1480, 648), 150),
    "target_sheets": (24053, "BG-148-E4", (264, 264), 170),
}


def cut(rgb, shadow, near=9, hole=60, grey=14):
    """Alpha: the background and the neutral grey shadows joined to it are out; outlines stop the fill."""
    spread = rgb.max(axis=2).astype(int) - rgb.min(axis=2)
    away = np.abs(rgb.astype(int) - rgb[4, 4].astype(int)).max(axis=2)
    plain = away <= near
    loose = plain | ((spread < grey) & (rgb.min(axis=2) >= shadow))
    count, label, stats, _ = cv2.connectedComponentsWithStats(loose.astype(np.uint8), connectivity=4)
    out = np.zeros(count, bool)
    for i in range(1, count):
        x, y, w, h, area = stats[i]
        touches = x == 0 or y == 0 or x + w == rgb.shape[1] or y + h == rgb.shape[0]
        out[i] = touches or (area > hole and (plain & (label == i)).sum() > 0.8 * area)
    solid = (~out[label]).astype(np.uint8)
    solid = cv2.morphologyEx(solid, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    count, label, stats, _ = cv2.connectedComponentsWithStats(solid)
    for i in range(1, count):
        if stats[i][4] < 400:
            solid[label == i] = 0
    core = cv2.erode(solid, np.ones((3, 3), np.uint8))
    return cv2.inpaint(rgb, (1 - core) & cv2.dilate(solid, np.ones((5, 5), np.uint8)), 3, cv2.INPAINT_TELEA), core


def specks(rgb, box, limit):
    """Small dark marks that look like letters or figures are taken out (bullet holes are bigger)."""
    x0, y0, x1, y1 = box
    part = rgb[y0:y1, x0:x1]
    grey = cv2.cvtColor(part, cv2.COLOR_RGB2GRAY)
    marks = (cv2.morphologyEx(grey, cv2.MORPH_CLOSE, np.ones((13, 13), np.uint8)).astype(int) - grey > 22).astype(np.uint8)
    count, label, stats, _ = cv2.connectedComponentsWithStats(marks)
    drop = np.zeros(marks.shape, np.uint8)
    for i in range(1, count):
        if max(stats[i][2], stats[i][3]) <= limit:
            drop[label == i] = 1
    part[:] = cv2.inpaint(part, cv2.dilate(drop, np.ones((5, 5), np.uint8)), 3, cv2.INPAINT_TELEA)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[3:] or ITEMS:
        seed, target, size, shadow = ITEMS[name]
        rgb = np.array(Image.open(SRC / f"{name}_s{seed}_0.png").convert("RGB"))
        if name == "target_sheets":
            specks(rgb, (360, 120, 660, 960), 12)
        if name == "boot_hooks":
            specks(rgb, (705, 370, 850, 480), 60)
        if name == "request_slips":  # white paper on a nearly white ground
            rgb, core = cut(rgb, 185, near=5, hole=10 ** 9, grey=9)
        else:
            rgb, core = cut(rgb, shadow)
        if name == "pallet_rack":  # the strip of floor under it: neutral and light, the posts are blue and the pallets brown
            floor = (rgb.max(axis=2).astype(int) - rgb.min(axis=2) < 26) & (rgb.min(axis=2) > 70)
            floor[:990] = False
            floor[:1020, 280:560] = floor[:1020, 750:1015] = False  # the wrapped goods
            floor[:1056, 160:206] = floor[:1056, 1070:1120] = False  # the posts
            core[cv2.morphologyEx(floor.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8)) > 0] = 0
        if name == "blue_container":
            core[:, (core > 0).sum(axis=0) < 100] = 0
        if name == "burnt_ladder":  # burnt through right behind the scorched rung, every rail at another place
            blue = rgb[:, 1030:1075].astype(np.float32)  # heat tint, not paint
            rgb[:, 1030:1075] = ((blue.mean(axis=2, keepdims=True) * 0.75 + blue * 0.25) * 0.55).astype(np.uint8)
            x = np.arange(rgb.shape[1])
            for y in range(rgb.shape[0]):
                core[y, x > END + 9 * np.sin(y * 0.55) + 7 * np.sin(y * 1.31)] = 0
        if name == "blue_slippers":  # both toes point the same way
            rows, columns = np.where(core > 0)
            middle = columns.min() + int(np.argmin((core[:, columns.min():columns.max()] > 0).sum(axis=0)[200:-200])) + 200
            right = slice(middle + 1, columns.max() + 1)
            rgb[:, right], core[:, right] = rgb[:, right][:, ::-1].copy(), core[:, right][:, ::-1].copy()
        rows, columns = np.where(core > 0)
        box = (slice(rows.min(), rows.max() + 1), slice(columns.min(), columns.max() + 1))
        rgb, alpha = rgb[box].astype(np.float32), core[box].astype(np.float32)
        h, w = alpha.shape
        if name == "blue_container":  # drawn too long: the middle is taken out so that it is a 20 foot container
            keep = round(h * size[0] / size[1] / 2)
            rgb, alpha = np.hstack([rgb[:, :keep], rgb[:, -keep:]]), np.hstack([alpha[:, :keep], alpha[:, -keep:]])
            h, w = alpha.shape
        scale = min(size[0] / w, size[1] / h)
        goal = (max(1, round(w * scale)), max(1, round(h * scale)))
        a = cv2.resize(alpha, goal, interpolation=cv2.INTER_AREA)
        c = cv2.resize(rgb * alpha[..., None], goal, interpolation=cv2.INTER_AREA) / np.maximum(a, 1e-3)[..., None]
        Image.fromarray(np.dstack([np.clip(c, 0, 255), a * 255]).astype(np.uint8)).save(OUT / f"{target}.png", optimize=True)
        print(target, goal)


if __name__ == "__main__":
    main()
