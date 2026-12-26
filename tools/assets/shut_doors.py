"""Doors on props that lead nowhere must look shut from afar (BG-165). Paints that onto the finished pictures.

python tools/assets/shut_doors.py    writes common__stairwell_hut_shut{,_n}.png (the lit stairwell with its door closed, boarded and
                                     its lamp dead), broadcast_roof__care_door{,_n}.png (the same door closed but not boarded:
                                     the caregiver comes out of it later), broadcast_roof__care_door_open{,_n,_glow}.png (the same door swung
                                     right back into a lit passage) and puts a padlocked bar across the pump hut's door (does nothing the second time)
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, PngImagePlugin

PROPS = Path("art/environment/scene_props")
HUT = PROPS / "rooftop/rooftop__stairwell_hut"
SHUT = PROPS / "common/common__stairwell_hut_shut"
CARE = PROPS / "broadcast_roof/broadcast_roof__care_door"
PUMP = PROPS / "broadcast_outside/broadcast_outside__pump_hut"
SS = 4  # supersampling
INK, WOOD, STEEL, GREEN = (22, 24, 30), (104, 88, 72), (112, 120, 128), (36, 66, 56)


class Sheet:
    """Colour and height drawn together at SS times the picture's size."""

    def __init__(self, size):
        big = (size[0] * SS, size[1] * SS)
        self.size, self.colour, self.height = size, Image.new("RGBA", big, (0, 0, 0, 0)), Image.new("L", big, 0)
        self._c, self._h = ImageDraw.Draw(self.colour), ImageDraw.Draw(self.height)

    def poly(self, points, fill, height, ink=1.3):
        pts = [(x * SS, y * SS) for x, y in points]
        self._c.polygon(pts, fill=(*fill, 255))
        self._h.polygon(pts, fill=height)
        if ink:
            self._c.line(pts + pts[:1], fill=(*INK, 255), width=round(ink * SS), joint="curve")

    def rect(self, x0, y0, x1, y1, fill, height, ink=1.3):
        self.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], fill, height, ink)

    def line(self, a, b, fill, width):
        self._c.line([a[0] * SS, a[1] * SS, b[0] * SS, b[1] * SS], fill=(*fill, 255), width=round(width * SS))

    def dot(self, x, y, r, fill, height):
        box = [(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS]
        self._c.ellipse(box, fill=(*fill, 255), outline=(*INK, 255), width=SS // 2)
        self._h.ellipse(box, fill=height)

    def onto(self, picture, normal):
        colour = self.colour.resize(self.size, Image.LANCZOS)
        height = np.asarray(self.height.resize(self.size, Image.LANCZOS)).astype(float) / 24
        dy, dx = np.gradient(height)
        n = np.dstack([-dx, dy, np.ones_like(dx)])  # Y+ is up, as in the other normal pictures
        n = (n / np.linalg.norm(n, axis=2, keepdims=True) * 0.5 + 0.5) * 255
        bumps = Image.fromarray(np.dstack([n, np.asarray(colour)[..., 3]]).round().astype("uint8"), "RGBA")
        return Image.alpha_composite(picture, colour), Image.alpha_composite(normal, bumps)


def shade(colour, k):
    return tuple(min(255, round(v * k)) for v in colour)


def plank(s, x0, y0, x1, y1, wide, seed):
    """A board nailed across: split ends, two streaks of grain, a light upper edge and two nails at each end."""
    rng = np.random.default_rng(seed)
    d = np.array([x1 - x0, y1 - y0], float)
    long = np.hypot(*d)
    d /= long
    across = np.array([-d[1], d[0]])
    at = lambda along, side: tuple(np.array([x0, y0]) + d * along + across * side * wide / 2)
    wood = shade(WOOD, rng.uniform(0.9, 1.08))
    s.poly([at(1, 0.5), at(long + 2, 0.5), at(long, 1.45), at(0, 1.45)], shade(GREEN, 0.45), 40, 0)  # its shadow on the door
    s.poly([at(0, -1), at(long - 2, -1), at(long + 2, -0.2), at(long - 1, 0.3), at(long + 1, 1), at(2, 1), at(-2, 0.4), at(1, -0.1)], wood, 110)
    s.line(at(2, -0.72), at(long - 3, -0.72), shade(wood, 1.3), 1.1)
    for side in (-0.25, 0.4):
        a, b = sorted(rng.uniform(0.08, 0.92, 2) * long)
        s.line(at(a, side), at(b + 8, side + 0.08), shade(wood, 0.72), 0.9)
    for along in (6, long - 7):
        for side in (-0.4, 0.45):
            s.dot(*at(along, side), 1.5, shade(STEEL, 0.75), 150)


def stairwell(target, boarded):
    picture, normal = Image.open(f"{HUT}.png").convert("RGBA"), Image.open(f"{HUT}_n.png").convert("RGBA")
    s = Sheet(picture.size)
    s.rect(166, 164, 279, 413, INK, 0, 0)
    s.rect(169, 167, 276, 409, GREEN, 60)
    s.poly([(171, 169), (274, 169), (274, 173), (171, 173)], shade(GREEN, 1.5), 66, 0)
    s.poly([(171, 169), (175, 169), (175, 407), (171, 407)], shade(GREEN, 1.35), 66, 0)
    s.rect(180, 182, 265, 270, shade(GREEN, 0.86), 50, 0.9)
    s.rect(180, 284, 265, 394, shade(GREEN, 0.86), 50, 0.9)
    s.rect(206, 198, 239, 226, (26, 32, 40), 30)
    for x, y, tall in ((188, 300, 34), (252, 330, 46), (214, 372, 24)):  # paint gone, rust under it
        s.poly([(x, y), (x + 7, y + 3), (x + 5, y + tall), (x + 1, y + tall - 6)], (92, 60, 42), 44, 0)
    s.rect(270, 188, 277, 206, shade(STEEL, 0.6), 80, 0.9)
    s.rect(270, 360, 277, 378, shade(STEEL, 0.6), 80, 0.9)
    s.rect(178, 288, 192, 312, shade(STEEL, 0.7), 80, 0.9)
    s.dot(185, 296, 3.6, STEEL, 120)
    if boarded:
        plank(s, 150, 262, 294, 236, 21, 3)
        plank(s, 152, 330, 292, 352, 22, 8)
    out, bumps = s.onto(picture, normal)
    a = np.asarray(out).copy()
    lamp = a[118:172, 84:132, :3].astype(float)
    lit = lamp[..., 0] > 70
    lit[:, :5] = lit[:, 43:] = lit[:4] = False  # the wall around it
    lamp[lit] = lamp[lit].mean(axis=1, keepdims=True) * [0.30, 0.33, 0.36]  # the bulb is dead
    a[118:172, 84:132, :3] = lamp.clip(0, 255)
    Image.fromarray(a, "RGBA").save(f"{target}.png", optimize=True)
    bumps.save(f"{target}_n.png", optimize=True)


def open_care():
    """The leaf stands back against the side of the passage, so people walk in through the light and are gone behind the wall."""
    x0, x1, y0, y1 = 166, 278, 163, 413
    picture, normal = Image.open(f"{HUT}.png").convert("RGBA"), Image.open(f"{HUT}_n.png").convert("RGBA")
    glow = Image.open(f"{HUT}_glow.png").convert("RGBA")
    art = np.asarray(picture).copy()
    strip = art[y0:y1, 169:180, :3].astype(float).mean(axis=1)                   # the lit wall seen through the gap, row by row
    for band in ((0, 135), (150, 228)):                                          # no cracks and scratches smeared across
        rows = np.arange(*band)
        for c in range(3):
            strip[rows, c] = np.polyval(np.polyfit(rows, strip[rows, c], 3), rows)
    xs = np.linspace(0, 1, x1 - x0)
    fall = 1.0 - 0.34 * np.abs(xs - 0.42) ** 1.5 * 2.0                           # brightest under the passage lamp
    art[y0:y1, x0:x1, :3] = (strip[:, None] * fall[None, :, None]).clip(0, 255)
    art[y0:y1, x0:x1, 3] = 255
    picture = Image.fromarray(art, "RGBA")
    s = Sheet(picture.size)
    s.poly([(x0, y0), (x1, y0), (x1, y0 + 4), (x0, y0 + 4)], (120, 88, 40), 20, 0)                   # under the lintel
    s.line((x0, 317), (x1, 317), (134, 98, 40), 1.4)                                                 # where the paint changes
    s.line((x0, 396), (x1, 396), (74, 54, 28), 1.2)                                                  # skirting
    s.line((x0, 401), (x1, 401), (74, 54, 28), 1.0)
    for x in (188, 232):                                                                             # a handrail along the passage
        s.line((x, 322), (x, 331), (92, 76, 48), 2.4)
    s.line((x0, 321), (253, 321), (*INK,), 5.0)
    s.line((x0, 321), (253, 321), (176, 160, 122), 2.8)
    leaf = [(252, y0 + 8), (x1 - 2, y0 + 1), (x1 - 2, y1 - 1), (252, y1 - 8)]
    s.poly(leaf, shade(GREEN, 0.8), 40)
    s.poly([(252, y0 + 8), (256, y0 + 7), (256, y1 - 7), (252, y1 - 8)], shade(GREEN, 1.7), 60, 0.8)  # its edge catches the light
    s.poly([(260, 196), (270, 194), (270, 222), (260, 223)], (26, 32, 40), 30, 0.8)
    for y in (188, 360):
        s.rect(272, y, 279, y + 18, shade(STEEL, 0.6), 80, 0.9)
    s.rect(257, 289, 262, 306, shade(STEEL, 0.8), 80, 0.8)
    out, bumps = s.onto(picture, normal)
    flat = np.asarray(normal).copy()
    flat[y0:y1, x0:x1] = (128, 128, 255, 255)
    bumps = s.onto(picture, Image.fromarray(flat, "RGBA"))[1]
    out.save(f"{CARE}_open.png", optimize=True)
    bumps.save(f"{CARE}_open_n.png", optimize=True)
    g = np.asarray(glow).copy()
    shine = np.asarray(out)[y0:y1, x0:x1].astype(float)
    shine[..., :3] *= 0.62
    shine[:, 252 - x0:] = 0                                                      # the leaf does not shine
    g[y0:y1, x0:x1] = shine.round().astype("uint8")
    Image.fromarray(g, "RGBA").save(f"{CARE}_open_glow.png", optimize=True)


def pump():
    if Image.open(f"{PUMP}.png").info.get("bar"):
        return
    s = Sheet(Image.open(f"{PUMP}.png").size)
    s.poly([(352, 301), (478, 301), (478, 307), (352, 307)], (26, 32, 40), 30, 0)
    s.rect(350, 284, 480, 301, STEEL, 120)
    s.poly([(352, 286), (478, 286), (478, 289), (352, 289)], shade(STEEL, 1.4), 124, 0)
    for x in (353, 465):
        s.rect(x, 279, x + 12, 306, shade(STEEL, 0.72), 150)
        s.dot(x + 6, 284, 1.6, shade(STEEL, 1.2), 175)
        s.dot(x + 6, 301, 1.6, shade(STEEL, 1.2), 175)
    for x in (381, 437):
        s.poly([(x, 290), (x + 6, 290), (x + 4, 299), (x + 1, 297)], (122, 74, 46), 116, 0)
    s.rect(410, 279, 426, 308, shade(STEEL, 0.62), 150)
    s._c.arc([411 * SS, 299 * SS, 425 * SS, 325 * SS], 180, 360, fill=(*INK, 255), width=5 * SS)
    s._c.arc([412 * SS, 300 * SS, 424 * SS, 324 * SS], 180, 360, fill=(*shade(STEEL, 1.25), 255), width=3 * SS)
    s.rect(407, 312, 429, 332, (168, 128, 58), 190)
    s.poly([(409, 314), (427, 314), (427, 317), (409, 317)], (214, 176, 98), 194, 0)
    s.rect(416, 319, 420, 327, INK, 150, 0)
    mark = PngImagePlugin.PngInfo()
    mark.add_text("bar", "1")
    out, bumps = s.onto(Image.open(f"{PUMP}.png").convert("RGBA"), Image.open(f"{PUMP}_n.png").convert("RGBA"))
    out.save(f"{PUMP}.png", optimize=True, pnginfo=mark)
    bumps.save(f"{PUMP}_n.png", optimize=True)


if __name__ == "__main__":
    stairwell(SHUT, True)
    stairwell(CARE, False)
    open_care()
    pump()
