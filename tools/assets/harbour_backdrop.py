"""Draw the harbour skyline behind chapter one's street (BG-114): flat silhouettes of cranes, warehouses and stacked
containers, with only the beacons on the cranes lit, instead of rows of coloured windows.

Usage: python tools/assets/harbour_backdrop.py     (deterministic; both layers tile left to right)

Writes art/environment/backdrop/harbour_far.webp and harbour_mid.webp plus their `_glow.webp`, 2560 px wide at 4x
(640 logical pixels), the format BackdropLayer expects.
"""
from __future__ import annotations

import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "art" / "environment" / "backdrop"
WIDTH = 640
SCALE = 4
SUPER = 2  # drawn at 8x, saved at 4x: thin crane members stay smooth

BELOW = 110  # logical pixels of dark harbour water under the quay, so a view down past the street never ends in sky

BEACON = (255, 70, 60)


class Layer:
    """Draws in logical pixels, y up from the bottom edge; everything is drawn three times so the strip tiles."""

    def __init__(self, height: int, water: tuple[int, int, int], glint: tuple[int, int, int], seed: int) -> None:
        self.height = height + BELOW
        self.k = SCALE * SUPER
        size = (WIDTH * self.k, self.height * self.k)
        self.art = Image.new("RGBA", size, (0, 0, 0, 0))
        self.light = Image.new("RGBA", size, (0, 0, 0, 0))
        self._art = ImageDraw.Draw(self.art)
        self._light = ImageDraw.Draw(self.light)
        self.box(0, -BELOW, WIDTH, BELOW, water)
        rng = random.Random(seed)
        for _ in range(26):  # short flat ripples, fewer further down
            depth = rng.random() ** 2 * BELOW * 0.7
            self.box(rng.uniform(0, WIDTH), -4 - depth, rng.uniform(10, 44), 0.7, glint)

    def _points(self, points, shift):
        return [((x + shift) * self.k, (self.height - BELOW - y) * self.k) for x, y in points]

    def poly(self, points, colour) -> None:
        for shift in (-WIDTH, 0, WIDTH):
            self._art.polygon(self._points(points, shift), fill=(*colour, 255))

    def box(self, x, y, w, h, colour) -> None:
        self.poly([(x, y), (x + w, y), (x + w, y + h), (x, y + h)], colour)

    def line(self, a, b, width, colour) -> None:
        for shift in (-WIDTH, 0, WIDTH):
            self._art.line(self._points([a, b], shift), fill=(*colour, 255), width=max(1, int(width * self.k)))

    def lamp(self, x, y, w, h, colour, strength=1.0) -> None:
        for shift in (-WIDTH, 0, WIDTH):
            (x0, y0), (x1, y1) = self._points([(x, y + h), (x + w, y)], shift)
            self._light.rectangle([x0, y0, x1, y1], fill=(*colour, int(255 * strength)))

    def save(self, name: str) -> None:
        size = (WIDTH * SCALE, self.height * SCALE)
        OUT.mkdir(parents=True, exist_ok=True)
        self.art.resize(size, Image.LANCZOS).save(OUT / f"{name}.webp", "WEBP", quality=92, method=6)
        core = self.light.resize(size, Image.LANCZOS)
        halo = core.filter(ImageFilter.GaussianBlur(5))
        Image.alpha_composite(halo, core).save(OUT / f"{name}_glow.webp", "WEBP", quality=92, method=6)
        print(f"ok  {name} {size[0]}x{size[1]}")


def crane(layer: Layer, x: float, height: float, body, shade, left: bool) -> None:
    """A ship-to-shore gantry crane seen from the side: two legs, a portal beam, an apex mast and a long boom."""
    side = -1 if left else 1
    legs, boom_y = height * 0.22, height * 0.68
    for leg in (0, legs):
        layer.box(x + leg - 0.8, 0, 1.6, boom_y, body)
    layer.line((x, boom_y * 0.3), (x + legs, boom_y * 0.62), 0.5, body)
    layer.box(x - 1, boom_y * 0.3, legs + 2, 1.2, body)
    root = x + (0 if left else legs)
    tip = root + side * height * 0.62
    back = root - side * (legs + height * 0.2)
    layer.poly([(back, boom_y), (tip, boom_y + 0.4), (tip, boom_y + 1.6), (back, boom_y + 2.4)], body)
    apex = (root - side * 2, height)
    layer.line((root, boom_y), apex, 1.1, body)
    layer.line((root - side * legs, boom_y), apex, 0.8, body)
    layer.line(apex, (root + side * height * 0.5, boom_y + 1), 0.45, shade)
    layer.line(apex, (back + side * 2, boom_y + 1), 0.45, shade)
    cab = root + side * height * 0.24
    layer.box(cab - 1.6, boom_y - 3, 3.2, 3, body)
    layer.line((cab, boom_y - 3), (cab, boom_y * 0.5), 0.35, shade)
    layer.lamp(apex[0] - 0.5, height, 1.0, 1.0, BEACON, 0.75)


def warehouse(layer: Layer, x: float, w: float, h: float, colour, shade, saw: bool) -> None:
    if saw:
        bay = w / max(1, round(w / 22))
        at = x
        while at < x + w - 0.1:
            layer.poly([(at, 0), (at, h), (at + bay * 0.86, h + 7), (at + bay, h), (at + bay, 0)], colour)
            at += bay
    else:
        layer.poly([(x, 0), (x, h), (x + w * 0.5, h + w * 0.13), (x + w, h), (x + w, 0)], colour)
    layer.box(x, 0, w, 3, shade)


def far() -> None:
    layer = Layer(80, (44, 45, 52), (58, 60, 68), 2)
    rng = random.Random(1)
    body, shade, crane_colour = (44, 45, 52), (38, 39, 45), (49, 50, 58)
    for x, height, left in ((34, 58, True), (86, 64, True), (262, 66, False), (430, 60, True), (560, 62, False)):
        crane(layer, x, height, crane_colour, shade, left)
    x = 0.0
    while x < WIDTH:
        w = min(rng.choice([34, 46, 58, 72]), WIDTH - x)
        if WIDTH - x - w < 28:
            w = WIDTH - x
        warehouse(layer, x, w, rng.uniform(7, 14), body, shade, False)
        x += w
    for x in (160, 340, 500):  # containers stacked two or three high on the quay
        for row, count in enumerate((4, 3, 1)):
            for i in range(count):
                layer.box(x + row * 3 + i * 9, 12 + row * 3.6, 8.4, 3.3, body if (i + row) % 2 else crane_colour)
    layer.save("harbour_far")


def mid() -> None:
    layer = Layer(110, (28, 29, 34), (38, 39, 46), 3)
    rng = random.Random(4)
    body, shade = (30, 31, 37), (24, 25, 30)
    x = 0.0
    while x < WIDTH:
        w = min(rng.choice([64, 84, 110]), WIDTH - x)
        if WIDTH - x - w < 50:
            w = WIDTH - x
        warehouse(layer, x, w, rng.uniform(52, 72), body, shade, rng.random() < 0.5)
        x += w
    for x, h in ((150, 106), (430, 98)):
        layer.poly([(x, 50), (x + 1.2, h), (x + 5.2, h), (x + 6.4, 50)], body)
    layer.save("harbour_mid")


if __name__ == "__main__":
    far()
    mid()
