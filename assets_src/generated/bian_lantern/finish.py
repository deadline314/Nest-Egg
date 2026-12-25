"""Bring the drawn lantern to Bian's own line weight and flat shading (NE-559), and to the size it has in the game.

    python assets_src/generated/bian_lantern/finish.py whole_s55961.png bian_lantern.png
    python assets_src/generated/bian_lantern/finish.py broken_s55962.png bian_lantern_broken.png --broken-from whole_s55961.png

He is 60 world pixels tall and his outer line is 0.1 to 0.15 of one; the lantern is 12 tall, so its thin lines and its 25 ribs would melt into grey.
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

HERE = Path(__file__).resolve().parent
HEIGHT = 480  # 40 pixels per world pixel
PAPER = (150, 848)  # rows between the wooden rings
RIBS = 9
INK = np.array([17, 15, 14])

ap = argparse.ArgumentParser()
ap.add_argument("source")
ap.add_argument("out")
ap.add_argument("--broken-from", help="the whole lantern this one was broken from: what differs is the hole")
args = ap.parse_args()
rgba = np.array(Image.open(HERE / args.source).convert("RGBA")).astype(float)
solid = ndimage.binary_opening(rgba[..., 3] > 200, iterations=1)
rgb = rgba[..., :3]
H, W = solid.shape
hole = np.zeros((H, W), bool)
if args.broken_from:
    whole = np.array(Image.open(HERE / args.broken_from).convert("RGBA")).astype(float)[..., :3]
    hole = (np.abs(rgb - whole).max(2) > 60) | ((rgb.mean(2) < 45) & (whole.mean(2) > 80))
    hole = ndimage.binary_fill_holes(ndimage.binary_closing(ndimage.binary_opening(hole, iterations=1), iterations=8))
    hole &= ndimage.binary_erosion(solid, iterations=8)
    rgb[505:635, 295:338] = rgb[480:500, 290:340].mean((0, 1))  # the burnt wick looked like a small hand
drawn = rgb.copy()
yy, xx = np.mgrid[0:H, 0:W]
paper = solid & (yy > PAPER[0]) & (yy < PAPER[1]) & (rgb.mean(2) > 62)
inside = ndimage.binary_fill_holes(ndimage.binary_closing(paper, iterations=6)) & solid

# the light behind the paper in flat steps instead of a gradient; the thin ribs go, stains and patches stay
weight = ndimage.gaussian_filter(paper.astype(float), 7) + 1e-6
smooth = np.dstack([ndimage.gaussian_filter(rgb[..., c] * paper, 7) / weight for c in range(3)])
flat = np.dstack([ndimage.median_filter(rgb[..., c], size=(23, 3)) for c in range(3)])
level = smooth.mean(2)
step = 13.0
stepped = (np.floor(level / step) + 0.5) * step
rgb = np.where(inside[..., None], np.clip(flat * (stepped / np.maximum(level, 1))[..., None], 0, 255), rgb)

# fewer, thicker ribs: a dark line with a darker band of paper under it, so the paper bulges between them
cx = float(xx[inside].mean())
half = np.array([max(1.0, inside[y].sum() / 2) for y in range(H)])
for i in range(1, RIBS + 1):
    y0 = PAPER[0] + (PAPER[1] - PAPER[0]) * i / (RIBS + 1)
    bend = np.interp(y0, [200, 400, 560, 660, 800], [26, 18, 5, -3, -14])
    line = y0 + bend * ((xx - cx) / half[int(y0)]) ** 2
    rgb[inside & (yy >= line - 3) & (yy < line + 3.5)] *= 0.36
    rgb[inside & (yy >= line + 3.5) & (yy < line + 16)] *= 0.86
if args.broken_from:  # no flame behind the paper any more
    rgb = rgb.mean(2, keepdims=True) * 0.6 + rgb * 0.4
    rgb *= 0.62
    drawn = drawn * 0.7
    soft = ndimage.gaussian_filter(hole.astype(float), 1.5)[..., None]
    rgb = rgb * (1 - soft) + drawn * soft
edge = solid & ~ndimage.binary_erosion(solid, iterations=8)
rgb[edge] = INK
wood = solid & ~inside
rgb[wood & ndimage.binary_dilation(inside, iterations=6)] = INK

out = np.dstack([rgb, solid * 255.0])
rows, cols = np.nonzero(solid)
out = out[rows.min():rows.max() + 1, cols.min():cols.max() + 1]
size = (round(out.shape[1] * HEIGHT / out.shape[0]), HEIGHT)
alpha = np.array(Image.fromarray(out[..., 3].astype(np.uint8)).resize(size, Image.LANCZOS)).astype(float)
# premultiplied, so no pale rim comes back at the edge
pre = np.dstack([np.array(Image.fromarray((out[..., c] * out[..., 3] / 255).astype(np.uint8)).resize(size, Image.LANCZOS)) for c in range(3)]).astype(float)
colour = np.clip(pre / np.maximum(alpha, 1)[..., None] * 255, 0, 255)
Image.fromarray(np.dstack([colour, alpha]).astype(np.uint8)).save(HERE / args.out)
print(args.out, size)
