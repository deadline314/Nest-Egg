"""Pickups painted as things lying in the world, not as enlarged menu icons (BG-124).

    python tools/assets/world_icons.py [id ...]

Writes art/items/world/<id>.png with _n.png and _glow.png, in the same painter and line weight as the facades. The picture is the 24 x 24
world-pixel frame the game draws pickups in (ItemIcons.WORLD_SIZE); its bottom edge is the pavement. A picture with a normal map counts as
"placed": the game stands it on the ground, lets the street lamps light it, and draws no contour around it.
"""
import math
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

from cel_facade import Canvas  # noqa: E402
from cel_tile import mix, mul  # noqa: E402

FRAME = 24  # world pixels
SCALE = 6   # picture pixels per world pixel, like the facades
INK = (20, 18, 34)


def panel(quad, bow: float):
    """(0..1, 0..1) on a sheet -> picture pixels; quad = top left, top right, bottom right, bottom left in world pixels.
    bow: how far the middle of the sheet sags (thin damp paper is never a flat board)."""
    a, b, c, d = quad

    def at(s: float, t: float):
        top = [a[i] + (b[i] - a[i]) * s for i in (0, 1)]
        low = [d[i] + (c[i] - d[i]) * s for i in (0, 1)]
        sag = bow * math.sin(math.pi * s)
        return ((top[0] + (low[0] - top[0]) * t) * SCALE, (top[1] + (low[1] - top[1]) * t + sag) * SCALE)
    return at


def patch(at, s0, t0, s1, t1):
    steps = [s0 + (s1 - s0) * i / 6 for i in range(7)]
    return [at(s, t0) for s in steps] + [at(s, t1) for s in reversed(steps)]


def edge(at, t):
    return [at(i / 10, t) for i in range(11)]


def flyer(c: Canvas) -> None:
    """A folded leaflet somebody stood on the pavement, open towards us: text on the left page, the echo sign on the right, feet soaked."""
    u = c.u
    paper, teal = (240, 240, 242), (44, 150, 166)
    c.ellipse(12.2 * u, 22.4 * u, 10.4 * u, 1.5 * u, (8, 6, 20, 120))
    text = panel([(2.8, 11.6), (11.6, 9.4), (11.6, 21.4), (2.8, 23.5)], 0.55)
    cover = panel([(11.6, 9.4), (20.9, 10.9), (20.4, 23.3), (11.6, 21.4)], 0.4)
    for at, tone, side in ((text, mul(paper, 0.82), -1), (cover, paper, 1)):
        n = 16
        for i in range(n):  # darker in the fold, and the height map climbs away from it, so a lamp picks one page
            out = (i + 0.5) / n if side > 0 else 1.0 - (i + 0.5) / n
            shade = mul(tone, 0.80 + 0.22 * min(1.0, out * 2.2))
            right = min(1.0, (i + 1.1) / n)
            c.poly(patch(at, i / n, 0, right, 1), shade, int(90 + 90 * out))
            for k in range(5):  # rain has climbed into the bottom edge
                c.poly(patch(at, i / n, 0.80 + 0.04 * k, right, 1), mix(shade, (58, 56, 84), 0.12 + 0.09 * k))
    # right page: the echo sign over a title block
    for r in (0.34, 0.24, 0.14):
        arc = [cover(0.52 + r * math.cos(a), 0.44 + r * 0.74 * math.sin(a)) for a in (math.radians(-145 + 110 * i / 14) for i in range(15))]
        c.line(arc, teal, 0.66 * u, None, glow=mix(teal, (255, 255, 255), 0.15) + (210,))
    x, y = cover(0.52, 0.44)
    c.ellipse(x, y, 0.55 * u, 0.6 * u, teal, None, glow=teal + (210,))
    c.poly(patch(cover, 0.18, 0.54, 0.86, 0.65), mul(teal, 0.62))
    c.poly(patch(cover, 0.18, 0.69, 0.68, 0.72), mul(paper, 0.5))
    # left page: a photo block and lines of text
    c.poly(patch(text, 0.12, 0.10, 0.84, 0.34), mix(mul(teal, 0.5), INK, 0.25))
    c.poly(patch(text, 0.12, 0.26, 0.84, 0.34), mul(teal, 0.36))
    for i, long in enumerate((0.84, 0.76, 0.84, 0.6, 0.8)):
        c.poly(patch(text, 0.12, 0.42 + i * 0.075, long, 0.45 + i * 0.075), mul(paper, 0.42))
    # the corner that curled in the damp, the lit rim of the sheet, a thin ink edge
    c.poly([cover(0.72, -0.05), cover(1.06, -0.05), cover(1.06, 0.16), cover(1.0, 0.16), cover(0.72, 0.0)], (0, 0, 0, 0), 128)
    c.poly([cover(0.72, 0.0), cover(1.0, 0.16), cover(0.74, 0.17)], mul(paper, 0.62), 175, INK, 0.22 * u)
    c.line(edge(text, 0.0), mul(paper, 1.0), 0.4 * u, 190)
    c.line([cover(0, 0), cover(0.36, 0), cover(0.72, 0)], mul(paper, 1.05), 0.4 * u, 190)
    c.line([text(1, 0), text(1, 1)], mul(paper, 0.5), 0.3 * u, 80)
    c.line([text(0, 0), text(0, 1)] + edge(text, 1)[1:] + edge(cover, 1) + [cover(1, 0.16)], INK, 0.3 * u)


THINGS = {"doc_flyer": flyer}


def make(ident: str) -> None:
    size = FRAME * SCALE
    c = Canvas(size, size, SCALE, INK, random.Random(ident), transparent=True)
    c.wrap = False
    THINGS[ident](c)
    out = ROOT / "art/items/world"
    for image, suffix in zip(c.finish(4.0, 1.2), ("", "_n", "_glow")):
        image.save(out / f"{ident}{suffix}.png", optimize=True)
    print(ident)


if __name__ == "__main__":
    from texture_import import finish_pipeline
    for name in sys.argv[1:] or THINGS:
        make(name)
    sys.exit(finish_pipeline(0))
