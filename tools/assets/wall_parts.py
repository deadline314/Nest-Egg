"""Small things for indoor walls that were too clean (BG-140): what a room leaves on its wall, never plain filler.

Usage: python tools/assets/wall_parts.py [--only ID ...] [--sheet OUT.png]

Writes art/environment/scene_props/common/common__<id>{,_n}.png and the matching PropData. All lengths are world pixels (Rin is 58 high).
Marks and stains are half transparent, so they take the colour of whatever wall they are put on. Nothing here carries writing.
"""
from __future__ import annotations

import argparse
import random
import sys
import zlib
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import wear  # noqa: E402
from cel_facade import SS, Canvas, hexc, mix, mul, pal_of  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ART = "art/environment/scene_props/common"
DATA = "data/environment/scene_props/common"
K = 6  # texture pixels per world pixel
P = pal_of({"pal": {"ink": "#0d1014", "base": "#5a6068", "light": "#8d959c", "dark": "#23272c", "metal": "#5f676e", "metal_dark": "#363c42", "accent": "#7a4a2c"}})
PALE = (176, 184, 188)
GRIME = (14, 16, 18)


def tint(color, alpha: int) -> tuple:
    return tuple(int(v) for v in color[:3]) + (alpha,)


def wash(c: Canvas, pts: list, color: tuple, width: float = 0.0) -> None:
    """A see-through area (or a line of `width`) laid over what is already there; the plain canvas calls would punch a hole instead."""
    layer = Image.new("RGBA", c.col.size, tuple(color[:3]) + (0,))
    draw, scaled = ImageDraw.Draw(layer), [(x * SS, y * SS) for x, y in pts]
    if width:
        draw.line(scaled, fill=color, width=max(1, round(width * SS)), joint="curve")
    else:
        draw.polygon(scaled, fill=color)
    c.col.alpha_composite(layer)


def drips(c: Canvas, rng: random.Random, x: float, y: float, length: float, color=wear.RUST, alpha: int = 90) -> None:
    """A thin run-off that narrows and fades downwards."""
    u, half = c.u, rng.uniform(0.5, 0.9)
    for i in range(5):
        t0, t1 = i / 5, (i + 1) / 5
        a, b = half * (1 - 0.6 * t0) * u, half * (1 - 0.6 * t1) * u
        wash(c, [(x - a, y + length * t0 * u), (x + a, y + length * t0 * u), (x + b, y + length * t1 * u), (x - b, y + length * t1 * u)], tint(color, int(alpha * (1 - 0.8 * t0))))


def bolt(c: Canvas, rng: random.Random, x: float, y: float) -> None:
    drips(c, rng, x, y, rng.uniform(3, 9))
    c.ellipse(x, y, 0.75 * c.u, 0.75 * c.u, mix(wear.RUST, P["dark"], 0.4), 96, P["ink"], 0.25 * c.u)


def cut_cable(c: Canvas, x: float, y0: float, y1: float, bend: float, color) -> None:
    u = c.u
    pts = [(x, y0), (x + bend * 0.2 * u, y0 + (y1 - y0) * 0.5), (x + bend * u, y1)]
    c.line(pts, P["ink"], 1.5 * u, 150)
    c.line(pts, color, 0.8 * u, 168)
    c.line([(pts[2][0], pts[2][1] - 0.6 * u), (pts[2][0] + bend * 0.12 * u, pts[2][1] + 0.9 * u)], (178, 122, 74), 0.5 * u, 180)


def mark_screen(c: Canvas, rng: random.Random) -> None:
    """A wall screen was taken down: a pale patch with a dirty edge, its four bolts and the cables that fed it."""
    u, w, h = c.u, c.w, c.h
    x0, y0, x1, y1 = 2 * u, 9 * u, w - 2 * u, h - 11 * u
    patch = [(x0, y0), (x1, y0), (x1, y1 - 3 * u), (x1 - 4 * u, y1), (x0, y1)]
    wash(c, patch, tint(PALE, 44))
    wash(c, [(x0, y0), (x1, y0)], tint(GRIME, 130), 1.1 * u)
    wash(c, [(x0, y0), (x0, y1)], tint(GRIME, 80), 0.7 * u)
    wash(c, [(x1, y0), (x1, y1 - 3 * u)], tint(GRIME, 80), 0.7 * u)
    mid = w * 0.56
    c.rect(mid - 5 * u, y0 + 5 * u, mid + 5 * u, y0 + 11 * u, P["metal_dark"], 156, P["ink"], 0.35 * u, 80)   # the bracket stayed
    c.line([(mid - 4.4 * u, y0 + 5.6 * u), (mid + 4.4 * u, y0 + 5.6 * u)], P["light"], 0.4 * u, 184)
    for dx, long, col in ((-2.4, 17, P["dark"]), (0.4, 23, P["accent"]), (2.6, 14, P["metal"])):
        cut_cable(c, mid + dx * u, y0 + 10 * u, y0 + long * u, dx * 0.9, col)
    for x, y in ((x0 + 3 * u, y0 + 3 * u), (x1 - 3 * u, y0 + 3 * u), (x0 + 3 * u, y1 - 3 * u), (x1 - 5 * u, y1 - 4 * u)):
        bolt(c, rng, x, y)


def mark_lockers(c: Canvas, rng: random.Random) -> None:
    """Three lockers stood here: pale fields of different height, the rail they hung on, scratches where they were dragged off."""
    u, w, h = c.u, c.w, c.h
    step = w / 3.2
    for i, top in enumerate((8, 8, 13)):
        x0, x1 = (0.1 + i) * step, (0.1 + i + 0.94) * step
        wash(c, [(x0, top * u), (x1, top * u), (x1, h - u), (x0, h - u)], tint(PALE, (40, 30, 46)[i]))
        wash(c, [(x0, top * u), (x1, top * u)], tint(GRIME, 120), 1.0 * u)
        wash(c, [(x0, top * u), (x0, h - u)], tint(GRIME, 70), 0.6 * u)
    c.rect(1 * u, 11 * u, step * 2.1, 13 * u, P["metal_dark"], 160, P["ink"], 0.3 * u, 84)
    c.line([(1.5 * u, 11.5 * u), (step * 2.05, 11.5 * u)], P["light"], 0.4 * u, 186)
    for x in (4 * u, step * 1.05, step * 2.0):
        bolt(c, rng, x, 12 * u)
    for i in range(4):
        y = (0.55 + 0.1 * i) * h + rng.uniform(-2, 2) * u
        wash(c, [(step * 2.2, y), (step * 2.2 + rng.uniform(7, 11) * u, y + rng.uniform(-1.5, 3) * u)], tint(P["light"], 110), 0.4 * u)


def seep(c: Canvas, rng: random.Random) -> None:
    """Water comes through the joint above: a dark run in tongues of different length, a lime edge, a few drops still wet."""
    u, w, h = c.u, c.w, c.h
    tongues = ((0.09, 0.07, 0.30), (0.22, 0.09, 0.58), (0.36, 0.08, 0.42), (0.50, 0.10, 0.93), (0.63, 0.07, 0.52), (0.76, 0.09, 0.70), (0.90, 0.06, 0.26))
    for scale, alpha in ((1.0, 58), (0.62, 74)):  # the damp edge, then the wet middle: flat tones with round ends
        mask = Image.new("L", c.col.size, 0)
        draw = ImageDraw.Draw(mask)
        draw.polygon([(x * SS, y * SS) for x, y in ((w * 0.03, 0), (w * 0.97, 0), (w * (0.5 + 0.42 * scale), h * 0.2 * scale), (w * (0.5 - 0.42 * scale), h * 0.2 * scale))], fill=alpha)
        for x, half, deep in tongues:
            half, deep = half * w * scale, deep * h * (0.3 + 0.7 * scale)
            draw.rounded_rectangle([(x * w - half) * SS, -half * SS, (x * w + half) * SS, deep * SS], half * SS, fill=alpha)
        layer = Image.new("RGBA", c.col.size, GRIME + (0,))
        layer.putalpha(mask)
        c.col.alpha_composite(layer)
    for x, y0, y1 in ((0.2, 0.05, 0.4), (0.49, 0.1, 0.82), (0.74, 0.04, 0.5)):
        wash(c, [(x * w, y0 * h), ((x + 0.03) * w, y1 * h)], tint(PALE, 74), 0.5 * u)
    for x, y in ((0.51, 0.88), (0.77, 0.63), (0.23, 0.5)):
        c.ellipse(x * w, y * h, 0.5 * u, 0.9 * u, tint((190, 208, 214), 170), 176)


def soot(c: Canvas, rng: random.Random) -> None:
    """Years of cooking on the wall above a stove: smoke that spreads as it rises, broken into upright streaks, thinning out to nothing."""
    width, height = c.col.size
    noise = np.random.default_rng(rng.randrange(1 << 30))
    y, x = np.mgrid[0:height, 0:width]
    x, y = x / width - 0.5, 1.0 - y / height   # y: 0 at the stove, 1 at the top

    def grain(cols: int, rows: int) -> np.ndarray:
        cells = Image.fromarray((noise.random((rows, cols)) * 255).astype(np.uint8))
        return np.asarray(cells.resize((width, height), Image.Resampling.BICUBIC)) / 255.0

    spread = 0.10 + 0.34 * np.sqrt(y)
    edge = 1.0 - np.abs(x + 0.05 * (grain(1, 4) - 0.5)) / (spread * (0.7 + 0.5 * grain(9, 3)))
    rise = np.clip(y / 0.12, 0, 1) * np.clip((1.0 - y) / (0.25 + 0.45 * grain(7, 1)), 0, 1)
    dark = np.clip(edge * 1.6, 0, 1) * rise * (0.55 + 0.45 * grain(26, 5))
    layer = Image.new("RGBA", c.col.size, (24, 17, 12, 0))
    layer.putalpha(Image.fromarray((dark * 170).astype(np.uint8)))
    c.col.alpha_composite(layer)


def notice_frame(c: Canvas, rng: random.Random) -> None:
    """The duty frame of a room nobody runs: glass gone at one corner, torn corners of paper under the pins, one sheet left hanging."""
    u, w, h = c.u, c.w, c.h
    c.rect(1 * u, 1 * u, w - u, h - 5 * u, P["metal"], 170, P["ink"], 0.45 * u, 70)
    c.rect(2.4 * u, 2.4 * u, w - 2.4 * u, h - 6.4 * u, hexc("#3b3a33"), 118, P["ink"], 0.3 * u, 86)
    c.line([(1.5 * u, 1.6 * u), (w - 1.5 * u, 1.6 * u)], P["light"], 0.45 * u, 196)
    paper = hexc("#a7a698")
    for x, y, sx, sy in ((5, 5, 1, 1), (15, 5, -1, 1), (5, 15, 1, -1), (20, 5, 1, 1)):  # what stayed when the sheets were ripped off
        a, b = rng.uniform(2.4, 4.0), rng.uniform(2.2, 3.6)
        c.poly([(x * u, y * u), ((x + sx * a) * u, y * u), ((x + sx * a * 0.55) * u, (y + sy * b * 0.4) * u), ((x + sx * a * 0.4) * u, (y + sy * b * 0.75) * u), (x * u, (y + sy * b) * u)], mul(paper, 0.82), 140)
    left, top = 21.5, 5
    sheet = [(left, top), (left + 7.2, top + 1.6), (left + 5.0, top + 13.4), (left + 1.6, top + 12.0), (left - 1.8, top + 13.0)]
    wash(c, [((x + 0.7) * u, (y + 0.8) * u) for x, y in sheet], tint(GRIME, 120))
    c.poly([(x * u, y * u) for x, y in sheet], paper, 150, P["ink"], 0.22 * u)
    c.poly([((left + 3.2) * u, (top + 13.0) * u), ((left + 5.0) * u, (top + 13.4) * u), ((left + 5.5) * u, (top + 10.4) * u)], mul(paper, 0.66), 132)
    for x, y in ((5.6, 5.6), (14.4, 5.6), (5.6, 14.4), (22.2, 5.8)):
        c.ellipse(x * u, y * u, 0.55 * u, 0.55 * u, hexc("#8a3b30"), 196, P["ink"], 0.15 * u)
    glass = tint((150, 176, 184), 46)
    wash(c, [(2.6 * u, 2.6 * u), (w - 10 * u, 2.6 * u), (w - 13 * u, 7 * u), (w - 8 * u, 10 * u), (w - 14 * u, 16 * u), (12 * u, h - 6.6 * u), (2.6 * u, h - 6.6 * u), (2.6 * u, 2.6 * u)], glass, 0.4 * u)
    for x in (3 * u, w - 3 * u):
        drips(c, rng, x, h - 5 * u, 4.5)


def conduit_cut(c: Canvas, rng: random.Random) -> None:
    """Supply from above to a machine that is gone: two conduits, a box with its lid open, three ends taped off."""
    u, w, h = c.u, c.w, c.h
    for x, r in ((9.0, 1.5), (14.0, 1.0)):
        c.rect((x - r) * u, 0, (x + r) * u, h * 0.52, P["metal_dark"], 158, P["ink"], 0.3 * u, 84)
        c.line([((x - r * 0.45) * u, 0), ((x - r * 0.45) * u, h * 0.52)], P["light"], 0.45 * u, 186)
        for y in (6, 21):
            c.rect((x - r - 1.0) * u, y * u, (x + r + 1.0) * u, (y + 1.5) * u, P["metal"], 180, P["ink"], 0.25 * u, 80)
    c.rect(5 * u, 0.4 * u, 17 * u, 3.4 * u, P["metal"], 176, P["ink"], 0.35 * u, 76)   # where they come out of the wall
    y0, y1 = h * 0.5, h * 0.5 + 15 * u
    c.rect(3 * u, y0, 19 * u, y1, P["metal"], 172, P["ink"], 0.4 * u, 70)
    c.rect(5 * u, y0 + 2 * u, 17 * u, y1 - 2 * u, P["dark"], 100, P["ink"], 0.3 * u, 76)
    c.line([(3.6 * u, y0 + 0.7 * u), (18.4 * u, y0 + 0.7 * u)], P["light"], 0.45 * u, 198)
    for i in range(3):
        c.rect((6.4 + 3.4 * i) * u, y0 + 4 * u, (8.6 + 3.4 * i) * u, y0 + 6.4 * u, mix(P["accent"], P["dark"], 0.3 * i), 130, P["ink"], 0.2 * u)
    c.poly([(19 * u, y0), (25 * u, y0 + 2.5 * u), (25 * u, y1 + 2.5 * u), (19 * u, y1)], mul(P["metal"], 0.72), 146, P["ink"], 0.4 * u, 70)  # the lid
    for x, long, bend, col in ((8, 15, -2.0, P["accent"]), (11, 21, 1.4, P["dark"]), (14.4, 12, 2.4, P["metal"])):
        cut_cable(c, x * u, y1 - 4 * u, y1 + (long - 6) * u, bend, col)


def vent_loose(c: Canvas, rng: random.Random) -> None:
    """An air grille that came off: a dark opening with soot above it, the grille hanging from its last screw."""
    u, w, h = c.u, c.w, c.h
    wash(c, [(3 * u, 8 * u), (7 * u, 1 * u), (17 * u, 0), (24 * u, 2 * u), (27 * u, 8 * u)], tint(GRIME, 70))
    c.rect(2 * u, 7 * u, 28 * u, 20 * u, P["metal_dark"], 150, P["ink"], 0.4 * u, 70)
    c.rect(4 * u, 9 * u, 26 * u, 18 * u, (9, 11, 13), 60, P["ink"], 0.3 * u)
    c.line([(4.4 * u, 17.6 * u), (25.6 * u, 17.6 * u)], P["metal"], 0.5 * u, 150)
    a = (10.2 * u, 3.6 * u)                                   # its lower corner is still screwed to the frame
    dx, dy = (0.50, 0.866), (-0.866, 0.50)                    # along and across the hanging grille
    pt = lambda s, t: (a[0] + (s * dx[0] + t * dy[0]) * u, a[1] + (s * dx[1] + t * dy[1]) * u)  # noqa: E731
    wash(c, [(x + 0.9 * u, y + 0.9 * u) for x, y in (pt(0, 0), pt(24, 0), pt(24, 10), pt(0, 10))], tint(GRIME, 110))
    c.poly([pt(0, 0), pt(24, 0), pt(24, 10), pt(0, 10)], P["metal"], 176, P["ink"], 0.4 * u, 70)
    for t in (2.2, 4.4, 6.6, 8.4):
        c.line([pt(2, t), pt(22, t)], P["ink"], 0.9 * u, 96)
        c.line([pt(2, t + 0.8), pt(22, t + 0.8)], P["light"], 0.3 * u, 190)
    for x, y in ((25 * u, 9.4 * u), pt(1.2, 8.9)):
        c.ellipse(x, y, 0.6 * u, 0.6 * u, mix(wear.RUST, P["dark"], 0.3), 110, P["ink"], 0.2 * u)
    drips(c, rng, 25 * u, 20 * u, 7)


#        id: (painter, width, height, display name)
def pen_gate(c: Canvas, rng: random.Random) -> None:
    """The wire gate across an open loading door: a pipe frame, wide diamond mesh, a chain and padlock (ST-90)."""
    u, w, h = c.u, c.w, c.h
    x0, y0, x1, y1 = 1.4 * u, 1.4 * u, w - 1.4 * u, h - 0.8 * u
    mid, step = w / 2, 8.0 * u
    wire = mix(P["light"], P["metal"], 0.35)
    n = int((x1 - x0 + y1 - y0) / step) + 1
    for i in range(1, n):  # two sets of slanting wires, cut at the frame
        for up in (False, True):
            t = x0 + i * step
            a = (min(t, x1), y0 + max(0.0, t - x1))
            b = (x0 + max(0.0, t - (x0 + y1 - y0)), min(y1, y0 + t - x0))
            pts = [a, b] if not up else [(x0 + x1 - a[0], a[1]), (x0 + x1 - b[0], b[1])]
            c.line(pts, tint(P["ink"], 150), 0.7 * u, 120)
            c.line(pts, wire, 0.38 * u, 165)
    for x in (x0, mid - 0.9 * u, mid + 0.9 * u, x1):
        c.line([(x, y0), (x, y1)], P["ink"], 2.2 * u, 120)
        c.line([(x, y0), (x, y1)], P["metal"], 1.5 * u, 165)
        c.line([(x - 0.4 * u, y0), (x - 0.4 * u, y1)], P["light"], 0.35 * u, 190)
    for y in (y0, y0 + (y1 - y0) * 0.56, y1):
        c.line([(x0, y), (x1, y)], P["ink"], 2.2 * u, 120)
        c.line([(x0, y), (x1, y)], P["metal"], 1.5 * u, 165)
        c.line([(x0, y - 0.4 * u), (x1, y - 0.4 * u)], P["light"], 0.35 * u, 190)
    ky = y0 + (y1 - y0) * 0.56  # the lock, low enough to reach
    for i in range(5):
        c.ellipse(mid + (i - 2) * 1.5 * u, ky + (2.6 - 0.35 * (i - 2) ** 2) * u, 1.0 * u, 0.7 * u, P["dark"], 150, P["light"], 0.3 * u)
    c.rect(mid - 1.5 * u, ky + 3.0 * u, mid + 1.5 * u, ky + 6.0 * u, P["accent"], 185, P["ink"], 0.35 * u)


def door_light(c: Canvas, rng: random.Random) -> None:
    """Light that leaks out under a shut door: a bright slit and its short spill on the wet ground."""
    u, w, h = c.u, c.w, c.h
    warm = (255, 190, 110)
    c.rect(0.4 * u, 0, w - 0.4 * u, 0.7 * u, warm, None, glow=warm + (255,))
    c.poly([(0.4 * u, 0.7 * u), (w - 0.4 * u, 0.7 * u), (w, h), (0, h)], (90, 62, 36), None, glow=(150, 100, 52, 120))


def house_entry(broken: bool):
    """A street house's own door on three stone steps; `broken` is the same steps after something heavy took a corner off (ST-90)."""
    stone, worn = hexc("#59605f"), hexc("#828985")

    def paint(c: Canvas, rng: random.Random) -> None:
        u, w, h = c.u, c.w, c.h
        rise, mid = 6.0 * u, w / 2 - 2.0 * u
        top, half = h - 3 * rise, 15.5 * u
        c.rect(mid - half - 3 * u, 1 * u, mid + half + 3 * u, top, mix(stone, P["dark"], 0.35), 150, P["ink"], 0.8 * u)  # surround, door, three panels
        c.poly([(mid - half - 5 * u, 5 * u), (mid + half + 5 * u, 5 * u), (mid + half + 3.4 * u, 1 * u), (mid - half - 3.4 * u, 1 * u)], stone, 190, P["ink"], 0.7 * u)
        c.line([(mid - half - 3.4 * u, 1.6 * u), (mid + half + 3.4 * u, 1.6 * u)], worn, 0.6 * u, 200)
        door = hexc("#4a3527")
        c.rect(mid - half, 7 * u, mid + half, top, door, 96, P["ink"], 0.8 * u)
        for y0, y1 in ((22, 40), (43, 62)):
            for side in (-1, 1):
                x0, x1 = sorted((mid + side * 1.6 * u, mid + side * (half - 2.4 * u)))
                c.rect(x0, y0 * u, x1, y1 * u, mul(door, 0.72), 78, P["ink"], 0.45 * u)
                c.line([(x0, y1 * u), (x1, y1 * u)], mul(door, 1.45), 0.5 * u, 110)
        c.rect(mid - half + 2.4 * u, 10 * u, mid + half - 2.4 * u, 19 * u, hexc("#10161a"), 70, P["ink"], 0.6 * u)  # the light over the door, dark by day
        c.poly([(mid - 8 * u, 18.6 * u), (mid - 3 * u, 10.4 * u), (mid + 1 * u, 10.4 * u), (mid - 4 * u, 18.6 * u)], hexc("#26323a"), None)
        for _ in range(9):  # paint knocked off by years of boots and furniture, mostly low down
            x, y, r = mid + rng.uniform(-half + 2 * u, half - 2 * u), rng.uniform(46, 70) * u, rng.uniform(0.5, 1.3) * u
            c.poly([(x - r, y), (x, y - r * 0.8), (x + r * 1.3, y - r * 0.2), (x + r * 0.4, y + r)], mul(door, rng.choice((0.55, 1.5))), None)
        wash(c, [(mid - half, top - 9 * u), (mid + half, top - 6 * u), (mid + half, top), (mid - half, top)], tint(GRIME, 90))
        c.ellipse(mid + half - 3.6 * u, 42 * u, 1.3 * u, 1.3 * u, P["light"], 150, P["ink"], 0.4 * u)
        c.line([(mid - half, top - 5 * u), (mid + half, top - 5 * u)], mul(door, 0.6), 0.8 * u, 70)
        for i in range(3):  # widest at the bottom, each tread worn pale in the middle
            y, out = top + i * rise, half + (4 + i * 4.5) * u
            c.rect(mid - out, y, mid + out, y + rise, mul(stone, 0.92 - 0.1 * i), 150 + i * 20, P["ink"], 0.7 * u)
            c.rect(mid - out + 0.4 * u, y + 0.3 * u, mid + out - 0.4 * u, y + 1.7 * u, mix(stone, worn, 0.55), 190, None)
            c.line([(mid - 8 * u, y + 0.8 * u), (mid + 7 * u, y + 0.8 * u)], worn, 0.7 * u, 195)
        for _ in range(4):
            x = mid + rng.uniform(-18, 18) * u
            wash(c, [(x, h - rng.uniform(2, 5) * u), (x + rng.uniform(-1, 1) * u, h)], tint(GRIME, 120), 0.6 * u)
        if broken:  # the lower right corner is gone down to the rubble core
            out = half + 13 * u
            bite = [(mid + out + u, top + 2 * rise - 0.6 * u), (mid + out - 13 * u, top + 2 * rise - 0.6 * u), (mid + out - 10.5 * u, top + 2 * rise + 2.2 * u), (mid + out - 7 * u, top + 2 * rise + 2.8 * u),
                    (mid + out - 5.5 * u, h - 1.2 * u), (mid + out + u, h - 0.8 * u)]
            for layer in (c.dc, c.dh):
                layer.polygon([(x * SS, y * SS) for x, y in bite], fill=(0, 0, 0, 0) if layer is c.dc else 128)
            c.line([(mid + half + 8.5 * u, bite[0][1])] + bite[1:5], P["ink"], 1.2 * u, 100)
            c.line([(x - 0.8 * u, y + 0.5 * u) for x, y in bite[1:5]], worn, 1.0 * u, 175)
            c.line([(mid + out - 13 * u, top + 2 * rise), (mid + 3 * u, top + 2 * rise + 2.4 * u), (mid + 1 * u, h - 1.5 * u)], P["ink"], 0.6 * u, 95)
            for dx, r in ((-3.4, 1.7), (-0.6, 1.1), (1.6, 0.8)):
                c.poly([(mid + out + (dx - r) * u, h), (mid + out + (dx - 0.5 * r) * u, h - 1.5 * r * u), (mid + out + (dx + 0.8 * r) * u, h - 1.1 * r * u), (mid + out + (dx + r) * u, h)], stone, 160, P["ink"], 0.45 * u)
    return paint


def guard_door(is_open: bool):
    """The iron door to the guard room: riveted plates, a barred slit, a lever whose plate is burnt by a live wire (ST-90)."""
    iron, edge = hexc("#46504f"), hexc("#8b9694")

    def paint(c: Canvas, rng: random.Random) -> None:
        u, w, h = c.u, c.w, c.h
        x0, x1, y0 = 4.5 * u, w - 4.5 * u, 5.5 * u
        c.rect(0.6 * u, 0.8 * u, w - 0.6 * u, h, mix(iron, P["dark"], 0.45), 150, P["ink"], 0.9 * u)  # frame, bolted to the wall
        c.line([(1.4 * u, 1.7 * u), (w - 1.4 * u, 1.7 * u)], edge, 0.6 * u, 190)
        for y in (12, 34, 58):
            for x in (2.5 * u, w - 2.5 * u):
                c.ellipse(x, y * u, 0.8 * u, 0.8 * u, edge, 175, P["ink"], 0.3 * u)
        right = x1
        if is_open:  # nothing but dark inside, a step of floor catching light; the leaf stands edge-on at the hinge side
            c.rect(x0, y0, x1, h, hexc("#0b1013"), 40, P["ink"], 0.7 * u)
            c.poly([(x0, h), (x1, h), (x1 - 4 * u, h - 3.4 * u), (x0 + 6 * u, h - 3.4 * u)], hexc("#242b2d"), 60)
            right = x0 + 8.5 * u
        wide = (right - x0) / (x1 - x0)
        at = lambda v: x0 + v * u * wide  # noqa: E731
        span = (x1 - x0) / u
        c.rect(x0, y0, right, h - 0.6 * u, iron, 110, P["ink"], 0.8 * u)
        c.line([(at(0.8), y0 + 0.9 * u), (at(span - 0.8), y0 + 0.9 * u)], edge, 0.55 * u, 160)
        c.rect(at(5), 12 * u, at(span - 5), 18.5 * u, hexc("#0e1417"), 70, P["ink"], 0.7 * u)
        for i in range(1, 5):
            x = at(5 + (span - 10) * i / 5)
            c.line([(x, 12.3 * u), (x, 18.2 * u)], edge, 0.8 * u * max(wide, 0.5), 150)
        for y in (24, 56):  # two straps across, riveted
            c.rect(x0 + 0.4 * u, y * u, right - 0.4 * u, (y + 4) * u, mul(iron, 1.14), 145, P["ink"], 0.5 * u)
            for i in range(5):
                c.ellipse(at(2.5 + (span - 5) * i / 4), (y + 2) * u, 0.75 * u * max(wide, 0.5), 0.75 * u, edge, 185, P["ink"], 0.25 * u)
        for _ in range(7):
            x, y = rng.uniform(x0 + u, right - 2 * u), rng.uniform(28, 66) * u
            wash(c, [(x, y), (x + rng.uniform(0.6, 1.6) * u * wide, y), (x + 0.5 * u * wide, y + rng.uniform(3, 8) * u)], tint(hexc("#7a4526"), 110))
        wash(c, [(x0, h - 8 * u), (right, h - 5 * u), (right, h), (x0, h)], tint(GRIME, 110))
        if not is_open:  # the plate around the lever is black, and a stripped cable runs down the frame into it
            for reach, dark in ((1.0, 0.72), (0.62, 0.45)):  # scorched in tongues, longest upwards
                burnt = [(-5.6, 1.5), (-4.2, -2.6), (-3.4, -1.2), (-2.6, -7.5), (-1.2, -4.0), (0.2, -11.0), (1.4, -4.6), (2.8, -8.0), (4.4, -1.0), (4.4, 5.5), (1.0, 7.4), (-2.6, 6.2)]
                c.poly([(x1 + (min(x * reach, 4.4) - 5) * u, (42 + y * reach) * u) for x, y in burnt], mul(iron, dark), None)
            c.rect(x1 - 7.2 * u, 38 * u, x1 - 2.6 * u, 47 * u, mul(iron, 0.7), 150, P["ink"], 0.5 * u)
            c.line([(w - 1.6 * u, 0), (w - 1.9 * u, 27 * u), (w - 3.4 * u, 33 * u), (x1 - 3.4 * u, 38.4 * u)], P["ink"], 1.5 * u, 165)
            c.line([(w - 3.0 * u, 32 * u), (x1 - 3.4 * u, 38.2 * u)], hexc("#a9683c"), 0.8 * u, 175)
            c.line([(x1 - 4.8 * u, 41 * u), (x1 - 12 * u, 42.2 * u)], P["ink"], 3.0 * u, 200)
            c.line([(x1 - 4.8 * u, 40.8 * u), (x1 - 11.6 * u, 42 * u)], P["light"], 1.7 * u, 210)
    return paint


def door_intercom(c: Canvas, rng: random.Random) -> None:
    """A speaking box beside a locked door: slits, one worn button, a small lamp that is lit while somebody listens (ST-90)."""
    u, w, h = c.u * 0.72, c.w, c.h
    c.rect(w / 2 - 0.8 * u, 0, w / 2 + 0.8 * u, 4 * u, P["metal_dark"], 150, P["ink"], 0.4 * u)
    c.poly(Canvas.octagon(0.6 * u, 3 * u, w - 0.6 * u, h - 0.6 * u, 1.6 * u), P["metal"], 180, P["ink"], 0.8 * u)
    c.line([(2 * u, 3.9 * u), (w - 2.4 * u, 3.9 * u)], P["light"], 0.6 * u, 205)
    for i in range(4):
        c.line([(2.6 * u, (7 + i * 1.7) * u), (w - 2.6 * u, (7 + i * 1.7) * u)], P["ink"], 0.8 * u, 110)
    c.ellipse(w / 2 - 1.8 * u, h - 4.6 * u, 1.7 * u, 1.7 * u, P["light"], 205, P["ink"], 0.5 * u)
    c.ellipse(w - 3.0 * u, h - 4.8 * u, 1.0 * u, 1.0 * u, hexc("#ffb45c"), 190, P["ink"], 0.4 * u, glow=(255, 176, 84, 255))
    drips(c, rng, 2.4 * u, h - 2.4 * u, 2, wear.RUST, 120)


def wall_speaker(c: Canvas, rng: random.Random) -> None:
    """The corridor's loudspeaker: a flared horn on a bent bracket, its cable stapled up the wall (ST-90)."""
    u, w, h = c.u * 0.72, c.w, c.h
    c.line([(5 * u, 0), (5 * u, h * 0.42)], P["ink"], 1.5 * u, 120)
    c.line([(5 * u, 0), (5 * u, h * 0.42)], P["metal_dark"], 0.9 * u, 150)
    c.rect(2 * u, h * 0.36, 9 * u, h * 0.78, P["metal_dark"], 160, P["ink"], 0.7 * u)
    bolt(c, rng, 3.6 * u, h * 0.42)
    bolt(c, rng, 3.6 * u, h * 0.72)
    y = h * 0.57
    c.rect(8 * u, y - 3 * u, 13 * u, y + 3 * u, P["metal"], 175, P["ink"], 0.6 * u)
    c.poly([(13 * u, y - 3 * u), (w - 3.4 * u, y - 8.4 * u), (w - 3.4 * u, y + 8.4 * u), (13 * u, y + 3 * u)], hexc("#7c7f73"), 185, P["ink"], 0.8 * u)
    c.poly([(13.4 * u, y + 0.6 * u), (w - 3.8 * u, y + 2.4 * u), (w - 3.8 * u, y + 7.4 * u), (13.4 * u, y + 2.4 * u)], hexc("#575a51"), None)
    c.ellipse(w - 3.4 * u, y, 2.7 * u, 8.6 * u, hexc("#4b4e47"), 200, P["ink"], 0.7 * u)
    c.ellipse(w - 3.2 * u, y, 1.6 * u, 6.4 * u, hexc("#14181a"), 90)
    drips(c, rng, 20 * u, y + 6 * u, 4)


def watch_monitor(c: Canvas, rng: random.Random) -> None:
    """A black and white watch monitor on a wall arm; the dark glass (3,3.7)-(21.5,17.8) is left for a moving picture (ST-90)."""
    u, w, h = c.u * 0.74, c.w, c.h
    c.rect(w / 2 - 2.4 * u, h - 7 * u, w / 2 + 2.4 * u, h - 1 * u, P["metal_dark"], 140, P["ink"], 0.6 * u)
    c.rect(w / 2 - 7 * u, h - 2.6 * u, w / 2 + 7 * u, h - 0.5 * u, P["metal"], 160, P["ink"], 0.5 * u)
    c.poly(Canvas.octagon(0.6 * u, 0.8 * u, w - 0.6 * u, h - 5 * u, 2.2 * u), hexc("#696a60"), 185, P["ink"], 0.8 * u)
    c.line([(3 * u, 1.8 * u), (w - 3.4 * u, 1.8 * u)], hexc("#9a9b8d"), 0.7 * u, 210)
    c.poly(Canvas.octagon(3 * u, 4 * u, 30 * u, 25 * u, 2 * u), hexc("#24272a"), 120, P["ink"], 0.6 * u)
    c.poly(Canvas.octagon(4 * u, 5 * u, 29 * u, 24 * u, 1.6 * u), hexc("#11181b"), 100, None, glow=(96, 112, 112, 60))
    for i in range(5):
        c.line([(32 * u, (15 + 1.7 * i) * u), (36 * u, (15 + 1.7 * i) * u)], P["ink"], 0.6 * u, 120)
    c.ellipse(34 * u, 7.4 * u, 1.5 * u, 1.5 * u, P["metal_dark"], 205, P["ink"], 0.5 * u)
    c.ellipse(34 * u, 11.6 * u, 1.0 * u, 1.0 * u, P["metal_dark"], 205, P["ink"], 0.4 * u)


PARTS = {
    "mark_screen": (mark_screen, 46, 42, "拆走螢幕留下的印子"),
    "mark_lockers": (mark_lockers, 48, 56, "搬走置物櫃留下的印子"),
    "seep": (seep, 26, 58, "接縫滲下來的水痕"),
    "soot": (soot, 44, 62, "爐子上方的油煙痕"),
    "notice_frame": (notice_frame, 33, 27, "只剩紙角的公告框"),
    "conduit_cut": (conduit_cut, 27, 58, "拆掉機器後剩下的配線"),
    "vent_loose": (vent_loose, 30, 36, "掛著一顆螺絲的通風口"),
    "pen_gate": (pen_gate, 100, 70, "大滑門裡的鐵網門"),
    "door_light": (door_light, 22, 2, "門縫下的燈光"),
    "house_entry": (house_entry(False), 62, 90, "住家的門和石階"),
    "house_entry_broken": (house_entry(True), 62, 90, "缺了一角的石階"),
    "guard_door": (guard_door(False), 36, 74, "守衛室的鐵門"),
    "guard_door_open": (guard_door(True), 36, 74, "推開的守衛室鐵門"),
    "door_intercom": (door_intercom, 9, 15, "門邊的對講機"),
    "wall_speaker": (wall_speaker, 22, 18, "走廊的喇叭"),
    "watch_monitor": (watch_monitor, 28, 24, "看守用的黑白螢幕"),
}
# id -> extra lines of the PropData; "has_glow" also writes the picture's emissive layer.
EXTRA = {
    "house_entry": 'impacts = PackedStringArray("wood", "stone")\n',
    "house_entry_broken": 'impacts = PackedStringArray("wood", "stone")\n',
    "guard_door": 'impacts = PackedStringArray("metal", "arc")\narc_from = Vector2(0.62, 0.565)\narc_to = PackedVector2Array(0.78, 0.52, 0.86, 0.45, 0.72, 0.64, 0.56, 0.62)\narc_light = 0.35\n',
    "guard_door_open": 'impacts = PackedStringArray("metal")\n',
    "door_intercom": 'impacts = PackedStringArray("metal", "power")\nhas_glow = true\nlight_offset = Vector2(2.5, 4)\nlight_energy = 0.3\nlight_radius = 20.0\nlight_color = Color(1.0, 0.7, 0.36, 1)\n',
    "wall_speaker": 'impacts = PackedStringArray("metal", "power")\n',
    "watch_monitor": 'impacts = PackedStringArray("glass", "power")\nhas_glow = true\nglow_scan = 0.25\nlight_offset = Vector2(-2, -2)\nlight_energy = 0.3\nlight_radius = 40.0\nlight_color = Color(0.72, 0.84, 0.86, 1)\n',
    "pen_gate": 'impacts = PackedStringArray("metal")\n',
    "door_light": 'has_glow = true\nflicker = 0.12\nlight_offset = Vector2(11, 0)\nlight_energy = 0.35\nlight_radius = 26.0\nlight_color = Color(1.0, 0.74, 0.42, 1)\nground_shadow = false\n',
}

TRES = '''[gd_resource type="Resource" script_class="PropData" format=3]

[ext_resource type="Script" path="res://data/scripts/prop_data.gd" id="1_prop"]

[resource]
script = ExtResource("1_prop")
id = &"{id}"
display_name = "{name}"
texture = "res://{art}/{id}.png"
size = Vector2({w}, {h})
category = &"scene"
'''


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", nargs="*", default=[])
    ap.add_argument("--sheet", help="also write all parts side by side on a grey wall")
    args = ap.parse_args()
    shown = []
    for part, (paint, w, h, name) in PARTS.items():
        if args.only and part not in args.only:
            continue
        pid = f"common__{part}"
        rng = random.Random(zlib.crc32(pid.removesuffix("_broken").removesuffix("_open").encode()))
        canvas = Canvas(w * K, h * K, K, P["ink"], rng, transparent=True)
        canvas.wrap = False
        paint(canvas, rng)
        col, nrm, glow = canvas.finish()
        if "has_glow" in EXTRA.get(part, ""):
            glow.save(ROOT / ART / f"{pid}_glow.png", optimize=True)
        nrm.putalpha(Image.fromarray(np.where(np.asarray(col)[..., 3] > 0, 255, 0).astype(np.uint8)))
        col.save(ROOT / ART / f"{pid}.png", optimize=True)
        nrm.save(ROOT / ART / f"{pid}_n.png", optimize=True)
        (ROOT / DATA / f"{pid}.tres").write_text(TRES.format(id=pid, name=name, art=ART, w=w, h=h) + EXTRA.get(part, ""), encoding="utf-8", newline="\n")
        shown.append(col)
        print(f"ok    {pid:24} {col.width}x{col.height} px")
    if args.sheet:
        sheet = Image.new("RGBA", (sum(i.width + 40 for i in shown), max(i.height for i in shown) + 40), (74, 80, 84, 255))
        x = 20
        for im in shown:
            sheet.alpha_composite(im, (x, 20))
            x += im.width + 40
        sheet.convert("RGB").save(args.sheet)
    return 0


if __name__ == "__main__":
    from texture_import import finish_pipeline
    sys.exit(finish_pipeline(main()))
