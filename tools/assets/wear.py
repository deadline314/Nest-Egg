"""Damage with a cause, for the life-size street fronts (BG-140). Every piece is placed by hand in facades.json ("items"), never
scattered: rust runs down from iron, plaster falls off where water gets in, a plate covers a hole somebody had to close.

  {"t": "peel", "cx", "y", "w", "h", "under": "brick" | "rebar"}   plaster or concrete broken away; y = middle of the hole
  {"t": "rust", "x", "y", "w", "h"}                               run-off below something made of iron; y = where it starts
  {"t": "plate", "cx", "y", "w", "h"}                             steel sheet bolted over a hole; y = its middle
  {"t": "boards", "cx", "y", "w", "h"}                            planks over a dead window; y = the lower edge of the glass
  {"t": "lockbar", "cx", "y", "w"}                                iron bar with a padlock across a door nobody can open (BG-165)
  {"t": "smash", "cx", "y", "w", "h"}                             broken panes in a dark window of the same place and size
  {"t": "damp", "h"}                                              rising damp along the foot of the wall (wraps around the module)
  {"t": "bite", "pts": [[x, y], ...], "under"}                    a piece of the wall or parapet is gone: open sky above the line; y is
                                                                 counted DOWN from the top of the module, first and last point on its outline
  {"t": "rubble", "cx", "w", "h"}                                 what came down, still lying at the foot of the wall
  {"t": "brace", "x", "w", "h"}                                   raking steel prop holding a wall up, foot at x, head at x + w
Lengths in logical px; heights are counted from the foot of the module, like every other item.
"""
from __future__ import annotations

import math
import random

from cel_facade import Canvas, hexc, mix, mul

RUST = hexc("#74452b")
BRICK = hexc("#4d3a35")
WOOD = hexc("#5b5348")
WHITE = (255, 255, 255)


def _hole(rng: random.Random, cx: float, cy: float, rx: float, ry: float, u: float) -> list:
    """A broken outline in ledges: every few rows the break jumps sideways, wide in one place and narrow in another, never round."""
    rows = max(4, int(2 * ry / (4.2 * u)))
    left, right = [], []
    belly = rng.uniform(0.35, 0.7)
    drift = rng.choice((-1, 1)) * rng.uniform(0.15, 0.35)
    for i in range(rows + 1):
        t = i / rows
        half = rx * (0.28 + 0.72 * max(0.0, 1.0 - abs(t - belly) * 1.5))
        mid = cx + rx * drift * (t - 0.5) * 2
        y = cy - ry + 2 * ry * t
        lx, rx_ = max(cx - rx, mid - half * rng.uniform(0.72, 1.08)), min(cx + rx, mid + half * rng.uniform(0.72, 1.08))
        jog = rng.uniform(0.6, 2.4) * u
        left += [(lx, y), (lx - jog * rng.choice((-1, 0.4)), y + rng.uniform(1.6, 2.8) * u)]
        right += [(rx_, y), (rx_ + jog * rng.choice((-1, 0.4)), y + rng.uniform(1.6, 2.8) * u)]
    return left + right[::-1]


def peel(c: Canvas, p: dict, rng: random.Random, cx: float, cy: float, w: float, h: float, under: str) -> None:
    u = c.u
    pts = _hole(rng, cx, cy, w * u / 2, h * u / 2, u)
    c.poly([(x - 0.7 * u, y - 0.7 * u) for x, y in pts], mix(p["base"], p["light"], 0.3), 150)      # loose skin around the hole
    c.poly([(x + 0.8 * u, y + 0.8 * u) for x, y in pts], mix(p["base"], p["light"], 0.75), 158)     # broken edge that faces the light
    x0, x1, y0, y1 = cx - w * u / 2 - 3 * u, cx + w * u / 2 + 3 * u, cy - h * u / 2, cy + h * u / 2 + 3 * u
    c.poly(pts, p["mortar"], 92)
    with c.clip(pts):
        if under == "rebar":
            c.rect(x0, y0, x1, y1, mul(p["base"], 0.62), 96)
            for _ in range(int(w * h / 26)):  # crushed stone in the concrete
                gx, gy, g = rng.uniform(x0, x1), rng.uniform(y0, y1), rng.uniform(0.5, 1.2) * u
                c.poly([(gx - g, gy), (gx, gy - g * 0.8), (gx + g, gy - g * 0.1), (gx + g * 0.3, gy + g * 0.8)], mul(p["base"], rng.choice((0.48, 0.86))), 108)
            for k in range(max(2, int(w / 7))):
                bx = x0 + (k + 0.6) * 7.0 * u
                c.line([(bx, y0), (bx + rng.uniform(-1.4, 1.4) * u, y1)], p["ink"], 1.7 * u, 90)
                c.line([(bx, y0), (bx + rng.uniform(-0.6, 0.6) * u, y1)], RUST, 1.0 * u, 160)
        else:
            row, y = 0, y0 - rng.uniform(0, 2) * u
            while y < y1:
                x = x0 - (4.5 * u if row % 2 else 0) - 1 * u
                while x < x1:
                    tone = mul(BRICK, rng.choice((0.72, 0.86, 1.0)))
                    c.rect(x + 0.3 * u, y + 0.3 * u, x + 8.7 * u, y + 3.7 * u, tone, 132)
                    c.rect(x + 0.3 * u, y + 0.3 * u, x + 8.7 * u, y + 0.9 * u, mix(tone, p["light"], 0.4), 146)
                    x += 9.0 * u
                y += 4.0 * u
                row += 1
        for a, b in zip(pts, pts[1:] + pts[:1]):  # the plaster is thick: it shades the wall behind it on the upper left
            if (a[0] + b[0]) / 2 - cx + ((a[1] + b[1]) / 2 - cy) < 0:
                c.line([a, b], mix(p["ink"], p["mortar"], 0.4), 2.0 * u, 84)
    c.poly(pts, None, None, p["ink"], 0.3 * u, 74)


def bite(c: Canvas, p: dict, rng: random.Random, points: list, under: str) -> None:
    """The top of the wall has come down along `points`: broken in brick-sized steps, the core shows below the break, bars stick out of concrete."""
    u = c.u
    c.wrap = False
    line = [(points[0][0] * u, points[0][1] * u)]
    for (ax, ay), (bx, by) in zip(points, points[1:]):
        n = max(1, int(math.hypot(bx - ax, by - ay) / 5.0))
        for i in range(1, n + 1):
            x = (ax + (bx - ax) * i / n) * u
            y = (ay + (by - ay) * i / n + (rng.uniform(-1.6, 1.6) if i < n else 0.0)) * u
            line += [(x - rng.uniform(0.0, 1.6) * u if i < n else x, line[-1][1]), (x, y)]  # down or up in a step, never a slope
    core = [(x, y + (4.6 + 2.6 * math.sin(i * 1.7)) * u) for i, (x, y) in enumerate(line)]
    left, right = line[0][0], line[-1][0]
    with c.clip([(left, 0)] + core + [(right, 0)]):
        top, foot = min(y for _, y in line), max(y for _, y in core)
        c.rect(left, 0, right, foot, p["mortar"] if under == "brick" else mul(p["base"], 0.62), 104)
        y, row = top, 0
        while under == "brick" and y < foot:
            x = left - (4.5 * u if row % 2 else 0)
            while x < right:
                tone = mul(BRICK, rng.choice((0.72, 0.86, 1.0)))
                c.rect(x + 0.3 * u, y + 0.3 * u, x + 8.7 * u, y + 3.7 * u, tone, 132)
                c.rect(x + 0.3 * u, y + 0.3 * u, x + 8.7 * u, y + 0.9 * u, mix(tone, p["light"], 0.4), 146)
                x += 9.0 * u
            y, row = y + 4.0 * u, row + 1
        c.line(core, p["ink"], 0.7 * u, 80)
    with c.clip([(left, 0)] + line + [(right, 0)]):
        c.rect(left, 0, right, max(y for _, y in line) + u, (0, 0, 0, 0), 128)
    c.line(line, p["ink"], 0.6 * u, 90)
    c.line([(x, y + 0.6 * u) for x, y in line], mix(p["base"], p["light"], 0.9), 0.5 * u, 190)  # rain-wet broken edge
    if under == "rebar":
        for i in range(3, len(line) - 2, 5):
            x, y = line[i]
            if y > c.h - 2 * u:  # the break goes on in the module below
                continue
            lean = rng.uniform(-5.0, 5.0) * u
            c.line([(x, y + 1.5 * u), (x + lean * 0.3, y - 5.0 * u), (x + lean, y - rng.uniform(8.0, 11.0) * u)], RUST, 0.9 * u, 170)
    c.wrap = True


def rubble(c: Canvas, p: dict, rng: random.Random, cx: float, ground: float, w: float, h: float) -> None:
    """Bricks and lumps of plaster in a low heap, higher in the middle, each lying at its own angle; back rows first and darker."""
    u = c.u
    c.poly([(cx - w * 0.5 * u, ground), (cx - w * 0.2 * u, ground - h * 0.6 * u), (cx + w * 0.12 * u, ground - h * 0.66 * u), (cx + w * 0.5 * u, ground)], mul(p["base"], 0.42), 96)
    for row in (2, 1, 0):
        n = max(2, int(w / 7.5) - row * 2)
        for i in range(n):
            x = cx + ((i + 0.5) / n - 0.5) * w * (1.0 - 0.26 * row) * u + rng.uniform(-1.4, 1.4) * u
            y, a = ground - (row * h * 0.3 + 1.8) * u, rng.uniform(-0.5, 0.5)
            hw, hh = rng.uniform(2.6, 4.4) * u, rng.uniform(1.5, 1.9) * u
            tone = mul(BRICK if rng.random() < 0.65 else mix(p["base"], p["light"], 0.35), (1.05, 0.85, 0.68)[row])
            box = [(x + dx * math.cos(a) - dy * math.sin(a), y + dx * math.sin(a) + dy * math.cos(a)) for dx, dy in ((-hw, -hh), (hw, -hh), (hw, hh), (-hw, hh))]
            c.poly(box, tone, 150, p["ink"], 0.28 * u, 74)
            c.line(box[:2], mix(tone, p["light"], 0.55), 0.5 * u, 180)


def rust(c: Canvas, p: dict, rng: random.Random, x: float, y: float, w: float, h: float) -> None:
    """One washed-out stain as wide as the iron above it, and thin runs of very different length inside it."""
    u, n = c.u, max(3, int(w / 1.6))
    x1 = x + w * u
    for reach, tone in ((1.0, 0.22), (0.5, 0.4)):
        foot = [(x + (x1 - x) * i / n, y + h * u * reach * rng.uniform(0.45, 0.8) * (0.4 if i in (0, n) else 1.0)) for i in range(n + 1)]
        c.poly([(x, y), (x1, y)] + foot[::-1], mul(mix(p["base"], RUST, tone), 0.84), None)
    for _ in range(max(2, int(w / 3.2))):
        at, wide, long = rng.uniform(x, x1 - 0.8 * u), rng.uniform(0.45, 1.0) * u, h * u * rng.choice((0.3, 0.45, 0.8, 1.15)) * rng.uniform(0.8, 1.0)
        c.rect(at, y, at + wide, y + long * 0.6, mix(p["base"], RUST, 0.7), None)
        c.rect(at + wide * 0.2, y + long * 0.6, at + wide * 0.75, y + long, mix(p["base"], RUST, 0.45), None)


def plate(c: Canvas, p: dict, rng: random.Random, cx: float, cy: float, w: float, h: float) -> None:
    u = c.u
    lean = rng.uniform(-0.9, 0.9) * u
    a, b = w * u / 2, h * u / 2
    pts = [(cx - a, cy - b + lean), (cx + a - 2 * u, cy - b - lean), (cx + a, cy - b - lean + 2 * u), (cx + a, cy + b - lean), (cx - a, cy + b + lean)]
    c.poly([(x + 1.4 * u, y + 1.4 * u) for x, y in pts], mix(p["base"], p["dark"], 0.9), 112)
    c.poly(pts, p["metal"], 160, p["ink"], 0.35 * u, 74)
    with c.clip(pts):
        for f in (0.2, 0.55, 0.85):  # corner of the sheet buckled: broad flat facets, no gradient
            x = cx - a + 2 * a * f
            c.poly([(x, cy - b - 2 * u), (x + 2.4 * u, cy - b - 2 * u), (x - 3.0 * u, cy + b + 2 * u), (x - 5.4 * u, cy + b + 2 * u)], mix(p["metal"], p["frame_light"], 0.3), 168)
        c.poly([(cx - a, cy + b * 0.2), (cx - a * 0.7, cy + b * 0.3), (cx - a * 0.5, cy + b * 0.66), (cx - a * 0.1, cy + b * 0.72), (cx + a * 0.5, cy + b * 0.86), (cx + a * 0.6, cy + b + 2 * u), (cx - a, cy + b + 2 * u)], mix(mix(p["metal"], RUST, 0.6), p["dark"], 0.35), 150)
    c.line([pts[0], pts[1]], p["frame_light"], 0.5 * u, 190)
    for sx in (-1, 0, 1):
        for sy in (-1, 1):
            bx, by = cx + sx * (a - 2.2 * u), cy + sy * (b - 2.4 * u)
            c.ellipse(bx, by, 0.75 * u, 0.75 * u, p["frame_light"], 190, p["ink"], 0.25 * u)


def boards(c: Canvas, p: dict, rng: random.Random, cx: float, bottom: float, w: float, h: float) -> None:
    u = c.u
    n = max(3, round(h / 8.0))
    for i in range(n):
        y = bottom - h * u + (i + 0.5) * h * u / n
        half = (w / 2 + rng.uniform(2.0, 4.2)) * u
        tilt = rng.uniform(-1.5, 1.5) * u
        th = h * u / n * rng.uniform(0.32, 0.4)
        pts = [(cx - half, y - th - tilt), (cx + half, y - th + tilt), (cx + half - rng.uniform(0, 1.4) * u, y + th + tilt), (cx - half + rng.uniform(0, 1.4) * u, y + th - tilt)]
        tone = mul(WOOD, rng.choice((0.72, 0.85, 1.0)))
        c.poly([(x + 0.9 * u, yy + 1.1 * u) for x, yy in pts], p["ink"], 90)
        c.poly(pts, tone, 170, p["ink"], 0.28 * u, 80)
        c.line([pts[0], pts[1]], mix(tone, WHITE, 0.22), 0.45 * u, 190)
        c.line([(cx - half * 0.7, y - tilt * 0.6), (cx + half * 0.5, y + tilt * 0.5)], mul(tone, 0.66), 0.35 * u, 150)
        for sx in (-1, 1):
            c.ellipse(cx + sx * (half - 1.8 * u), y + sx * tilt, 0.45 * u, 0.45 * u, p["ink"], 110)


def smash(c: Canvas, p: dict, rng: random.Random, cx: float, bottom: float, w: float, h: float) -> None:
    """Glass gone from the middle of the window: black behind, teeth left along the frame, one crack running on into the pane beside it."""
    u = c.u
    mx, my, teeth = cx + w * u * 0.06, bottom - h * u * 0.42, 9
    pts = []
    for i in range(teeth * 2):
        a, reach = math.tau * i / (teeth * 2), rng.uniform(0.74, 0.96) if i % 2 else rng.uniform(0.34, 0.6)
        pts.append((mx + math.cos(a) * w * u * 0.44 * reach, my + math.sin(a) * h * u * 0.4 * reach))
    c.poly(pts, p["ink"], 60)
    c.line(pts[teeth:teeth + 5], mix(p["glass_light"], WHITE, 0.45), 0.45 * u, 150)
    c.line([pts[-2], (pts[-2][0] + 2.5 * u, pts[-2][1] - 4.0 * u), (pts[-2][0] + 2.0 * u, pts[-2][1] - 8.0 * u)], mix(p["glass_light"], WHITE, 0.3), 0.35 * u, 140)


def damp(c: Canvas, p: dict, rng: random.Random, ground: float, h: float) -> None:
    """Whole waves per module, so the line meets itself at both edges and neighbouring modules join."""
    u, W, n = c.u, c.w, int(c.w / c.u)
    modules = round(W / u / 64.0)
    for lift, tone in ((0.0, 0.3), (0.45, 0.62)):
        pts = []
        for i in range(n + 1):
            t = math.tau * i / n * modules
            wave = 0.7 * math.sin(t) + 0.5 * math.sin(3 * t) + 0.35 * math.sin(7 * t)
            jit = 0.0 if i in (0, n) else rng.uniform(-0.5, 0.5)
            pts.append((W * i / n, ground - h * u * (1.0 - lift) + (wave + jit) * u))
        c.poly([(0, ground)] + pts + [(W, ground)], mix(p["base"], p["dark"], tone), None)
    for _ in range(3 * modules):  # salt crusts where the wall dried
        sx, sy, sw = rng.uniform(3 * u, W - 9 * u), ground - h * u * rng.uniform(0.75, 1.0), rng.uniform(2, 6) * u
        c.rect(sx, sy, sx + sw, sy + 0.45 * u, mix(p["base"], p["light"], 0.45), None)


def lockbar(c: Canvas, p: dict, rng: random.Random, cx: float, y: float, w: float) -> None:
    u, half = c.u, w * c.u / 2
    iron, tilt = mix(p["metal_dark"], RUST, 0.35), rng.uniform(-0.6, 0.6) * u
    bar = [(cx - half, y - 1.7 * u - tilt), (cx + half, y - 1.7 * u + tilt), (cx + half, y + 1.7 * u + tilt), (cx - half, y + 1.7 * u - tilt)]
    c.poly([(x + 1.0 * u, yy + 1.4 * u) for x, yy in bar], p["ink"], 90)
    c.poly(bar, iron, 178, p["ink"], 0.32 * u, 80)
    c.line([bar[0], bar[1]], mix(iron, WHITE, 0.3), 0.5 * u, 196)
    for side in (-1, 1):  # brackets screwed to the frame
        x, yy = cx + side * (half - 2.2 * u), y + side * tilt
        c.rect(x - 1.5 * u, yy - 3.4 * u, x + 1.5 * u, yy + 3.4 * u, p["metal_dark"], 192, p["ink"], 0.3 * u, 80)
        for f in (-1, 1):
            c.ellipse(x, yy + f * 2.3 * u, 0.45 * u, 0.45 * u, p["frame_light"], 205)
    lx, ly = cx + half * 0.36, y + 2.2 * u  # the padlock hangs from a staple in the bar
    c.line([(lx - 1.7 * u, ly + 2 * u), (lx - 1.7 * u, ly - 1.2 * u), (lx + 1.7 * u, ly - 1.2 * u), (lx + 1.7 * u, ly + 2 * u)], p["frame_light"], 0.9 * u, 200)
    brass = hexc("#7a6a3e")
    c.rect(lx - 2.8 * u, ly + 1.6 * u, lx + 2.8 * u, ly + 6.4 * u, brass, 200, p["ink"], 0.32 * u, 80)
    c.rect(lx - 2.8 * u, ly + 1.6 * u, lx + 2.8 * u, ly + 2.3 * u, mix(brass, WHITE, 0.3), 206)
    c.ellipse(lx, ly + 4.1 * u, 0.6 * u, 0.6 * u, p["ink"], 110)


def brace(c: Canvas, p: dict, x: float, w: float, h: float, ground: float) -> None:
    u = c.u
    foot, head = (x, ground - 1.0 * u), (x + w * u, ground - h * u)
    c.line([(foot[0] + 2.2 * u, foot[1]), (head[0] + 2.2 * u, head[1] + 2.2 * u)], mix(p["base"], p["dark"], 0.95), 3.2 * u, 108)
    side = math.copysign(1.0, w)
    c.rect(min(head[0], head[0] + side * 4.0 * u), head[1] - 7 * u, max(head[0], head[0] + side * 4.0 * u), head[1] + 7 * u, p["metal_dark"], 158, p["ink"], 0.3 * u, 74)
    for width, tone, height in ((3.8, p["ink"], 80), (2.9, mix(p["metal"], RUST, 0.45), 176)):
        c.line([foot, head], tone, width * u, height)
    c.line([(foot[0] - 0.7 * u, foot[1]), (head[0] - 0.7 * u, head[1])], mix(p["metal"], p["frame_light"], 0.7), 0.6 * u, 196)
    mid = ((foot[0] + head[0]) / 2, (foot[1] + head[1]) / 2)
    c.ellipse(mid[0], mid[1], 2.6 * u, 2.6 * u, p["metal"], 184, p["ink"], 0.35 * u)   # the screw collar that sets the length
    c.poly([(foot[0] - 5 * u, ground), (foot[0] - 3.4 * u, ground - 2.6 * u), (foot[0] + 3.4 * u, ground - 2.6 * u), (foot[0] + 5 * u, ground)], p["metal_dark"], 170, p["ink"], 0.3 * u, 74)


def ghost(c: Canvas, p: dict, rng: random.Random, cx: float, cy: float, w: float, h: float) -> None:
    """Where a machine used to hang: the wall is paler, four bolts are left, and the cut end of its conduit sticks out."""
    u = c.u
    a, b = w * u / 2, h * u / 2
    pale = mix(p["base"], p["light"], 0.38)
    c.poly([(cx - a, cy - b + u), (cx - a * 0.3, cy - b), (cx + a, cy - b), (cx + a, cy + b * 0.7), (cx + a * 0.8, cy + b), (cx - a, cy + b)], pale)
    c.line([(cx - a, cy - b), (cx + a, cy - b)], mix(p["base"], p["dark"], 0.8), 0.7 * u, 116)  # grime that stopped at its edge
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = cx + sx * (a - 1.8 * u), cy + sy * (b - 1.8 * u)
            c.ellipse(x, y, 0.8 * u, 0.8 * u, mix(RUST, p["dark"], 0.35), 100, p["ink"], 0.25 * u)
            rust(c, p, rng, x - 0.6 * u, y + 0.6 * u, 1.4, rng.uniform(3, 8))
    c.line([(cx, cy - b), (cx, cy - b - 9 * u)], p["metal_dark"], 1.8 * u, 160)
    for dx, long in ((-0.9, 4.0), (0.2, 6.0), (1.1, 3.0)):
        c.line([(cx + dx * 0.4 * u, cy - b), (cx + dx * u, cy - b + long * u)], p["ink"] if dx else p["accent"], 0.5 * u, 150)


def trace(c: Canvas, p: dict, x: float, y: float, w: float, lit: tuple | None) -> None:
    """One of the station's line lamps: a slim tube in a tray. Dark when `lit` is None, and then the far end hangs from its clip."""
    u = c.u
    drop = 0.0 if lit else 2.6 * u
    c.line([(x - u, y), (x + (w + 1) * u, y)], p["metal_dark"], 2.2 * u, 150)
    c.line([(x, y), (x + w * u, y + drop)], p["glass_light"] if lit is None else lit, 1.0 * u, 170, glow=None if lit is None else lit + (230,))


def paint(c: Canvas, p: dict, rng: random.Random, it: dict, ground: float, lit: tuple | None = None) -> bool:
    """Paint one damage item; False when the type is not one of them."""
    u, t = c.u, it["t"]
    y = ground - float(it.get("y", 0)) * u
    w, h = float(it.get("w", 0)), float(it.get("h", 0))
    cx, x = float(it.get("cx", 0)) * u, float(it.get("x", 0)) * u
    if t == "peel":
        peel(c, p, rng, cx, y, w, h, it.get("under", "brick"))
    elif t == "bite":
        bite(c, p, rng, it["pts"], it.get("under", "brick"))
    elif t == "rubble":
        rubble(c, p, rng, cx, ground - 1.5 * u, w, h)
    elif t == "rust":
        rust(c, p, rng, x, y, w, h)
    elif t == "plate":
        plate(c, p, rng, cx, y, w, h)
    elif t == "boards":
        boards(c, p, rng, cx, y, w, h)
    elif t == "lockbar":
        lockbar(c, p, rng, cx, y, w)
    elif t == "smash":
        smash(c, p, rng, cx, y, w, h)
    elif t == "damp":
        damp(c, p, rng, ground - 3.0 * u, h)
    elif t == "brace":
        brace(c, p, x, w, h, ground)
    elif t == "ghost":
        ghost(c, p, rng, cx, y, w, h)
    elif t == "trace":
        trace(c, p, x, y, w, lit)
    else:
        return False
    return True
