"""Life-size openings for facades that stand on the player's ground line (BG-124): doors, shop fronts, windows, meters, roof clutter.

Same painter as cel_facade.py (flat colours, ink lines, light from the upper left, chamfered corners) and the same line weights in
logical units; only the objects are as big as the player needs them: 1 u = 1 game pixel, the player stands 58 u (1.7 m) tall.
A door leaf is 64-68 u, a shop sill 20 u, a window 28-30 u with its sill at knee to hip height, a handle at 30 u.
Positions are in canvas pixels (like cel_facade); `ground` is the y of the pavement.
"""
from __future__ import annotations

import math
import random

from cel_facade import Canvas
from cel_tile import mix, mul

WHITE = (255, 255, 255)
DARK = (0, 0, 0, 0)


LAMPS = (0.3, 0.72)  # where the pendant lamps hang in a shop window, as a share of its width


def _shade(c: Canvas, p: dict, pts, dx: float, dy: float) -> None:
    """Hard drop shade on the wall, down-right."""
    c.poly([(x + dx * c.u, y + dy * c.u) for x, y in pts], mix(p["base"], p["dark"], 0.85), 116)


def _box(c: Canvas, p: dict, x0, y0, x1, y1, fill, h: int = 150, cut: float = 0.6) -> None:
    """A raised metal box: shade, body, lit top edge, dark right side."""
    u = c.u
    o = Canvas.octagon(x0, y0, x1, y1, cut * u)
    _shade(c, p, o, 1.2, 1.0)
    c.poly(o, fill, h, p["ink"], 0.28 * u, 70)
    c.rect(x0 + cut * u, y0 + 0.1 * u, x1 - cut * u, y0 + 0.6 * u, mix(fill, p["frame_light"], 0.7), h + 25)
    c.rect(x1 - 1.1 * u, y0 + cut * u, x1 - 0.15 * u, y1 - cut * u, mul(fill, 0.62), h - 25)


def _goods(c: Canvas, p: dict, rng: random.Random, x0, x1, y, room, lit) -> None:
    """Things standing on a shelf at height y: bottles, jars, boxes, a stack of folded cloth. Silhouettes with one lit edge."""
    u = c.u
    x = x0 + rng.uniform(0.5, 2.0) * u
    while x < x1 - 3.0 * u:
        kind = rng.choice(("bottle", "bottle", "jar", "box", "box", "cloth", "gap"))
        paint = rng.choice((p["accent"], p["accent2"], p["metal"]))
        tone = mix(mul(lit, rng.uniform(0.2, 0.42)), paint, 0.35)
        glow = mix(mul(lit, rng.uniform(0.2, 0.36)), paint, 0.45) + (235,)
        if kind == "bottle":
            w, h = 2.2 * u, min(room - u, rng.uniform(6.0, 8.5) * u)
            c.rect(x, y - h * 0.62, x + w, y, tone, 110, glow=glow)
            c.rect(x + w * 0.3, y - h, x + w * 0.7, y - h * 0.6, tone, 110, glow=glow)
        elif kind == "jar":
            w, h = 4.2 * u, 5.0 * u
            c.poly(Canvas.octagon(x, y - h, x + w, y, 0.9 * u), tone, 110, glow=glow)
            c.rect(x + 0.4 * u, y - h - 0.9 * u, x + w - 0.4 * u, y - h, p["ink"], 110, glow=mul(lit, 0.2) + (235,))
        elif kind == "box":
            w, h = rng.uniform(4.0, 6.5) * u, min(room - u, rng.uniform(3.5, 7.0) * u)
            c.rect(x, y - h, x + w, y, tone, 110, glow=glow)
            c.rect(x, y - h, x + w, y - h + 0.5 * u, mix(tone, lit, 0.5), 120, glow=mul(lit, 0.6) + (235,))
            c.rect(x + w * 0.42, y - h, x + w * 0.58, y, mul(tone, 0.7), 110, glow=mul(lit, 0.24) + (235,))
        elif kind == "cloth":
            w = 6.0 * u
            for i in range(3):
                c.rect(x, y - (i + 1) * 1.5 * u, x + w - i * 0.4 * u, y - i * 1.5 * u - 0.25 * u, mul(tone, 1.0 - 0.15 * i), 110, glow=glow)
        else:
            w = 3.0 * u
        x += w + rng.uniform(0.7, 2.0) * u


def _bars(c: Canvas, p: dict, x0, y0, x1, y1, step: float) -> None:
    """Iron security bars standing proud of the glass, with two cross rails and their shadow."""
    u = c.u
    n = max(2, int(round((x1 - x0) / (step * u))))
    for i in range(1, n):
        x = x0 + (x1 - x0) * i / n
        c.line([(x, y0), (x, y1)], p["ink"], 0.75 * u, 150, glow=DARK)
        c.line([(x - 0.15 * u, y0), (x - 0.15 * u, y1)], p["frame_light"], 0.22 * u, 190)
    for f in (0.22, 0.78):
        y = y0 + (y1 - y0) * f
        c.rect(x0 - 1.2 * u, y, x1 + 1.2 * u, y + 0.9 * u, p["frame"], 170, p["ink"], 0.2 * u, 80, glow=DARK)


def awning(c: Canvas, p: dict, x0, x1, y, depth: float, cloth) -> None:
    """Sloping cloth awning seen from the front: striped slope, scalloped valance, two arms, a soft-edged shadow on the wall below."""
    u = c.u
    d, v = depth * u, 3.6 * u
    c.rect(x0 + 1.5 * u, y + d + v, x1 + 1.5 * u, y + d + v + 6.0 * u, mix(p["base"], p["dark"], 0.7), 118)
    n = max(4, int(round((x1 - x0) / (7.0 * u))))
    w = (x1 - x0) / n
    inset = 2.6 * u
    for i in range(n):
        tone = cloth if i % 2 else mul(cloth, 0.55)
        a, b = i / n, (i + 1) / n
        c.poly([(x0 + inset + (x1 - x0 - 2 * inset) * a, y), (x0 + inset + (x1 - x0 - 2 * inset) * b, y), (x0 + w * (i + 1), y + d), (x0 + w * i, y + d)], tone, 165)
        c.poly([(x0 + w * i, y + d), (x0 + w * (i + 1), y + d), (x0 + w * (i + 1), y + d + v * 0.55), (x0 + w * (i + 0.5), y + d + v), (x0 + w * i, y + d + v * 0.55)],
               mul(tone, 0.78), 150, p["ink"], 0.2 * u, 80)
    c.poly([(x0 + inset, y), (x1 - inset, y), (x1, y + d), (x0, y + d)], None, None, p["ink"], 0.3 * u, 70)
    c.rect(x0 + inset, y, x1 - inset, y + 0.8 * u, mix(cloth, WHITE, 0.3), 185)
    c.rect(x0, y + d - 0.35 * u, x1, y + d + 0.35 * u, p["ink"], 90)


def door(c: Canvas, p: dict, cx, w: float, h: float, ground, lit, lamp=None, hinge: int = -1) -> None:
    """A front door for a person: frame, transom, glazed upper panel with bars, lower panel, kick plate, lever handle, letter slot, step."""
    u = c.u
    w, h = w * u, h * u
    x0, x1, top = cx - w / 2, cx + w / 2, ground - h
    c.reserve(x0 - 3 * u, top - 7 * u, x1 + 3 * u, ground)
    fr = 2.2 * u
    frame = Canvas.cut_top(x0 - fr, top - fr, x1 + fr, ground, 2.4 * u)
    _shade(c, p, frame, 1.8, 1.0)
    c.poly(frame, p["frame"], 155, p["ink"], 0.35 * u, 70)
    c.line([frame[5], frame[0], frame[1]], p["frame_light"], 0.45 * u, 190)
    inner = Canvas.cut_top(x0, top, x1, ground, 1.4 * u)
    c.poly(inner, p["ink"], 90)
    transom = (x0 + 1.6 * u, top + 1.6 * u, x1 - 1.6 * u, top + 9.0 * u)
    glass = p["glass"] if lit is None else mix(p["glass"], lit, 0.45)
    c.rect(*transom, glass, 80, p["ink"], 0.25 * u, 60, glow=None if lit is None else lit + (215,))
    c.line([((x0 + x1) / 2, transom[1]), ((x0 + x1) / 2, transom[3])], p["frame"], 0.8 * u, 150, glow=DARK)
    ly = top + 11.0 * u  # leaf
    c.rect(x0 + 0.5 * u, ly, x1 - 0.5 * u, ground - 0.6 * u, p["metal"], 135, p["ink"], 0.3 * u, 70)
    c.rect(x0 + 0.7 * u, ly, x0 + 1.4 * u, ground - 0.6 * u, mix(p["metal"], p["frame_light"], 0.6), 165)
    c.rect(x1 - 2.0 * u, ly, x1 - 0.6 * u, ground - 0.6 * u, mul(p["metal"], 0.62), 120)
    gx0, gx1, gy0, gy1 = x0 + 5.0 * u, x1 - 5.0 * u, ly + 4.0 * u, ly + 21.0 * u
    pane = Canvas.octagon(gx0, gy0, gx1, gy1, 2.6 * u)
    c.poly(Canvas.octagon(gx0 - 1.0 * u, gy0 - 1.0 * u, gx1 + 1.0 * u, gy1 + 1.0 * u, 3.0 * u), mul(p["metal"], 0.7), 120, p["ink"], 0.25 * u, 70)
    c.poly(pane, glass, 70, p["ink"], 0.25 * u, 60, glow=None if lit is None else mul(lit, 0.8) + (215,))
    with c.clip(pane):
        c.poly([(gx0 + 3 * u, gy0), (gx0 + 6 * u, gy0), (gx0 + 1 * u, gy1), (gx0 - 2 * u, gy1)], mix(glass, p["glass_light"], 0.5), None)
    _bars(c, p, gx0 + 0.5 * u, gy0 + 0.6 * u, gx1 - 0.5 * u, gy1 - 0.6 * u, 4.6)
    c.rect(x0 + 6.0 * u, ly + 24.5 * u, x1 - 6.0 * u, ly + 26.6 * u, p["ink"], 95)  # letter slot
    c.rect(x0 + 5.6 * u, ly + 24.0 * u, x1 - 5.6 * u, ly + 24.9 * u, p["frame_light"], 170, p["ink"], 0.15 * u)
    py0, py1 = ly + 30.0 * u, ground - 10.5 * u  # sunk lower panel
    c.rect(x0 + 4.4 * u, py0, x1 - 4.4 * u, py1, mul(p["metal"], 0.84), 118, p["ink"], 0.25 * u, 70)
    c.rect(x0 + 4.4 * u, py1 - 0.6 * u, x1 - 4.4 * u, py1, mix(p["metal"], p["frame_light"], 0.5), 160)
    c.rect(x0 + 1.5 * u, ground - 8.0 * u, x1 - 1.5 * u, ground - 1.4 * u, mul(p["metal_dark"], 1.1), 150, p["ink"], 0.22 * u, 70)  # kick plate
    for i in range(4):
        sx = x0 + (4.0 + i * 6.0) * u
        c.line([(sx, ground - 6.6 * u), (sx + 3.0 * u, ground - 5.4 * u - (i % 2) * u)], mul(p["metal"], 1.15), 0.22 * u, 155)
    hx = (x1 - 4.0 * u) if hinge < 0 else (x0 + 4.0 * u)
    hy = ground - 30.0 * u
    c.poly(Canvas.octagon(hx - 1.3 * u, hy - 3.2 * u, hx + 1.3 * u, hy + 4.2 * u, 0.6 * u), p["metal_dark"], 160, p["ink"], 0.22 * u, 70)
    c.line([(hx, hy), (hx + hinge * 4.4 * u, hy + 0.3 * u)], p["ink"], 1.5 * u, 170)
    c.line([(hx, hy - 0.2 * u), (hx + hinge * 4.2 * u, hy + 0.1 * u)], p["frame_light"], 0.7 * u, 200)
    c.ellipse(hx, hy + 2.6 * u, 0.5 * u, 0.5 * u, p["ink"], 90)
    ex = x0 if hinge < 0 else x1
    for f in (0.22, 0.55, 0.88):
        y = ly + (ground - ly) * f
        c.rect(ex - 0.9 * u, y - 1.8 * u, ex + 0.9 * u, y + 1.8 * u, p["metal"], 170, p["ink"], 0.2 * u, 80)
    c.rect(x0 - 3.2 * u, ground - 1.6 * u, x1 + 3.2 * u, ground, mix(p["light"], p["metal"], 0.4), 165, p["ink"], 0.25 * u, 70)  # step
    if lamp is not None:
        wall_lamp(c, p, cx, top - 6.2 * u, lamp)


def wall_lamp(c: Canvas, p: dict, x, y, lamp) -> None:
    """A small enamel wall lamp: gooseneck, cone shade, the bulb showing under it."""
    u = c.u
    c.rect(x - 1.1 * u, y - 4.0 * u, x + 1.1 * u, y - 1.6 * u, p["metal_dark"], 150, p["ink"], 0.2 * u, 70)
    c.poly([(x - 1.4 * u, y - 1.8 * u), (x + 1.4 * u, y - 1.8 * u), (x + 5.0 * u, y + 1.6 * u), (x - 5.0 * u, y + 1.6 * u)], p["metal"], 170, p["ink"], 0.28 * u, 80)
    c.line([(x - 1.3 * u, y - 1.5 * u), (x - 4.5 * u, y + 1.3 * u)], p["frame_light"], 0.4 * u, 200)
    c.ellipse(x, y + 2.0 * u, 2.6 * u, 1.0 * u, mix(lamp, WHITE, 0.25), 180, glow=mix(lamp, WHITE, 0.15) + (245,))


def shop(c: Canvas, p: dict, rng: random.Random, cx, w: float, h: float, sill: float, ground, lit, cloth=None, bars: bool = False, shut: bool = False) -> None:
    """Shop front: a glazed bay from sill to head height with shelves and goods inside, panelled stall riser below, awning above."""
    u = c.u
    w, h, sill = w * u, h * u, sill * u
    x0, x1, y1 = cx - w / 2, cx + w / 2, ground - sill
    y0 = y1 - h
    c.reserve(x0 - 4 * u, y0 - 14 * u, x1 + 4 * u, ground)
    fr = 1.8 * u
    cut = 4.0 * u
    outer = Canvas.octagon(x0 - fr, y0 - fr, x1 + fr, y1 + fr, cut + 1.0 * u)
    inner = Canvas.octagon(x0, y0, x1, y1, cut)
    # stall riser: grooved panels between two rails
    c.rect(x0 - fr, y1 + fr, x1 + fr, ground, mul(p["frame"], 0.92), 140, p["ink"], 0.25 * u, 70)
    n = max(2, int(round(w / (13.0 * u))))
    for i in range(n):
        a, b = x0 + w * i / n, x0 + w * (i + 1) / n
        c.rect(a + 1.2 * u, y1 + 5.2 * u, b - 1.2 * u, ground - 4.0 * u, mul(p["frame"], 0.7), 118, p["ink"], 0.25 * u, 70)
        c.rect(a + 1.2 * u, ground - 4.6 * u, b - 1.2 * u, ground - 4.0 * u, p["frame_light"], 160)
    _shade(c, p, outer, 1.8, 1.8)
    c.poly(outer, p["frame"], 158, p["ink"], 0.35 * u, 70)
    c.line([outer[7], outer[0], outer[1]], p["frame_light"], 0.5 * u, 195)
    if lit is None:
        c.poly(inner, p["glass"], 70, p["ink"], 0.28 * u, 60)
    else:
        c.poly(inner, mix(p["glass"], lit, 0.42), 70, p["ink"], 0.28 * u, 60, glow=mul(lit, 0.78) + (225,))
    tone = lit if lit is not None else mix(p["glass_light"], p["frame"], 0.4)
    with c.clip(inner):
        back = mul(tone, 0.5)
        if lit is not None:  # the far wall of the shop, darker towards the floor
            c.rect(x0, y0 + h * 0.72, x1, y1, mix(p["glass"], lit, 0.25), None, glow=mul(lit, 0.5) + (225,))
            for f in LAMPS:  # the pool each pendant throws on that wall
                lx = x0 + w * f
                for wide, gain in ((15.0, 0.92), (10.0, 1.08)):
                    c.poly([(lx - 3.0 * u, y0 + 6.6 * u), (lx + 3.0 * u, y0 + 6.6 * u), (lx + wide * u, y1), (lx - wide * u, y1)], mix(p["glass"], lit, 0.42 * gain + 0.1), None, glow=mul(lit, 0.78 * gain + 0.08) + (225,))
        rows = 3 if h > 38 * u else 2
        for r in range(rows):
            sy = y0 + h * (r + 1) / (rows + 0.35)
            if lit is not None or not shut:
                _goods(c, p, rng, x0 + 2 * u, x1 - 2 * u, sy, h / (rows + 0.35) - 1.5 * u, tone if lit is not None else mul(tone, 0.8))
            c.rect(x0, sy, x1, sy + 0.9 * u, mix(p["ink"], back, 0.35), 95, glow=None if lit is None else mul(lit, 0.3) + (235,))
        if lit is not None:  # two pendant lamps: where the light comes from
            for f in LAMPS:
                lx = x0 + w * f
                c.line([(lx, y0), (lx, y0 + 4.0 * u)], p["ink"], 0.4 * u, 90)
                c.poly([(lx - 1.0 * u, y0 + 4.0 * u), (lx + 1.0 * u, y0 + 4.0 * u), (lx + 3.2 * u, y0 + 6.4 * u), (lx - 3.2 * u, y0 + 6.4 * u)], p["ink"], 100, glow=mul(lit, 0.2) + (235,))
                c.ellipse(lx, y0 + 6.8 * u, 2.0 * u, 0.9 * u, mix(lit, WHITE, 0.35), 150, glow=mix(lit, WHITE, 0.2) + (245,))
        g = x0 + w * 0.12  # one hard diagonal reflection
        c.poly([(g, y0), (g + 6 * u, y0), (g - h * 0.3 + 6 * u, y1), (g - h * 0.3, y1)], mix(p["glass_light"], tone, 0.5), None)
    for i in range(1, max(2, int(round(w / (26.0 * u))))):  # mullions
        x = x0 + w * i / max(2, int(round(w / (26.0 * u))))
        c.rect(x - 0.7 * u, y0, x + 0.7 * u, y1, p["frame"], 158, p["ink"], 0.2 * u, 80, glow=DARK)
        c.rect(x - 0.6 * u, y0, x - 0.25 * u, y1, p["frame_light"], 185)
    if bars:
        _bars(c, p, x0 + 1.0 * u, y0 + 1.0 * u, x1 - 1.0 * u, y1 - 1.0 * u, 5.2)
    c.rect(x0 - fr - 1.6 * u, y1 + fr - 0.4 * u, x1 + fr + 1.6 * u, y1 + fr + 1.8 * u, p["frame"], 170, p["ink"], 0.25 * u, 80)  # sill
    c.rect(x0 - fr - 1.6 * u, y1 + fr - 0.4 * u, x1 + fr + 1.6 * u, y1 + fr + 0.3 * u, p["frame_light"], 195)
    if cloth is not None:
        awning(c, p, x0 - 5.0 * u, x1 + 5.0 * u, y0 - 11.5 * u, 9.0, cloth)


def window(c: Canvas, p: dict, rng: random.Random, cx, w: float, h: float, bottom, lit, inside: str = "curtain", bars: bool = False) -> None:
    """House window: chamfered frame, 2 x 3 panes, deep sill; lit rooms show curtains and a blind or a hanging lamp."""
    u = c.u
    w, h = w * u, h * u
    x0, x1, y0, y1 = cx - w / 2, cx + w / 2, bottom - h, bottom
    fr, cut = 1.5 * u, 3.6 * u
    c.reserve(x0 - 4 * u, y0 - 3 * u, x1 + 4 * u, y1 + 5 * u)
    outer, inner = Canvas.octagon(x0 - fr, y0 - fr, x1 + fr, y1 + fr, cut + 0.9 * u), Canvas.octagon(x0, y0, x1, y1, cut)
    _shade(c, p, outer, 1.7, 1.7)
    c.poly(outer, p["frame"], 158, p["ink"], 0.35 * u, 70)
    c.line([outer[7], outer[0], outer[1]], p["frame_light"], 0.45 * u, 195)
    c.line([outer[3], outer[4], outer[5]], mul(p["frame"], 0.6), 0.45 * u, 120)
    glass = p["glass"] if lit is None else mix(p["glass"], lit, 0.45)
    c.poly(inner, glass, 70, p["ink"], 0.28 * u, 60, glow=None if lit is None else mul(lit, 0.85) + (230,))
    tone = lit if lit is not None else mix(p["glass_light"], p["frame"], 0.35)
    with c.clip(inner):
        # never a still figure in a lit room, nor anything that reads as one when small: no head on shoulders, no ball on a stem (BG-157)
        if inside == "blind" and lit is not None:
            for i in range(4):  # a slatted blind let down over the upper part, a cord on the right
                by = y0 + h * 0.105 * i
                c.rect(x0, by, x1, by + h * 0.085, mul(lit, 0.62), None, glow=mul(lit, 0.66) + (230,))
                c.rect(x0, by + h * 0.085, x1, by + h * 0.105, mul(lit, 0.3), None, glow=mul(lit, 0.34) + (230,))
            c.rect(x1 - w * 0.3, y0 + h * 0.42, x1 - w * 0.3 + 0.3 * u, y0 + h * 0.62, mul(lit, 0.3), None, glow=mul(lit, 0.34) + (230,))
        elif inside == "lamp" and lit is not None:
            g = mul(lit, 0.3) + (235,)
            c.rect(cx - w * 0.16 - 0.2 * u, y0, cx - w * 0.16 + 0.2 * u, y0 + h * 0.17, mul(lit, 0.25), None, glow=g)  # a shade on a flex
            c.poly([(cx - w * 0.21, y0 + h * 0.17), (cx - w * 0.11, y0 + h * 0.17), (cx - w * 0.02, y0 + h * 0.27), (cx - w * 0.30, y0 + h * 0.27)], mul(lit, 0.25), None, glow=g)
            c.rect(cx - w * 0.25, y0 + h * 0.27, cx - w * 0.07, y0 + h * 0.295, lit, None, glow=lit + (255,))
        for side in (-1, 1):  # curtains drawn back, three folds each
            ex = x0 if side < 0 else x1
            wide = w * (0.24 if lit is not None else 0.34)
            for i in range(3):
                a = ex - side * wide * i / 3
                b = ex - side * wide * (i + 1) / 3
                c.poly([(a, y0), (b, y0), (b + side * wide * 0.16 * (i + 1) / 3, y1), (a, y1)], mul(tone, (0.5, 0.36, 0.44)[i]), None,
                       glow=None if lit is None else mul(lit, (0.6, 0.42, 0.52)[i]) + (230,))
        c.poly([(x0 + w * 0.5, y0), (x0 + w * 0.68, y0), (x0 + w * 0.3, y1), (x0 + w * 0.12, y1)], mix(glass, p["glass_light"] if lit is None else lit, 0.22), None)
    c.rect(cx - 0.5 * u, y0, cx + 0.5 * u, y1, p["frame"], 155, p["ink"], 0.15 * u, glow=DARK)
    for f in (0.36,):
        c.rect(x0, y0 + h * f - 0.45 * u, x1, y0 + h * f + 0.45 * u, p["frame"], 155, p["ink"], 0.15 * u, glow=DARK)
    if bars:
        _bars(c, p, x0 + 0.4 * u, y0 + 0.6 * u, x1 - 0.4 * u, y1 - 0.6 * u, 4.4)
    sy = y1 + fr
    c.rect(x0 - 1.4 * u, sy + 2.2 * u, x1 + 4.2 * u, sy + 4.0 * u, mix(p["base"], p["dark"], 0.85), 114)
    c.rect(x0 - 3.0 * u, sy, x1 + 3.0 * u, sy + 2.2 * u, p["frame"], 168, p["ink"], 0.25 * u, 80)
    c.rect(x0 - 3.0 * u, sy, x1 + 3.0 * u, sy + 0.6 * u, p["frame_light"], 195)


def shutter(c: Canvas, p: dict, cx, w: float, h: float, ground, rng: random.Random) -> None:
    """Closed roller shutter: housing box, 3 u slats, guide rails, bottom bar with two handles, a dented slat, a padlock hasp."""
    u = c.u
    w, h = w * u, h * u
    x0, x1, top = cx - w / 2, cx + w / 2, ground - h
    c.reserve(x0 - 4 * u, top - 10 * u, x1 + 4 * u, ground)
    fr = 2.4 * u
    c.rect(x0 - fr + 1.8 * u, top, x1 + fr + 1.8 * u, ground, mix(p["base"], p["dark"], 0.85), 116)
    c.rect(x0 - fr, top - 2 * u, x1 + fr, ground, p["frame"], 155, p["ink"], 0.35 * u, 70)
    c.rect(x0 - fr + 0.2 * u, top, x0 - fr + 0.8 * u, ground, p["frame_light"], 190)
    c.rect(x0, top, x1, ground, p["metal_dark"], 100)
    y, i = top, 0
    dent = int(rng.uniform(0.55, 0.8) * h / (3.0 * u))
    while y < ground - 4.0 * u:
        band = p["metal"] if i % 2 == 0 else mul(p["metal"], 0.88)
        if i == dent:
            band = mul(p["metal"], 0.74)
        c.rect(x0, y, x1, y + 3.0 * u, band, 130 + (i % 2) * 8)
        c.rect(x0, y + 0.1 * u, x1, y + 0.6 * u, mix(band, p["frame_light"], 0.4), 165)
        c.rect(x0, y + 2.55 * u, x1, y + 3.0 * u, mix(p["ink"], band, 0.25), 80)
        y += 3.0 * u
        i += 1
    for k in range(4):  # rust runs from the rivets
        rx = x0 + rng.uniform(0.08, 0.92) * w
        ry = top + rng.uniform(0.1, 0.5) * h
        c.poly([(rx, ry), (rx + 1.0 * u, ry), (rx + 0.6 * u, ry + rng.uniform(6, 16) * u)], mix(p["metal"], p["accent"], 0.35), None)
    c.rect(x0, ground - 4.0 * u, x1, ground - 0.5 * u, mul(p["metal"], 0.6), 170, p["ink"], 0.25 * u, 70)
    c.rect(x0, ground - 4.0 * u, x1, ground - 3.4 * u, p["frame_light"], 195)
    for f in (0.3, 0.7):
        hx = x0 + w * f
        c.rect(hx - 3.0 * u, ground - 8.0 * u, hx + 3.0 * u, ground - 6.6 * u, p["ink"], 175)
        c.rect(hx - 3.0 * u, ground - 8.2 * u, hx + 3.0 * u, ground - 7.5 * u, p["frame_light"], 200)
    _box(c, p, x0 - fr - 1.0 * u, top - 9.0 * u, x1 + fr + 1.0 * u, top, mul(p["metal"], 0.9), 170, 1.0)  # housing
    for f in (0.08, 0.36, 0.64, 0.92):
        c.ellipse(x0 + w * f, top - 4.5 * u, 0.6 * u, 0.6 * u, p["ink"], 110)


def counter(c: Canvas, p: dict, rng: random.Random, cx, w: float, h: float, sill: float, ground, lit, cloth) -> None:
    """An eatery open to the street: a counter at waist height, a tiled kitchen behind it with a hood, pots and hanging lamps, a split
    cloth over the top of the opening."""
    u = c.u
    w, h, sill = w * u, h * u, sill * u
    x0, x1, y1 = cx - w / 2, cx + w / 2, ground - sill
    y0 = y1 - h
    c.reserve(x0 - 4 * u, y0 - 6 * u, x1 + 4 * u, ground)
    post = 2.6 * u
    c.rect(x0 - post + 1.8 * u, y0 - post + 1.8 * u, x1 + post + 1.8 * u, ground, mix(p["base"], p["dark"], 0.85), 116)
    c.rect(x0 - post, y0 - post, x1 + post, ground, p["frame"], 155, p["ink"], 0.35 * u, 70)
    c.rect(x0 - post, y0 - post, x1 + post, y0 - post + 0.7 * u, p["frame_light"], 195)
    c.rect(x0 - post, y0 - post, x0 - post + 0.6 * u, ground, p["frame_light"], 185)
    c.rect(x0, y0, x1, y1, mul(lit, 0.26), 60, p["ink"], 0.28 * u, 60, glow=mul(lit, 0.26) + (225,))
    with c.clip([(x0, y0), (x1, y0), (x1, y1), (x0, y1)]):
        def put(pts: list, tone: float) -> None:  # things in the kitchen: only as bright as the lamps make them
            c.poly(pts, mul(lit, tone * 2.1), None, glow=mul(lit, tone * 2.1) + (235,))

        def box(ax: float, ay: float, bx: float, by: float, tone: float) -> None:
            put([(ax, ay), (bx, ay), (bx, by), (ax, by)], tone)

        lamps = [x0 + w * f for f in (0.18, 0.52, 0.86)]
        hood = x0 + w * 0.34
        step = 4.0 * u  # tiled wall: each tile as bright as its distance to the lamps, greasy above the stove, a few gone
        for row in range(int(h / step) + 1):
            for col in range(int(w / step) + 1):
                tx, ty = x0 + col * step, y0 + row * step
                mid = (tx + step / 2, ty + step / 2)
                near = min(math.hypot((mid[0] - lx) / 15.0, (mid[1] - y0 - 21 * u) / 17.0) / u for lx in lamps)
                tone = 0.17 + 0.24 * max(0.0, 1.0 - near) + rng.uniform(-0.012, 0.012)
                if abs(mid[0] - hood) < 11 * u and mid[1] > y0 + 18 * u:
                    tone *= 0.72
                if rng.random() < 0.035:
                    tone *= 0.55
                box(tx + 0.15 * u, ty + 0.15 * u, tx + step - 0.15 * u, ty + step - 0.15 * u, tone)
        for k in range(5):  # grease that ran down below the hood
            gx = hood + (k - 2) * 3.6 * u + rng.uniform(-1, 1) * u
            box(gx, y0 + 19 * u, gx + rng.uniform(0.5, 1.1) * u, y0 + rng.uniform(23, 32) * u, 0.13)
        put([(hood - 12 * u, y0 + 19 * u), (hood + 12 * u, y0 + 19 * u), (hood + 7 * u, y0 + 11 * u), (hood - 7 * u, y0 + 11 * u)], 0.2)  # cooker hood with its duct
        put([(hood + 3 * u, y0 + 11 * u), (hood + 7 * u, y0 + 11 * u), (hood + 12 * u, y0 + 19 * u), (hood + 5 * u, y0 + 19 * u)], 0.31)
        box(hood - 3 * u, y0, hood + 3 * u, y0 + 11 * u, 0.17)
        box(hood + 1.6 * u, y0, hood + 3 * u, y0 + 11 * u, 0.27)
        box(hood - 12 * u, y0 + 18.2 * u, hood + 12 * u, y0 + 19.2 * u, 0.48)
        rail = y0 + 16.0 * u  # ladles and a strainer on a rail between the hood and the shelf
        box(x0 + w * 0.47, rail, x0 + w * 0.60, rail + 0.5 * u, 0.42)
        for k, (length, bowl) in enumerate(((6.5, 1.5), (8.0, 1.1), (5.6, 1.9))):
            hx = x0 + w * 0.485 + k * 5.0 * u
            box(hx - 0.25 * u, rail, hx + 0.25 * u, rail + length * u, 0.4)
            c.ellipse(hx, rail + (length + bowl * 0.6) * u, bowl * u, bowl * 0.8 * u, mul(lit, 0.7), None, glow=mul(lit, 0.7) + (235,))
        for f, pw, ph in ((0.27, 5.2, 7.5), (0.41, 4.2, 5.4)):  # stock pots on the stove: lit from the left, dented, a lid with a knob
            px, top = x0 + w * f, y1 - ph * u
            box(px - pw * u, top, px + pw * u, y1, 0.27)
            box(px - pw * u, top, px - (pw - 0.7) * u, y1, 0.36)
            box(px - (pw - 1.1) * u, top, px - (pw - 2.3) * u, y1, 0.62)
            box(px + (pw - 2.0) * u, top, px + pw * u, y1, 0.17)
            box(px - pw * u, top + 1.7 * u, px + pw * u, top + 2.1 * u, 0.18)
            box(px - (pw + 0.8) * u, top - 0.9 * u, px + (pw + 0.8) * u, top, 0.36)
            box(px - (pw + 0.8) * u, top - 0.9 * u, px + (pw - 2.0) * u, top - 0.5 * u, 0.62)
            box(px - 0.8 * u, top - 1.9 * u, px + 0.8 * u, top - 0.9 * u, 0.3)
        for shelf, first in ((y1 - 11.0 * u, 0.58), (y1 - 20.0 * u, 0.66)):  # two shelves on the right: bowls below, tins above
            box(x0 + w * first, shelf + 0.9 * u, x1, shelf + 2.6 * u, 0.12)
            box(x0 + w * first, shelf, x1, shelf + 0.9 * u, 0.44)
            x = x0 + w * (first + 0.03)
            while x < x1 - 5 * u:
                if first < 0.6:
                    for k in range(rng.randint(2, 4)):
                        y = shelf - (k + 1) * 1.5 * u
                        put([(x, y), (x + 5 * u, y), (x + 4 * u, y + 1.5 * u), (x + 1 * u, y + 1.5 * u)], 0.36)
                        put([(x + 3.4 * u, y), (x + 5 * u, y), (x + 4 * u, y + 1.5 * u), (x + 3.0 * u, y + 1.5 * u)], 0.22)
                        box(x, y, x + 5 * u, y + 0.4 * u, 0.68)
                    x += rng.uniform(6.5, 9.0) * u
                else:
                    tw, th, tone = rng.uniform(2.6, 4.4) * u, rng.uniform(3.4, 5.6) * u, rng.uniform(0.26, 0.4)
                    box(x, shelf - th, x + tw, shelf, tone)
                    box(x + tw * 0.68, shelf - th, x + tw, shelf, tone * 0.6)
                    box(x, shelf - th, x + tw, shelf - th + 0.5 * u, tone * 1.7)
                    x += tw + rng.choice((0.5, 0.9, 3.2)) * u
        for lx in lamps:
            c.line([(lx, y0), (lx, y0 + 10.5 * u)], p["ink"], 0.4 * u, 90, glow=DARK)
            c.poly([(lx - 1.2 * u, y0 + 10.2 * u), (lx + 1.2 * u, y0 + 10.2 * u), (lx + 3.6 * u, y0 + 13.0 * u), (lx - 3.6 * u, y0 + 13.0 * u)], p["ink"], 110, glow=mul(lit, 0.18) + (235,))
            c.ellipse(lx, y0 + 13.3 * u, 2.2 * u, 0.9 * u, mix(lit, WHITE, 0.35), 150, glow=mix(lit, WHITE, 0.2) + (240,))
    n = max(3, int(round(w / (11.0 * u))))  # split cloth: strips of unequal length, the light coming through
    for i in range(n):
        a, b = x0 + w * i / n + 0.35 * u, x0 + w * (i + 1) / n - 0.35 * u
        low = y0 + (8.0 + (i * 7 % 3) * 0.7) * u
        sway = ((i * 5) % 3 - 1) * 0.5 * u
        strip = [(a, y0), (b, y0), (b + sway, low), (a + sway, low)]
        c.poly(strip, cloth, 165, p["ink"], 0.22 * u, 80, glow=mul(cloth, 0.30) + (225,))
        c.poly([(b - 1.6 * u, y0), (b, y0), (b + sway, low), (b - 1.6 * u + sway, low)], mul(cloth, 0.66), 150, glow=mul(cloth, 0.18) + (225,))
        c.rect(a, y0, b, y0 + 0.7 * u, mix(cloth, WHITE, 0.3), 185, glow=mul(cloth, 0.3) + (225,))
        for f in (0.28, 0.55):  # folds, and a hem that years of steam and hands have darkened
            fx = a + (b - a) * f
            c.poly([(fx, y0 + 0.7 * u), (fx + 0.5 * u, y0 + 0.7 * u), (fx + 0.9 * u + sway, low), (fx + 0.1 * u + sway, low)], mul(cloth, 0.8), 158, glow=mul(cloth, 0.23) + (225,))
        rag = [(a + sway * 0.8, low - 1.6 * u), (a + (b - a) * 0.3 + sway * 0.8, low - 2.3 * u), (a + (b - a) * 0.7 + sway * 0.8, low - 1.3 * u), (b + sway * 0.8, low - 2.0 * u), (b + sway, low), (a + sway, low)]
        c.poly(rag, mul(cloth, 0.55), 158, glow=mul(cloth, 0.15) + (225,))
    c.rect(x0 - post - 1.0 * u, y0 - 1.0 * u, x1 + post + 1.0 * u, y0 + 0.3 * u, p["metal_dark"], 180, p["ink"], 0.22 * u, 80)  # the pole it hangs on
    c.rect(x0 - post, y1 + 1.6 * u, x1 + post, ground, mul(p["frame"], 0.9), 140, p["ink"], 0.25 * u, 70)  # counter front
    n = max(3, int(round(w / (9.0 * u))))
    for i in range(1, n):
        x = x0 + w * i / n
        c.rect(x - 0.25 * u, y1 + 3.0 * u, x + 0.25 * u, ground - 3.0 * u, p["ink"], 90)
        c.rect(x + 0.25 * u, y1 + 3.0 * u, x + 0.6 * u, ground - 3.0 * u, mix(p["frame"], p["frame_light"], 0.5), 165)
    c.rect(x0 - post, ground - 3.0 * u, x1 + post, ground, mul(p["metal_dark"], 0.9), 130, p["ink"], 0.2 * u)
    c.rect(x0 - post - 2.0 * u, y1 - 0.6 * u, x1 + post + 2.0 * u, y1 + 1.9 * u, mix(p["frame"], p["frame_light"], 0.35), 190, p["ink"], 0.28 * u, 80)  # worktop
    c.rect(x0 - post - 2.0 * u, y1 - 0.6 * u, x1 + post + 2.0 * u, y1 + 0.2 * u, mix(p["frame_light"], lit, 0.45), 205)
    for f, tall in ((0.66, 4.4), (0.70, 3.4), (0.80, 4.0)):  # sauce bottles on the worktop
        bx = x0 + w * f
        c.poly([(bx - 1.0 * u, y1 - 0.6 * u), (bx - 1.0 * u, y1 - tall * 0.65 * u), (bx - 0.4 * u, y1 - tall * u), (bx + 0.4 * u, y1 - tall * u), (bx + 1.0 * u, y1 - tall * 0.65 * u), (bx + 1.0 * u, y1 - 0.6 * u)],
               mul(p["accent2"], 0.8), 170, p["ink"], 0.18 * u, glow=mul(lit, 0.16) + (235,))


def slider(c: Canvas, p: dict, cx, w: float, h: float, ground, rng: random.Random) -> None:
    """A warehouse's sliding door on its top rail: two leaves of riveted ribbed plate, cross braces, hazard edge, rollers, a bar across."""
    u = c.u
    w, h = w * u, h * u
    x0, x1, top = cx - w / 2, cx + w / 2, ground - h
    c.reserve(x0 - 6 * u, top - 8 * u, x1 + 6 * u, ground)
    c.rect(x0 + 1.8 * u, top + 1.8 * u, x1 + 1.8 * u, ground, mix(p["base"], p["dark"], 0.85), 114)
    for k in (0, 1):
        a, b = x0 + w * k / 2, x0 + w * (k + 1) / 2
        body = p["metal"] if k == 0 else mul(p["metal"], 0.9)
        c.rect(a, top, b, ground - 1.0 * u, body, 150, p["ink"], 0.35 * u, 70)
        n = int(round((b - a) / (4.4 * u)))
        for i in range(n):  # ribs
            x = a + (b - a) * i / n
            c.rect(x + 0.3 * u, top + 5.0 * u, x + 1.2 * u, ground - 8.0 * u, mix(body, p["frame_light"], 0.28), 170)
            c.rect(x + 2.6 * u, top + 5.0 * u, x + 3.4 * u, ground - 8.0 * u, mul(body, 0.74), 125)
        for y in (top, top + h * 0.47, ground - 9.0 * u):  # rails of the leaf, with rivets
            c.rect(a, y, b, y + 4.6 * u, mul(body, 0.82), 172, p["ink"], 0.25 * u, 75)
            c.rect(a + 0.3 * u, y + 0.2 * u, b - 0.3 * u, y + 0.8 * u, mix(body, p["frame_light"], 0.6), 190)
            for i in range(5):
                c.ellipse(a + (b - a) * (i + 0.5) / 5, y + 2.7 * u, 0.55 * u, 0.55 * u, p["ink"], 120)
        for e0, e1 in ((a, a + 2.2 * u), (b - 2.2 * u, b)):
            c.rect(e0, top, e1, ground - 1.0 * u, mul(body, 0.82), 172, p["ink"], 0.22 * u, 75)
        for wx in (a + (b - a) * 0.22, b - (b - a) * 0.22):  # rollers
            c.rect(wx - 1.0 * u, top - 3.6 * u, wx + 1.0 * u, top + 1.0 * u, p["metal_dark"], 170, p["ink"], 0.2 * u)
            c.ellipse(wx, top - 3.6 * u, 2.0 * u, 2.0 * u, p["metal"], 180, p["ink"], 0.25 * u)
            c.ellipse(wx, top - 3.6 * u, 0.7 * u, 0.7 * u, p["ink"], 120)
    c.rect(x0 - 5.0 * u, top - 6.4 * u, x1 + 5.0 * u, top - 4.6 * u, p["frame"], 180, p["ink"], 0.28 * u, 75)
    c.rect(x0 - 5.0 * u, top - 6.4 * u, x1 + 5.0 * u, top - 5.8 * u, p["frame_light"], 200)
    y0, y1 = ground - 4.2 * u, ground - 1.2 * u  # worn warning stripes along the foot
    c.rect(x0 + 0.4 * u, y0, x1 - 0.4 * u, y1, mul(p["accent"], 0.8), 150, p["ink"], 0.2 * u, 70)
    with c.clip([(x0 + 0.6 * u, y0), (x1 - 0.6 * u, y0), (x1 - 0.6 * u, y1), (x0 + 0.6 * u, y1)]):
        x = x0 - 3.0 * u
        while x < x1:
            c.poly([(x, y1), (x + 2.4 * u, y1), (x + 5.4 * u, y0), (x + 3.0 * u, y0)], p["ink"])
            x += 4.8 * u
    c.rect(cx - 0.4 * u, top, cx + 0.4 * u, ground - 1.0 * u, p["ink"], 70)
    for s in (-1, 1):  # pull handles
        hx = cx + s * 5.0 * u
        c.rect(hx - 0.8 * u, ground - 38.0 * u, hx + 0.8 * u, ground - 26.0 * u, p["frame_light"], 200, p["ink"], 0.25 * u, 80)
    y = ground - 31.5 * u  # the bar and its padlock
    c.rect(cx - 10.0 * u, y, cx + 10.0 * u, y + 2.0 * u, p["metal_dark"], 195, p["ink"], 0.28 * u, 80)
    c.rect(cx - 10.0 * u, y, cx + 10.0 * u, y + 0.5 * u, p["frame_light"], 205)
    c.rect(cx - 1.8 * u, y + 2.6 * u, cx + 1.8 * u, y + 6.4 * u, p["accent"], 200, p["ink"], 0.25 * u, 80)
    for k in range(5):
        rx, ry = x0 + rng.uniform(0.05, 0.95) * w, top + h * rng.choice((0.0, 0.47)) + 4.6 * u
        c.poly([(rx, ry), (rx + 1.1 * u, ry), (rx + 0.5 * u, ry + rng.uniform(6, 15) * u)], mix(p["metal"], p["accent"], 0.35))


def strip_windows(c: Canvas, p: dict, x0, x1, y, h: float, lit) -> None:
    """A row of wired-glass lights high under a warehouse's eaves, one pane tilted open."""
    u = c.u
    h = h * u
    n = max(3, int(round((x1 - x0) / (11.0 * u))))
    c.rect(x0 - 1.4 * u + 1.5 * u, y - 1.4 * u + 1.5 * u, x1 + 1.4 * u + 1.5 * u, y + h + 1.4 * u + 1.5 * u, mix(p["base"], p["dark"], 0.85), 116)
    c.rect(x0 - 1.4 * u, y - 1.4 * u, x1 + 1.4 * u, y + h + 1.4 * u, p["frame"], 158, p["ink"], 0.3 * u, 70)
    c.rect(x0 - 1.4 * u, y - 1.4 * u, x1 + 1.4 * u, y - 0.8 * u, p["frame_light"], 195)
    for i in range(n):
        a, b = x0 + (x1 - x0) * i / n + 0.5 * u, x0 + (x1 - x0) * (i + 1) / n - 0.5 * u
        on = lit is not None and i % 5 in (1, 2)
        c.rect(a, y, b, y + h, mix(p["glass"], lit, 0.4) if on else p["glass"], 75, p["ink"], 0.22 * u, 60, glow=mul(lit, 0.62) + (225,) if on else None)
        c.poly([(a + (b - a) * 0.5, y), (a + (b - a) * 0.8, y), (a + (b - a) * 0.4, y + h), (a + (b - a) * 0.1, y + h)], mix(p["glass"], p["glass_light"], 0.5))
        c.line([(a, y + h * 0.5), (b, y + h * 0.5)], p["frame"], 0.4 * u, 130, glow=DARK if on else None)
        if i == n - 2:
            c.poly([(a, y), (b, y), (b + 1.2 * u, y + h * 0.82), (a - 1.2 * u, y + h * 0.82)], mix(p["glass"], p["glass_light"], 0.7), 170, p["frame_light"], 0.5 * u, 190)


def cage(c: Canvas, p: dict, cx, w: float, bottom, h: float, laundry, rng: random.Random) -> None:
    """The iron cage people bolt over an upstairs window: a shelf with pots, bars, a tin roof, washing on a pole."""
    u = c.u
    w, h = w * u, h * u
    x0, x1, y0, y1 = cx - w / 2, cx + w / 2, bottom - h, bottom
    _shade(c, p, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], 2.0, 2.2)
    if laundry:
        c.line([(x0, y0 + 4.0 * u), (x1, y0 + 4.0 * u)], p["frame_light"], 0.45 * u, 175)
        x = x0 + 2.0 * u
        for i, tone in enumerate(laundry):
            wide, long = (6.4, 10.5) if i % 2 == 0 else (4.6, 8.0)
            if x + wide * u > x1 - 1.0 * u:
                break
            c.poly([(x, y0 + 4.2 * u), (x + wide * u, y0 + 4.2 * u), (x + (wide - 0.4) * u, y0 + (4.2 + long) * u), (x + 0.5 * u, y0 + (4.4 + long) * u)], tone, 165, p["ink"], 0.22 * u, 80)
            c.poly([(x + (wide - 1.8) * u, y0 + 4.2 * u), (x + wide * u, y0 + 4.2 * u), (x + (wide - 0.4) * u, y0 + (4.2 + long) * u), (x + (wide - 2.0) * u, y0 + (4.2 + long) * u)], mul(tone, 0.66), 150)
            if i % 2 == 0:
                c.poly([(x, y0 + 4.2 * u), (x - 1.6 * u, y0 + 7.6 * u), (x + 0.2 * u, y0 + 8.2 * u)], mul(tone, 0.8), 160, p["ink"], 0.18 * u)
            x += (wide + 2.2) * u
    for i in range(int(w / (4.4 * u)) + 1):
        x = x0 + w * i / int(w / (4.4 * u))
        c.rect(x - 0.3 * u, y0, x + 0.3 * u, y1, p["frame"], 185, p["ink"], 0.12 * u)
        c.rect(x - 0.3 * u, y0, x - 0.05 * u, y1, p["frame_light"], 195)
    for f in (0.5, 1.0):
        y = y0 + h * f
        c.rect(x0 - 0.4 * u, y - 0.9 * u, x1 + 0.4 * u, y + 0.3 * u, p["frame"], 190, p["ink"], 0.2 * u, 80)
        c.rect(x0 - 0.4 * u, y - 0.9 * u, x1 + 0.4 * u, y - 0.5 * u, p["frame_light"], 200)
    c.poly([(x0, y0 - 2.6 * u), (x1, y0 - 2.6 * u), (x1 + 1.8 * u, y0 + 0.2 * u), (x0 - 1.8 * u, y0 + 0.2 * u)], mix(p["metal"], p["accent"], 0.14), 190, p["ink"], 0.28 * u, 80)
    c.rect(x0, y0 - 2.6 * u, x1, y0 - 2.0 * u, p["frame_light"], 205)


def meter(c: Canvas, p: dict, x, y) -> None:
    """Electricity meter: grey box with a round dial, conduit up the wall."""
    u = c.u
    c.rect(x + 3.2 * u, 0, x + 4.8 * u, y, p["metal_dark"], 155, p["ink"], 0.2 * u, 80)
    c.rect(x + 3.35 * u, 0, x + 3.75 * u, y, p["frame_light"], 185)
    _box(c, p, x, y, x + 8.0 * u, y + 11.0 * u, p["metal"])
    c.ellipse(x + 4.0 * u, y + 4.4 * u, 2.7 * u, 2.7 * u, p["glass"], 120, p["ink"], 0.25 * u)
    c.line([(x + 4.0 * u, y + 4.4 * u), (x + 5.4 * u, y + 3.2 * u)], p["frame_light"], 0.35 * u, 150)
    c.rect(x + 1.8 * u, y + 8.4 * u, x + 6.2 * u, y + 9.4 * u, p["accent2"], 160, p["ink"], 0.15 * u)


def mailbox(c: Canvas, p: dict, x, y) -> None:
    u = c.u
    _box(c, p, x, y, x + 10.0 * u, y + 8.0 * u, p["accent"], 165, 0.8)
    c.rect(x + 1.8 * u, y + 1.9 * u, x + 8.2 * u, y + 2.9 * u, p["ink"], 90)
    c.rect(x + 4.2 * u, y + 5.0 * u, x + 5.8 * u, y + 6.2 * u, p["metal_dark"], 150, p["ink"], 0.15 * u)


def pen(c: Canvas, p: dict, cx, w: float, h: float, ground, lit) -> None:
    """The loading door slid open: a lit room with a floor, a post from floor to ceiling with a ring for a chain, a hanging lamp and a
    water bowl. What moves about in there and the wire gate in front of it are drawn by the street scene ch1_dog_wound_up (ST-90)."""
    u = c.u
    x0, x1, y0 = cx - w * u / 2, cx + w * u / 2, ground - h * u
    floor = ground - 7.0 * u
    c.reserve(x0 - 8 * u, y0 - 8 * u, x1 + 8 * u, ground)
    room = lambda level: dict(glow=mul(lit, level) + (225,))  # noqa: E731
    for side in (-1, 1):  # the two leaves, pushed back out of the way
        ex = x0 if side < 0 else x1
        a, b = sorted((ex, ex + side * 7.0 * u))
        c.rect(a, y0 - 1.0 * u, b, ground - 1.0 * u, p["metal"], 160, p["ink"], 0.35 * u, 70)
        for i in range(3):
            c.rect(a + (0.8 + 2.2 * i) * u, y0 + 1.0 * u, a + (1.4 + 2.2 * i) * u, ground - 3.0 * u, p["metal_dark"], 130)
    c.rect(x0, y0, x1, ground, mul(p["base"], 0.55), 70, p["ink"], 0.5 * u, 60, **room(0.30))
    for i in range(1, 6):  # wall boards
        x = x0 + (x1 - x0) * i / 6
        c.rect(x - 0.2 * u, y0, x + 0.2 * u, floor, mul(p["base"], 0.35), 60, **room(0.2))
    c.rect(x0, floor - 9.0 * u, x1, floor, mul(p["base"], 0.42), 70, **room(0.22))  # a darker damp skirting
    c.poly([(cx - 9.0 * u, y0 + 9.5 * u), (cx - 1.0 * u, y0 + 9.5 * u), (cx + 20.0 * u, floor), (cx - 30.0 * u, floor)], mul(p["base"], 0.7), None, **room(0.42))
    c.rect(x0, floor, x1, ground, mul(p["light"], 0.5), 90, **room(0.5))
    c.rect(x0, floor, x1, floor + 0.5 * u, mul(p["light"], 0.8), 110, **room(0.62))
    px = cx + 12.0 * u  # the post
    c.rect(px - 2.6 * u, y0, px + 2.6 * u, floor + 3.0 * u, p["metal"], 150, p["ink"], 0.35 * u, 70, **room(0.2))
    c.rect(px - 2.6 * u, y0, px - 1.6 * u, floor + 3.0 * u, p["frame_light"], 180, **room(0.55))
    c.rect(px - 3.4 * u, floor + 2.0 * u, px + 3.4 * u, floor + 3.6 * u, p["metal_dark"], 150, p["ink"], 0.25 * u, **room(0.16))
    for dy, tone, level in ((0.0, p["ink"], 0.05), (0.5, mix(p["accent"], p["metal_dark"], 0.5), 0.34)):  # the band the chain hangs from, bright where it is worn
        c.rect(px - 3.2 * u, floor - (15.4 - dy) * u, px + 3.2 * u, floor - (12.6 + dy) * u, tone, 150, **room(level))
    c.rect(cx - 5.2 * u, y0, cx - 4.8 * u, y0 + 6.0 * u, p["ink"], 90, **room(0.08))
    c.poly([(cx - 7.0 * u, y0 + 6.0 * u), (cx - 3.0 * u, y0 + 6.0 * u), (cx - 0.6 * u, y0 + 9.4 * u), (cx - 9.4 * u, y0 + 9.4 * u)], p["metal_dark"], 150, p["ink"], 0.25 * u, **room(0.12))
    c.rect(cx - 8.4 * u, y0 + 9.2 * u, cx - 1.6 * u, y0 + 10.0 * u, lit, None, glow=lit + (255,))
    c.poly([(x0 + 9.0 * u, floor + 1.4 * u), (x0 + 16.0 * u, floor + 1.4 * u), (x0 + 15.0 * u, floor + 4.0 * u), (x0 + 10.0 * u, floor + 4.0 * u)], p["metal"], 150, p["ink"], 0.2 * u, **room(0.3))
    c.rect(x0 - 8.0 * u, y0 - 4.0 * u, x1 + 8.0 * u, y0 - 2.6 * u, p["metal_dark"], 165, p["ink"], 0.25 * u, 70)  # the rail
    c.rect(x0 - 8.0 * u, y0 - 4.0 * u, x1 + 8.0 * u, y0 - 3.6 * u, p["frame_light"], 190)


def passage(c: Canvas, p: dict, cx, w: float, h: float, ground, lit, gate: bool = False) -> None:
    """A lane between two buildings, seen straight in (BG-165): brick sides running back, a wet floor, and at the far end either a lit
    street (`lit`: she can walk through) or darkness. `gate`: a wire gate chained shut across the mouth, so it shows what is in the way."""
    u = c.u
    x0, x1, y0 = cx - w * u / 2, cx + w * u / 2, ground - h * u
    ex0, ex1 = cx - w * u * 0.17, cx + w * u * 0.13  # the far end, a little off centre
    ey0, ey1 = ground - h * u * 0.80, ground - 9.0 * u
    c.reserve(x0 - 3 * u, y0 - 4 * u, x1 + 3 * u, ground)
    c.rect(x0, y0, x1, ground, mul(p["dark"], 0.35), 40, p["ink"], 0.6 * u, 40)
    left, right = [(x0, y0), (ex0, ey0), (ex0, ey1), (x0, ground)], [(x1, y0), (ex1, ey0), (ex1, ey1), (x1, ground)]
    c.poly(left, mul(p["base"], 0.42), 60)
    c.poly(right, mul(p["base"], 0.60), 60)
    for side, tone in ((left, 0.30), (right, 0.42)):  # courses of brick, closer together further in
        for i in range(1, 9):
            f = i / 9
            c.line([(side[0][0], y0 + (ground - y0) * f), (side[1][0], ey0 + (ey1 - ey0) * f)], mul(p["base"], tone), 0.35 * u, 50)
    floor = [(x0, ground), (ex0, ey1), (ex1, ey1), (x1, ground)]
    c.poly(floor, mul(p["base"], 0.34), 70)
    if lit:
        fw, fh = ex1 - ex0, ey1 - ey0
        for i in range(6):  # haze over the street at the end, brightest near its lamps
            tone = mul(lit, 0.46 + 0.10 * i)
            c.rect(ex0, ey0 + fh * i / 6, ex1, ey0 + fh * (i + 1) / 6, tone, None, glow=tone + (235,))
        tone = mul(lit, 0.20)  # houses against it, one near and one further off, and a cable between them
        c.poly([(ex0 + fw * x, ey0 + fh * y) for x, y in ((0, 0.18), (0.30, 0.24), (0.30, 0.34), (0.38, 0.34), (0.38, 1), (0, 1))], tone, None, glow=tone + (235,))
        c.poly([(ex0 + fw * x, ey0 + fh * y) for x, y in ((0.72, 0.42), (0.86, 0.36), (1, 0.40), (1, 1), (0.72, 1))], mul(lit, 0.27), None, glow=mul(lit, 0.27) + (235,))
        c.line([(ex0 + fw * x, ey0 + fh * y) for x, y in ((0.30, 0.27), (0.5, 0.36), (0.72, 0.42))], tone, 0.3 * u, None)
        c.rect(ex0 + fw * 0.10, ey0 + fh * 0.48, ex0 + fw * 0.24, ey0 + fh * 0.60, mul(lit, 0.85), None, glow=mul(lit, 0.85) + (255,))  # someone is in
        c.rect(ex0 + fw * 0.54, ey0 + fh * 0.52, ex0 + fw * 0.57, ey1, tone, None, glow=tone + (235,))  # a street lamp
        c.ellipse(ex0 + fw * 0.555, ey0 + fh * 0.50, 0.9 * u, 0.7 * u, lit, None, glow=lit + (255,))
        mid = (ex0 + ex1) / 2
        for half, level in ((0.46, 0.30), (0.24, 0.52)):  # its light on the wet floor
            c.poly([(ex0, ey1), (ex1, ey1), (mid + w * u * half, ground), (mid - w * u * half, ground)], mul(lit, level), None, glow=mul(lit, level) + (200,))
        for x, far in ((ex0, x0), (ex1, x1)):  # and on the edges of the walls next to it
            c.poly([(x, ey0), (x + (far - x) * 0.16, ey0 + (y0 - ey0) * 0.16), (x + (far - x) * 0.16, ey1 + (ground - ey1) * 0.16), (x, ey1)], mul(lit, 0.46), None, glow=mul(lit, 0.46) + (200,))
    else:
        c.rect(ex0, ey0, ex1, ey1, mul(p["dark"], 0.5), 40)
    px = x1 - w * u * 0.10  # a downpipe inside, on the lit side
    c.rect(px - 0.9 * u, y0, px + 0.9 * u, ground - 1.5 * u, mul(p["metal"], 0.6), 90, p["ink"], 0.25 * u, 60)
    for x in (x0, x1):  # corner stones of the two walls
        c.rect(x - 1.6 * u, y0 - 0.5 * u, x + 1.6 * u, ground, p["base"], 158, p["ink"], 0.3 * u, 70)
        c.rect(x - 1.6 * u, y0, x - 1.0 * u, ground, p["light"], 180)
    c.rect(x0 - 3.0 * u, y0 - 3.6 * u, x1 + 3.0 * u, y0, p["metal_dark"], 165, p["ink"], 0.3 * u, 70)  # the beam between them
    c.rect(x0 - 3.0 * u, y0 - 3.6 * u, x1 + 3.0 * u, y0 - 3.0 * u, p["frame_light"], 190)
    if not gate:
        return
    gx0, gx1, gy0, gy1 = x0 + 1.8 * u, x1 - 1.8 * u, ground - h * u * 0.86, ground - 2.0 * u
    step, wire = 3.4 * u, mul(p["frame_light"], 0.62)
    x = gx0 - (gy1 - gy0)
    while x < gx1:  # chain link, clipped to the frame
        for a, b in (((x, gy1), (x + gy1 - gy0, gy0)), ((x, gy0), (x + gy1 - gy0, gy1))):
            t0, t1 = max(0.0, (gx0 - a[0]) / (gy1 - gy0)), min(1.0, (gx1 - a[0]) / (gy1 - gy0))
            if t0 < t1:
                c.line([(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t) for t in (t0, t1)], wire, 0.34 * u, 150)
        x += step
    mid = (gx0 + gx1) / 2
    for a, b in ((gx0, mid - 0.4 * u), (mid + 0.4 * u, gx1)):  # two leaves
        for r in ((a, gy0, a + 1.6 * u, gy1), (b - 1.6 * u, gy0, b, gy1), (a, gy0, b, gy0 + 1.6 * u), (a, gy1 - 1.6 * u, b, gy1), (a, gy0 + 15 * u, b, gy0 + 16.2 * u)):
            c.rect(*r, p["metal"], 175, p["ink"], 0.25 * u, 80)
            c.rect(r[0], r[1], r[0] + 0.5 * u, r[3], p["frame_light"], 195)


def vent(c: Canvas, p: dict, x0, y0, w: float, h: float) -> None:
    u = c.u
    x1, y1 = x0 + w * u, y0 + h * u
    _box(c, p, x0 - 1.2 * u, y0 - 1.2 * u, x1 + 1.2 * u, y1 + 1.2 * u, p["frame"], 150, 1.2)
    c.rect(x0, y0, x1, y1, p["ink"], 80)
    y = y0 + 0.6 * u
    while y < y1 - 1.0 * u:
        c.rect(x0, y, x1, y + 1.5 * u, p["metal"], 145)
        c.rect(x0, y, x1, y + 0.4 * u, p["frame_light"], 180)
        y += 2.6 * u


def condenser(c: Canvas, p: dict, x, y) -> None:
    """Air conditioner's outdoor unit, 26 x 18 u (0.76 m wide); its feet are behind the parapet. Fan guard, louvres, service panel, lagged pipes."""
    u = c.u
    x1, y1 = x + 26.0 * u, y + 18.0 * u
    for k, tone in ((0.0, mix(p["frame_light"], p["metal"], 0.4)), (1.7, p["metal_dark"])):  # pipes leave the right side and go down behind the wall
        run = [(x1 - 0.5 * u, y + (7.6 + k) * u), (x1 + (3.4 - k) * u, y + (7.6 + k) * u), (x1 + (4.6 - k) * u, y + (9.0 + k) * u), (x1 + (4.6 - k) * u, y1)]
        c.line(run, p["ink"], 1.9 * u, 130)
        c.line(run, tone, 1.3 * u, 160)
    _box(c, p, x, y, x1, y1, p["metal"], 155, 0.9)
    c.rect(x - 0.5 * u, y - 0.5 * u, x1 + 0.5 * u, y + 1.0 * u, mix(p["metal"], p["frame_light"], 0.45), 185, p["ink"], 0.22 * u)  # lid
    c.rect(x - 0.3 * u, y - 0.35 * u, x1 + 0.3 * u, y, mix(p["frame_light"], WHITE, 0.2), 200)
    cx, cy, r = x + 8.6 * u, y + 8.4 * u, 6.4 * u
    c.ellipse(cx, cy, r + 0.7 * u, r + 0.7 * u, mul(p["metal"], 0.66), 120, p["ink"], 0.2 * u)
    c.ellipse(cx, cy, r, r, p["ink"], 60)
    for k in range(3):  # blades, each a lit half and a shaded half
        a = math.radians(20 + 120 * k)
        def at(turn: float, far: float, a=a):
            return cx + far * r * math.cos(a + turn), cy + far * r * math.sin(a + turn)
        c.poly([at(0, 0.16), at(-0.28, 0.86), at(0.1, 0.92), at(0.52, 0.80)], mul(p["metal"], 0.55), 95)
        c.poly([at(0, 0.16), at(-0.28, 0.86), at(0.1, 0.92)], mul(p["metal"], 0.82), 110)
    for f in (0.36, 0.60, 0.82):  # wire guard
        ring = [(cx + f * r * math.cos(math.tau * i / 28), cy + f * r * math.sin(math.tau * i / 28)) for i in range(29)]
        c.line(ring, mix(p["metal"], p["frame_light"], 0.35), 0.24 * u, 170)
    for k in range(4):
        a = math.radians(45 * k + 12)
        dx, dy = r * math.cos(a), r * math.sin(a)
        c.line([(cx - dx, cy - dy), (cx + dx, cy + dy)], mix(p["metal"], p["frame_light"], 0.35), 0.24 * u, 170)
    c.ellipse(cx, cy, 1.1 * u, 1.1 * u, p["metal"], 185, p["ink"], 0.18 * u)
    c.rect(x + 16.6 * u, y + 1.4 * u, x + 16.9 * u, y1, p["ink"], 80)  # seam of the service panel
    for k in range(5):
        top = y + (2.8 + 1.5 * k) * u
        c.rect(x + 18.2 * u, top, x + 23.8 * u, top + 0.75 * u, p["ink"], 80)
        c.rect(x + 18.2 * u, top + 0.75 * u, x + 23.8 * u, top + 1.0 * u, mix(p["metal"], p["frame_light"], 0.6), 180)
    c.rect(x + 18.2 * u, y + 10.8 * u, x + 22.0 * u, y + 12.6 * u, mul(p["frame_light"], 0.8), 160, p["ink"], 0.15 * u)  # rating plate
    rust = mix(p["metal"], (122, 66, 40), 0.55)
    for rx, long in ((2.0, 3.2), (15.4, 2.4), (24.4, 4.4)):
        c.poly([(x + rx * u, y + 1.1 * u), (x + (rx + 0.5) * u, y + 1.1 * u), (x + (rx + 0.2) * u, y + (1.1 + long) * u)], rust)


def cap(c: Canvas, p: dict, spec: dict, rng: random.Random) -> None:
    """Roof edge (24 u, transparent above): a parapet with a coping stone, and things people keep on a flat roof behind it."""
    u, W, H = c.u, c.w, c.h
    roof = H - float(spec.get("parapet", 9.0)) * u
    for it in spec.get("clutter", []):
        x, kind = float(it["x"]) * u, it["t"]
        if kind == "tank":  # stainless water tank on its legs
            for lx in (x + 1.5 * u, x + 13.0 * u):
                c.line([(lx, roof), (lx, roof - 3.0 * u)], p["metal_dark"], 0.9 * u, 140)
            body = Canvas.octagon(x, roof - 14.0 * u, x + 14.5 * u, roof - 2.6 * u, 2.4 * u)
            c.poly(body, p["metal"], 155, p["ink"], 0.3 * u, 70)
            c.rect(x + 2.0 * u, roof - 11.6 * u, x + 4.0 * u, roof - 5.0 * u, p["frame_light"], 190)
            c.rect(x + 11.0 * u, roof - 12.0 * u, x + 14.2 * u, roof - 4.8 * u, mul(p["metal"], 0.6), 120)
            for f in (0.35, 0.65):
                y = roof - 14.0 * u + 11.4 * u * f
                c.rect(x, y, x + 14.5 * u, y + 0.5 * u, p["ink"], 90)
            c.rect(x + 5.6 * u, roof - 15.2 * u, x + 8.9 * u, roof - 13.9 * u, p["metal_dark"], 150, p["ink"], 0.2 * u)
        elif kind == "antenna":
            c.line([(x, roof), (x, 1.0 * u)], p["metal_dark"], 0.8 * u, 150)
            for y, r in ((2.0, 4.6), (4.4, 5.6), (6.8, 6.4)):
                c.line([(x - r * u, y * u + 0.8 * u), (x + r * u, y * u)], p["metal_dark"], 0.5 * u, 150)
        elif kind == "condenser":
            condenser(c, p, x, roof - 13.8 * u)
        elif kind == "pipe":
            c.line([(x, roof), (x, roof - 7.0 * u), (x + 3.0 * u, roof - 9.0 * u)], p["ink"], 2.4 * u, 140)
            c.line([(x, roof), (x, roof - 7.0 * u), (x + 3.0 * u, roof - 9.0 * u)], p["metal"], 1.7 * u, 160)
        else:
            raise KeyError(f"unknown roof item '{kind}'")
    c.rect(0, roof, W, H, p["base"], 135)
    c.rect(0, roof, W, roof + 2.4 * u, p["light"], 168, p["ink"], 0.3 * u, 75)
    c.rect(0, roof, W, roof + 0.5 * u, mix(p["light"], WHITE, 0.25), 190)
    c.rect(0, roof + 2.4 * u, W, roof + 3.6 * u, mix(p["base"], p["dark"], 0.8), 115)
    c.rect(0, H - 0.6 * u, W, H, p["ink"], 80)
