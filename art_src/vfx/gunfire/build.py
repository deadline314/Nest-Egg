"""Build the gunfire atlas and the projectile atlas (NE-579) from the generated sheets in this folder and from drawn shapes.

    python art_src/vfx/gunfire/build.py [--sheet <preview.png>]

sheets.json lists every cut: which sheet, the box around one flash or puff, and the point that sits on the muzzle or the wall.
Writes art/vfx/gunfire/gunfire_atlas.png + .json (premultiplied colour: flames add light, smoke and dust cover what is behind)
and art/projectiles/tracers.png (straight alpha, white; the game tints it). Prompts and seeds are kept in sheets.json.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

HERE = Path(__file__).parent
ROOT = HERE.parents[2]
ATLAS_WIDTH = 1024
PAD = 2
RNG = np.random.default_rng(579)


def premultiplied(rgb: np.ndarray, alpha: np.ndarray) -> Image.Image:
    data = np.dstack([np.clip(rgb, 0, 1), np.clip(alpha, 0, 1)])
    return Image.fromarray((data * 255 + 0.5).astype(np.uint8), "RGBA")


def shrink(image: Image.Image, size: tuple[int, int]) -> Image.Image:
    """Resize premultiplied colour channel by channel. Pillow would multiply by alpha once more and leave white specks on soft edges."""
    return Image.merge("RGBA", [channel.resize(size, Image.LANCZOS) for channel in image.split()])


def edge_fade(shape: tuple[int, int], margin: int) -> np.ndarray:
    """Zero at the box border except the anchored left side, so that a cut never shows a straight edge."""
    h, w = shape
    y = np.minimum(np.arange(h), np.arange(h)[::-1]) / margin
    x = np.arange(w)[::-1] / margin
    return np.clip(np.minimum(y[:, None], x[None, :]), 0, 1)


def cut_light(image: Image.Image, cut: dict, cover: float) -> Image.Image:
    """Burning gas photographed on black: the picture itself is already premultiplied light."""
    x0, y0, x1, y1 = cut["box"]
    a = np.asarray(image.crop((x0, y0, x1, y1)).convert("RGB")).astype(np.float32) / 255
    ax = cut["anchor"][0] - x0
    a = np.clip((a - 0.03) / 0.97, 0, 1)
    keep = np.clip((np.arange(a.shape[1]) - ax + 2) / 4.0, 0, 1)  # everything left of the muzzle is gun barrel
    a *= (keep[None, :] * edge_fade(a.shape[:2], 10))[..., None]
    light = a.max(axis=2)
    return premultiplied(a, light * cover)


def cut_matter(image: Image.Image, cut: dict, gain: float) -> Image.Image:
    """Smoke, dust and water on black: brightness becomes coverage, the colour stays pale so that the game can tint it."""
    x0, y0, x1, y1 = cut["box"]
    a = np.asarray(image.crop((x0, y0, x1, y1)).convert("RGB")).astype(np.float32) / 255
    luma = a.mean(axis=2)
    h, w = luma.shape
    y = np.minimum(np.arange(h), np.arange(h)[::-1]) / 10
    x = np.minimum(np.arange(w), np.arange(w)[::-1]) / 10
    if cut.get("wall"):
        x = np.arange(w)[::-1] / 10
    fade = np.clip(np.minimum(y[:, None], x[None, :]), 0, 1)
    alpha = np.clip((luma - 0.035) * gain, 0, 1) * fade
    shade = np.clip(0.55 + luma * 0.6, 0, 1)
    return premultiplied(shade[..., None].repeat(3, 2) * alpha[..., None], alpha)


def cut_scar(image: Image.Image, cut: dict) -> Image.Image:
    """Bullet scars on white: distance from white becomes coverage."""
    x0, y0, x1, y1 = cut["box"]
    a = np.asarray(image.crop((x0, y0, x1, y1)).convert("RGB")).astype(np.float32) / 255
    luma = a.mean(axis=2)
    h, w = luma.shape
    yy, xx = np.mgrid[0:h, 0:w]
    r = np.hypot((xx - w / 2) / (w / 2), (yy - h / 2) / (h / 2))
    alpha = np.clip((0.93 - luma) * 3.2, 0, 1)
    alpha = np.clip(ndimage.gaussian_filter(alpha, 0.8), 0, 1) * np.clip((1.0 - r) * 5, 0, 1)
    return premultiplied(a * alpha[..., None], alpha)


def painted_scars() -> list[tuple[str, Image.Image, tuple[float, float]]]:
    """Brick, tile and concrete walls show the same painted bullet marks as the props (tools/assets/hit_marks.py)."""
    sys.path.insert(0, str(ROOT / "tools/assets"))
    import hit_marks
    cells = []
    for name, row in (("scar_concrete", 1), ("scar_brick", 2), ("scar_tile", 3)):
        for cell in hit_marks.cells()[row][:4]:
            a = np.asarray(cell.crop((24, 0, 72, 48))).astype(np.float32) / 255
            cells.append((name, premultiplied(a[..., :3] * a[..., 3:], a[..., 3]), (0.5, 0.5)))
    return cells


def rupture(seed: int) -> Image.Image:
    """Floor heaved up from below a blow, seen from the side: thick blocks leaning away from the middle, the worn floor pale on
    top and rough broken stone in front, crumbs between them. The bottom edge is the floor line."""
    rng = np.random.default_rng(900 + seed)
    s, w, h = 8, 140, 34
    big = (h * s, w * s)

    def octave(cell: int) -> np.ndarray:
        coarse = rng.random((max(2, big[0] // cell), max(2, big[1] // cell))).astype(np.float32)
        return np.asarray(Image.fromarray(coarse).resize((big[1], big[0]), Image.BICUBIC))

    height = octave(40) + octave(18) * 0.55 + octave(8) * 0.35 + octave(4) * 0.16
    lit = np.clip(0.5 + (np.roll(height, -3, 0) - height) * 1.3, 0, 1)
    stones = ndimage.gaussian_filter((octave(10) > 0.78).astype(np.float32), 1.5)
    worn = 0.85 + 0.3 * octave(6)
    down = (np.arange(big[0]) / big[0])[:, None]
    rgb = np.zeros(big + (3,), np.float32)
    alpha = np.zeros(big, np.float32)

    def mask(points: np.ndarray, blur: float) -> np.ndarray:
        im = Image.new("L", (big[1], big[0]))
        ImageDraw.Draw(im).polygon([(float(x) * s, float(y) * s) for x, y in points], fill=255)
        return np.asarray(im.filter(ImageFilter.GaussianBlur(blur))).astype(np.float32) / 255

    def rim(m: np.ndarray, size: int) -> np.ndarray:
        return np.clip(m - ndimage.minimum_filter(m, size), 0, 1)

    def paint(m: np.ndarray, value: np.ndarray) -> None:
        rgb[:] = rgb * (1 - m[..., None]) + np.clip(value, 0, 1)[..., None] * np.array([1, 0.975, 0.94], np.float32) * m[..., None]
        alpha[:] = np.maximum(alpha, m)

    def rough(points: np.ndarray, amount: float) -> np.ndarray:
        out = []
        for a, b in zip(points, np.roll(points, -1, 0)):
            d = b - a
            length = max(float(np.hypot(*d)), 1e-3)
            steps = max(1, int(length / 2.2))
            out += [a + d * t / steps + np.array([-d[1], d[0]]) / length * (rng.uniform(-amount, amount) if t else 0) for t in range(steps)]
        return np.array(out)

    def block(x: float, size: float, lean: float, tone: float) -> None:
        half, top = size * rng.uniform(0.75, 1.05), size * rng.uniform(0.62, 0.85)
        c, k = np.cos(lean), np.sin(lean)
        at = lambda u, v: np.array([x + u * c + v * k, h + 1.5 + u * k - v * c])
        crown = [at(-half * rng.uniform(0.84, 1.0), top * rng.uniform(0.8, 1.0)), at(-half * 0.3, top), at(half * 0.6, top * rng.uniform(0.95, 1.05)),
                 at(half * rng.uniform(0.84, 1.04), top * rng.uniform(0.7, 0.95))]
        body = mask(rough(np.array([at(-half, -top * 0.9), *crown, at(half * rng.uniform(0.76, 1.0), top * 0.1), at(half * 0.6, -top * 0.9)]), size * 0.05), 1.6)
        paint(body, (tone * (0.45 + 0.85 * lit) + stones * 0.1) * (1.12 - 0.55 * down) * (1 - rim(body, 9) * 0.75))
        under = np.array([-k, c]) * top * 0.2
        face = mask(rough(np.array(crown + [p + under for p in crown[::-1]]), size * 0.03), 1.2) * body
        paint(face * 0.96, (0.6 + 0.12 * c) * worn * (1 - rim(face, 5) * 0.45))

    mid = w * rng.uniform(0.46, 0.54)
    blocks = []
    for side in (-1, 1):
        x = rng.uniform(9, 13)
        for low, high, lean_from, lean_to in ((17, 22, 34, 52), (12, 16, 20, 36), (8, 12, 8, 24), (5, 8, -10, 14)):
            size = rng.uniform(low, high)
            blocks.append((mid + side * x, size, -side * np.deg2rad(rng.uniform(lean_from, lean_to))))
            x += size * rng.uniform(0.7, 0.95) + 2.5
    for x, size, lean in sorted(blocks, key=lambda b: -b[1] * rng.uniform(0.8, 1.2)):
        block(x, size, lean, rng.uniform(0.4, 0.52))
    for _ in range(16):
        far = rng.normal(0, 34)
        size = rng.uniform(1.4, 4.4) * (1 - min(0.6, abs(far) / 110))
        angles = np.sort(rng.uniform(0, 2 * np.pi, 7))
        r = size * rng.uniform(0.7, 1, 7)
        crumb = mask(np.stack([np.clip(mid + far, 7, w - 7) + r * np.cos(angles) * 1.3, h - size * 0.4 + r * np.sin(angles) * 0.85], 1), 1.2)
        paint(crumb, rng.uniform(0.34, 0.5) * (0.6 + 0.8 * lit) * (1 - rim(crumb, 7) * 0.6) + np.clip(crumb - np.roll(crumb, 7, 0), 0, 1) * 0.35)
    alpha *= np.clip(np.minimum(np.arange(big[1]), np.arange(big[1])[::-1]) / (4 * s), 0, 1)[None, :]
    return shrink(premultiplied(rgb * alpha[..., None], alpha), (w, h))


def casing(kind: str) -> Image.Image:
    """A spent case lying along +x, mouth on the right."""
    scale = 4
    w, h = (56, 22) if kind == "brass" else (60, 28)
    im = Image.new("RGBA", (w * scale, h * scale))
    d = ImageDraw.Draw(im)
    s = scale
    if kind == "brass":
        body, dark, light = (190, 142, 62), (92, 60, 26), (252, 226, 150)
        shape = [(6, 4), (36, 4), (42, 7), (52, 7), (52, 15), (42, 15), (36, 18), (6, 18)]
        rim = (2, 3, 6, 19)
    else:
        body, dark, light = (150, 34, 30), (70, 14, 16), (230, 96, 78)
        shape = [(14, 4), (56, 4), (57, 8), (57, 20), (56, 24), (14, 24)]
        rim = (3, 3, 15, 25)
    d.polygon([(x * s, y * s) for x, y in shape], fill=body + (255,))
    d.rounded_rectangle([v * s for v in rim], radius=s, fill=((198, 150, 70) if kind == "hull" else (150, 108, 46)) + (255,))
    a = np.asarray(im).astype(np.float32) / 255
    y = np.linspace(0, 1, a.shape[0])[:, None]
    lit = np.exp(-((y - 0.3) / 0.1) ** 2)
    shade = np.clip(1.15 - y * 1.05, 0.25, 1.1)
    rgb = a[..., :3] * shade[..., None] + (np.array(light) / 255) * (lit * 0.55)[..., None] * a[..., 3:4]
    mouth = np.zeros(a.shape[:2])
    mouth[:, int(a.shape[1] * 0.9):int(a.shape[1] * 0.93)] = 0.6
    rgb = rgb * (1 - mouth[..., None]) + np.array(dark) / 255 * mouth[..., None]
    out = premultiplied(rgb * a[..., 3:4], a[..., 3])
    return shrink(out, (w, h))


def chip(seed: int) -> Image.Image:
    """A broken-off piece: light top, dark underside. White, the game tints it (concrete, wood, glass, metal)."""
    rng = np.random.default_rng(seed)
    s, n = 4, 24
    angles = np.sort(rng.uniform(0, 2 * np.pi, 6 + seed % 3))
    radius = rng.uniform(0.45, 1.0, len(angles))
    stretch = (1.0, rng.uniform(0.45, 0.8))
    pts = [((0.5 + 0.44 * r * np.cos(a) * stretch[0]) * n * s, (0.5 + 0.44 * r * np.sin(a) * stretch[1]) * n * s) for a, r in zip(angles, radius)]
    im = Image.new("L", (n * s, n * s))
    ImageDraw.Draw(im).polygon(pts, fill=255)
    a = np.asarray(im).astype(np.float32) / 255
    top = np.clip(a - np.roll(a, 6, axis=0), 0, 1)
    y = np.linspace(1.0, 0.45, n * s)[:, None]
    rgb = np.clip(a * y * 0.75 + top * 0.6, 0, 1)
    return shrink(premultiplied(rgb[..., None].repeat(3, 2), a), (n, n))


def smooth(a: np.ndarray, lo: float, hi: float) -> np.ndarray:
    t = np.clip((a - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


# Photographed fire read as a flamethrower at sixteen pixels, so the flashes are drawn.
# Gas leaving a barrel: name -> [forward jet length, its half angle, side jets (angle, length, half angle), variants]. Lengths are fractions of the cell.
BURSTS = {
    # The rifle's brake throws most of the gas out to both sides; "sure" means no jet is ever left out.
    "flash_rifle": {"jet": 0.62, "spread": 0.2, "sides": [(1.12, 0.5, 0.27), (0.7, 0.26, 0.16)], "count": 8, "tones": "fire", "size": (104, 104), "calm": 0.6, "rags": 3, "sure": True},
    # The smg: one short jet that leans another way every shot.
    "flash_small": {"jet": 0.9, "spread": 0.22, "sides": [(0.95, 0.34, 0.2)], "count": 8, "tones": "fire", "size": (96, 80), "lean": 0.42, "rags": 2},
    "flash_shotgun": {"jet": 0.94, "spread": 0.3, "sides": [(0.5, 0.7, 0.16)], "count": 6},
    # The shotgun's three muzzles (NE-641) are cut in flat steps like the rolling fire: name them with "tones".
    "flash_breath": {"jet": 0.72, "spread": 0.5, "sides": [(0.62, 0.7, 0.24), (1.1, 0.42, 0.2)], "count": 5, "tones": "fire"},
    "flash_choke": {"jet": 0.97, "spread": 0.1, "sides": [(0.13, 0.5, 0.05)], "count": 5, "tones": "fire", "size": (208, 48), "calm": 0.32},
    "flash_arc": {"jet": 0.62, "spread": 0.2, "sides": [(0.42, 0.55, 0.1)], "count": 5, "tones": "cold"},
    # The pistol: a short round ball with a few torn tongues.
    "flash_pistol": {"jet": 0.92, "spread": 0.5, "sides": [(0.8, 0.62, 0.3), (1.4, 0.4, 0.26)], "count": 6, "tones": "fire", "size": (96, 88), "rags": 2},
    # The railgun: a thin torn arc of gas along the barrel and two short vents, no star at the muzzle (it read as an arrowhead).
    "flash_rail": {"jet": 0.98, "spread": 0.07, "sides": [(1.25, 0.2, 0.12), (0.2, 0.5, 0.05)], "count": 5, "tones": "cold", "size": (208, 64), "calm": 0.4},
    # Not a muzzle: metal struck so hard that it glows, torn to all sides.
    "hot_spot": {"jet": 1.0, "spread": 0.3, "sides": [(0.95, 0.95, 0.24), (2.35, 0.7, 0.28)], "count": 4, "tones": "hot", "size": (72, 72), "rags": 1, "centre": True, "sure": True, "calm": 0.8},
}
# (heat where the step begins, its colour), from the torn rim to the core.
TONES = {
    "fire": ((0.05, (0.33, 0.06, 0.03)), (0.15, (0.80, 0.21, 0.05)), (0.32, (1.0, 0.48, 0.11)), (0.56, (1.0, 0.80, 0.42))),
    "hot": ((0.05, (0.62, 0.13, 0.03)), (0.16, (1.0, 0.45, 0.10)), (0.34, (1.0, 0.86, 0.62))),
    "cold": ((0.05, (0.30, 0.08, 0.05)), (0.14, (0.86, 0.34, 0.12)), (0.30, (0.62, 0.74, 0.92)), (0.55, (0.88, 0.95, 1.0))),
}


def burst(name: str, seed: int) -> tuple[Image.Image, tuple[float, float]]:
    """One muzzle flash: burning gas, white where it is densest, pale yellow around, only a breath of orange at the torn rim.
    A forward jet and a few side jets of random length, so that no two shots look alike. The anchor is the middle of the muzzle."""
    spec = BURSTS[name]
    rng = np.random.default_rng(seed)
    w, h = spec.get("size", (128, 88))
    ss = 3
    y, x = np.mgrid[0:h * ss, 0:w * ss].astype(np.float32) / (w * ss)
    ax, ay = 0.5 if spec.get("centre") else 0.09, h / w / 2
    dx, dy = x - ax, y - ay
    warp = lambda s, k: (noise(w * ss, h * ss, s, s, seed * 7 + k) - 0.5)
    calm = spec.get("calm", 1.0)  # a long thin flash wanders less and starts from a smaller ball of gas
    dx = dx + calm * warp(16, 1) * 0.10 + calm * warp(6, 2) * 0.045
    dy = dy + calm * warp(16, 3) * 0.12 + calm * warp(6, 4) * 0.05
    r = np.hypot(dx, dy) + 1e-4
    angle = np.arctan2(dy, dx)
    lean = spec.get("lean", 0.09)
    lobes = [(rng.uniform(-lean, lean), spec["jet"] * rng.uniform(0.72, 1.0), spec["spread"] * rng.uniform(0.8, 1.25))]
    for tilt, length, half in spec["sides"]:
        for side in (-1, 1):
            if rng.random() < 0.8 or spec.get("sure"):
                lobes.append((side * tilt * rng.uniform(0.75, 1.25), length * rng.uniform(0.45, 1.15), half * rng.uniform(0.8, 1.3)))
    density = np.zeros_like(r)
    for tilt, length, half in lobes:
        reach = length * (1 - ax) * np.exp(-((angle - tilt) / half) ** 2)
        density = np.maximum(density, 1 - r / np.maximum(reach, 1e-3))
    r = np.hypot(np.where(dx < 0, dx * (1 if spec.get("centre") else 3.2), dx), dy)  # rounded at the back: the gas starts inside the barrel
    density = np.maximum(density, 0.9 - r / (0.12 * calm ** 0.6))  # the ball of gas at the muzzle itself
    grain = noise(w * ss, h * ss, 5, 3, seed * 7 + 5)
    density = density + (grain - 0.55) * 0.5 * smooth(r, 0.05, 0.5) * smooth(density, -0.12, 0.05)
    heat = np.clip(density, 0, 1)
    if "tones" in spec:
        heat *= np.clip((x * w - 6) / 3, 0, 1) * edge_fade(heat.shape, 14)
        blobs, count = ndimage.label(heat > 0.05)  # keep the flame and the few big torn pieces; the rest would be specks
        sizes = ndimage.sum_labels(np.ones_like(heat), blobs, np.arange(count + 1))
        heat *= np.isin(blobs, [k for k in np.argsort(-sizes[1:])[:spec.get("rags", 5)] + 1 if sizes[k] > 260])
        rgb = np.zeros((*heat.shape, 3), np.float32)
        for start, colour in TONES[spec["tones"]]:
            step = smooth(heat, start, start + 0.02)[..., None]
            rgb = rgb * (1 - step) + np.array(colour) * step
        return shrink(premultiplied(rgb, smooth(heat, 0.05, 0.07) * 0.9), (w, h)), (ax, 0.5)
    rgb = np.zeros((*heat.shape, 3), np.float32)
    for lo, hi, colour in ((0.0, 0.2, (0.42, 0.13, 0.03)), (0.1, 0.42, (0.46, 0.4, 0.17)), (0.3, 0.72, (0.16, 0.46, 0.7))):
        rgb += smooth(heat, lo, hi)[..., None] * np.array(colour)
    rgb = np.clip(rgb, 0, 1) * smooth(heat, 0.0, 0.2)[..., None]
    rgb *= (np.clip((x * w - 6) / 3, 0, 1) * edge_fade(heat.shape, 14))[..., None]
    light = rgb.max(axis=2)
    return shrink(premultiplied(rgb, light * 0.4), (w, h)), (ax, 0.5)


def cut_cloud(image: Image.Image, cut: dict, scale: float) -> tuple[Image.Image, Image.Image]:
    """One explosion cloud photographed on white -> the smoke without its fire, and the fire alone, both with the same outline.
    The game lays the fire over the smoke and lets it die first, so the ball goes from burning to black without changing shape."""
    x0, y0, x1, y1 = cut["box"]
    a = np.asarray(image.crop((x0, y0, x1, y1)).convert("RGB")).astype(np.float32) / 255
    h, w = a.shape[:2]
    y = np.minimum(np.arange(h), np.arange(h)[::-1]) / 8
    x = np.minimum(np.arange(w), np.arange(w)[::-1]) / 8
    fade = np.clip(np.minimum(y[:, None], x[None, :]), 0, 1)
    cover = np.clip((0.95 - a.min(axis=2)) / 0.72, 0, 1)  # a flame has almost no blue, so it counts as covered like the soot
    a = np.clip((a - (1 - cover[..., None])) / np.maximum(cover[..., None], 0.15), 0, 1)  # take the white paper out of the torn edge
    alpha = smooth(cover, 0.12, 0.85) * fade
    heat = smooth(a[..., 0] - a[..., 2], 0.12, 0.4)
    shade = np.clip(a.mean(axis=2) * (1 - heat * 0.75) * 1.7 + 0.03, 0, 0.8)
    smoke = premultiplied((shade * alpha)[..., None] * np.array([1.0, 0.97, 0.95]), alpha * 0.96)
    fire = premultiplied(np.clip(a * 1.15, 0, 1) * (heat * alpha)[..., None], heat * alpha * 0.75)
    size = (round(w * scale), round(h * scale))
    return shrink(smoke, size), shrink(fire, size)


def cold(image: Image.Image) -> Image.Image:
    """The same fire burning blue, for blasts that were turned around or are electric."""
    r, g, b, a = image.split()
    return Image.merge("RGBA", (b, g, r, a))


def ion_wake() -> Image.Image:
    """Air left glowing behind a rail slug: a few thin strands wandering around the line of flight, fading at both ends so that pieces overlap."""
    w, h = 192, 28
    x = np.linspace(0, 1, w)[None, :]
    y = np.linspace(-1, 1, h)[:, None]
    light = np.exp(-(y / 0.09) ** 2) * 0.55
    for i in range(3):
        path = (noise(w, 1, 9, 0, 80 + i) - 0.5) * 1.3
        light = light + np.exp(-((y - path) / 0.1) ** 2) * (0.35 + 0.5 * noise(w, 1, 6, 0, 90 + i))
    light = np.clip(light + np.exp(-(y / 0.5) ** 2) * 0.12, 0, 1) * np.sin(np.pi * x) ** 0.6 * (0.6 + 0.6 * noise(w, 1, 4, 0, 99))
    light = np.clip(light, 0, 1)
    return premultiplied(light[..., None].repeat(3, 2), light * 0.12)


def pack(cells: list[tuple[str, Image.Image, tuple[float, float]]]) -> tuple[Image.Image, dict]:
    order = sorted(range(len(cells)), key=lambda i: -cells[i][1].height)
    x = y = shelf = 0
    placed = {}
    for i in order:
        w, h = cells[i][1].size
        if x + w + PAD > ATLAS_WIDTH:
            x, y, shelf = 0, y + shelf + PAD, 0
        placed[i] = (x, y)
        x += w + PAD
        shelf = max(shelf, h)
    height = y + shelf
    height = (height + 3) // 4 * 4
    atlas = Image.new("RGBA", (ATLAS_WIDTH, height))
    table: dict[str, list] = {}
    for i, (name, image, anchor) in enumerate(cells):
        atlas.paste(image, placed[i])
        table.setdefault(name, []).append({"rect": [*placed[i], *image.size], "anchor": [round(anchor[0], 4), round(anchor[1], 4)]})
    return atlas, table


def noise(w: int, h: int, sx: float, sy: float, seed: int) -> np.ndarray:
    n = ndimage.gaussian_filter(np.random.default_rng(seed).normal(size=(h, w)), (sy, sx), mode="wrap")
    return (n - n.min()) / max(1e-6, n.max() - n.min())


def tracer_rows() -> Image.Image:
    """Eight styles, one row each: [tail | head] tinted by the game, then the same two halves of the white-hot core.
    A tail cell runs from faint (left) to the back of the head (right) and is stretched to the length of the streak;
    a head cell is square, its centre is the bullet's physical centre and half its width is 1.6 radii."""
    size = 64
    styles = ["rifle", "round", "compact", "pellet", "energy", "rail", "slug", "shell"]
    out = Image.new("RGBA", (size * 8, size * len(styles)), (255, 255, 255, 0))
    u = np.linspace(0, 1, size * 2)[None, :]
    v = np.linspace(-1, 1, size)[:, None]
    hx = np.linspace(-1.6, 1.6, size)[None, :]
    hy = np.linspace(-1.6, 1.6, size)[:, None]
    # name: head length, head width, tail width at the head, tail power, core width, raggedness
    shapes = {"rifle": (1.5, 0.3, 0.26, 1.5, 0.5, 0.10), "round": (1.15, 0.4, 0.32, 1.8, 0.5, 0.12), "compact": (1.0, 0.33, 0.27, 2.0, 0.5, 0.15),
              "pellet": (0.8, 0.32, 0.26, 2.2, 0.5, 0.35), "energy": (1.35, 0.56, 0.46, 1.3, 0.4, 0.25), "rail": (1.6, 0.26, 0.23, 0.9, 0.5, 0.05),
              "slug": (1.05, 0.92, 0.8, 1.6, 0.5, 0.45), "shell": (1.0, 0.8, 0.62, 1.8, 0.45, 0.4)}
    for row, style in enumerate(styles):
        length, width, tail_w, power, core, rag = shapes[style]
        n = noise(size * 2, size, 7, 2.2, 100 + row)
        # tail: narrows toward the far end and frays at the edges
        half = (tail_w / 1.6) * (0.18 + 0.82 * u ** 0.8) * (1 - rag * 0.8 * (1 - u) * n)
        body = np.exp(-(np.abs(v) / np.maximum(half, 1e-3)) ** 2.2)
        along = u ** power * (1 - rag * n * (1 - u) * 1.2)
        tail = np.clip(body * along, 0, 1)
        if style == "rail":
            for phase in (0, np.pi):
                strand = np.exp(-((v - 0.3 * u ** 0.4 * np.sin(u * 15 + phase)) / 0.05) ** 2)
                tail = np.maximum(tail, strand * u ** 1.4 * np.clip((1 - u) * 5, 0, 1) * 0.55)
        if style == "energy":
            for phase in (0, 2.2, 4.3):
                strand = np.exp(-((v - 0.3 * u ** 0.6 * np.sin(u * 11 + phase)) / 0.07) ** 2)
                tail = np.maximum(tail, strand * u ** 1.2 * np.clip((1 - u) * 5, 0, 1) * 0.6)
        tail_core = np.clip(np.exp(-(np.abs(v) / np.maximum(half * core, 1e-3)) ** 2.0) * u ** (power * 1.6), 0, 1)
        # head: a rounded slug, pointed at the front, that meets the tail at its back
        front = np.clip(hx / length, 0, 1)
        half_h = width * np.sqrt(np.clip(1 - front ** 1.9, 0, 1))
        back = np.clip((hx + 1.6) / 1.6, 0, 1)
        half_h = np.where(hx < 0, tail_w + (width - tail_w) * back ** 1.5, half_h)
        soft = 0.12 + 0.1 * (style in ("energy", "slug"))
        head = np.clip((half_h - np.abs(hy)) / soft + 0.5, 0, 1) * (hx < length)
        # the back edge has exactly the cross-section of the tail, so that the two cells join without a seam
        joint = np.exp(-(np.abs(hy) / tail_w) ** 2.2)
        head = np.where(hx < 0, joint * (1 - back) + head * back, head)
        halo = np.exp(-((hx / (length + 0.35)) ** 2 + (hy / (width + 0.4)) ** 2) * 2.4) * 0.28
        head = np.clip(np.maximum(head, halo) * np.clip((1.6 - np.abs(hx) * (hx > 0)) * 5, 0, 1), 0, 1)
        head_core = np.clip((half_h * core - np.abs(hy)) / 0.16 + 0.35, 0, 1) * np.clip((length * 0.92 - hx) * 6, 0, 1)
        head_core = np.where(hx < 0, np.exp(-(np.abs(hy) / (tail_w * core)) ** 2.0) * (1 - back) + head_core * back, head_core)
        for i, alpha in enumerate([tail, head, tail_core, head_core]):
            a8 = (np.clip(np.broadcast_to(alpha, (size, alpha.shape[1])), 0, 1) * 255).astype(np.uint8)
            cell = Image.new("RGBA", (a8.shape[1], size), (255, 255, 255, 0))
            cell.putalpha(Image.fromarray(a8))
            out.paste(cell, ([0, 128, 192, 320][i], row * size))
    return out


# The player's own guns: a thin hard-edged streak in flat steps, bright only at the very front. name: head length, half width, tail width at the head, how much of the tail is torn off.
HARD_ROUNDS = {"pistol": (1.25, 0.25, 0.19, 0.5), "compact": (0.95, 0.2, 0.15, 0.75), "rifle": (1.6, 0.2, 0.17, 0.3), "laser": (1.6, 0.19, 0.18, 0.05)}


def hard_rounds() -> Image.Image:
    """Same layout as tracer_rows (tail, head, core tail, core head) but without any glow: every edge is a cut."""
    size, ss = 64, 4
    out = Image.new("RGBA", (size * 8, size * len(HARD_ROUNDS)), (255, 255, 255, 0))
    u = np.linspace(0, 1, size * 2 * ss)[None, :]
    v = np.linspace(-1.6, 1.6, size * ss)[:, None]
    hx = np.linspace(-1.6, 1.6, size * ss)[None, :]
    for row, (length, width, tail_w, torn) in enumerate(HARD_ROUNDS.values()):
        n = noise(size * 2 * ss, size * ss, 26, 5, 300 + row)
        cut = lambda half, y: smooth(half - np.abs(y), -0.012, 0.012)
        half = tail_w * u ** 0.75
        step = u - np.abs(v) * 0.55 + (n - 0.5) * 0.3  # the steps end in a torn point, not in a straight cut
        tail = cut(half, v) * np.where(n > torn * (1 - u / 0.7) + 0.12, 1.0, 0.0) * np.select([step > 0.66, step > 0.36], [0.85, 0.5], 0.24)
        tail_core = cut(tail_w * 0.62 * np.clip((u - 0.68) / 0.32, 0, 1), v)
        front = np.clip(hx / length, 0, 1)
        back = np.clip((hx + 1.6) / 1.6, 0, 1)
        nose = np.where(hx < 0, tail_w + (width - tail_w) * back ** 1.4, width * np.sqrt(np.clip(1 - front ** 1.6, 0, 1)))
        head = cut(nose, v) * (hx < length)
        head_core = cut(np.where(hx < 0, tail_w * 0.62 + (width - tail_w) * 0.62 * back, nose - width * 0.34), v) * (hx < length * 0.86)
        for i, alpha in enumerate([tail, head, tail_core, head_core]):
            wide = np.broadcast_to(alpha, (size * ss, alpha.shape[1])).astype(np.float32)
            small = Image.fromarray((np.clip(wide, 0, 1) * 255).astype(np.uint8)).resize((wide.shape[1] // ss, size), Image.BOX)
            cell = Image.new("RGBA", small.size, (255, 255, 255, 0))
            cell.putalpha(small)
            out.paste(cell, ([0, 128, 192, 320][i], row * size))
    return out


def slit(seed: int) -> Image.Image:
    """The cut a torch leaves, seen on the wall: a thin ragged slit, white so that the game colours it from white-hot to burnt."""
    w, h, ss = 96, 24, 4
    y, x = np.mgrid[0:h * ss, 0:w * ss].astype(np.float32) / ss
    wander = (noise(w * ss, h * ss, 26, 90, 800 + seed) - 0.5) * 9
    edge = (noise(w * ss, h * ss, 5, 3, 810 + seed) - 0.5) * 3.5
    half = 4.2 * np.clip(1 - np.abs(x / w * 2 - 1) ** 2.4, 0, 1) ** 0.6
    inside = (np.abs(y - h / 2 + wander) < half + edge * (half > 1.2)).astype(np.float32) * (half > 0.4)
    return shrink(premultiplied(np.repeat(inside[..., None], 3, axis=2), inside), (w, h))


def puff(seed: int) -> Image.Image:
    """A small ball of powder smoke for a launcher or a shell: a few curling lobes in three flat greys (the big blast cloud turns to wire wool at this size)."""
    size, ss = 96, 3
    n = size * ss
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:n, 0:n].astype(np.float32) / n * 2 - 1
    x = x + (noise(n, n, 14, 14, seed + 1) - 0.5) * 0.16  # curls the edges of the lobes
    y = y + (noise(n, n, 14, 14, seed + 2) - 0.5) * 0.16
    grey, alpha = np.zeros((n, n), np.float32), np.zeros((n, n), np.float32)
    for k in range(13):
        turn, out = k * 2.4 + rng.uniform(-0.4, 0.4), 0.62 * (1 - k / 12) ** 0.6
        cx, cy, r = np.cos(turn) * out, np.sin(turn) * out * 0.85, rng.uniform(0.2, 0.32)
        inside = np.hypot(x - cx, y - cy) < r
        lit = np.hypot(x - cx + r * 0.3, y - cy + r * 0.38) / r
        grey = np.where(inside, np.select([lit < 0.7, lit < 1.08], [1.0, 0.86], 0.68), grey)
        alpha = np.where(inside, 1.0, alpha)
    alpha *= noise(n, n, 10, 10, seed + 3) > np.hypot(x, y) * 0.75 - 0.2  # torn only around the rim
    return shrink(premultiplied(np.repeat((grey * 0.8 * alpha)[..., None], 3, axis=2), alpha), (size, size))


def shell_flames() -> Image.Image:
    """Three tail flames of a cannon shell, cut in the same flat steps as the muzzle fire. The nozzle is the right edge, middle."""
    w, h, ss = 128, 64, 3
    out = Image.new("RGBA", (w * 3, h), (255, 255, 255, 0))
    y, x = np.mgrid[0:h * ss, 0:w * ss].astype(np.float32) / ss
    for k in range(3):
        back = (w - 1 - x) / w  # 0 at the nozzle, 1 at the tip
        sway = (noise(w * ss, h * ss, 22, 60, 640 + k) - 0.5) * 26 * back
        lick = noise(w * ss, h * ss, 20, 4, 650 + k)
        half = 13 * (1 - back) ** 0.7 * smooth(back, -0.12, 0.06) + 0.01
        heat = np.clip(1.05 - np.abs(y - h / 2 + sway) / half, 0, 1) * (1.15 - back) - smooth(back, 0.15, 0.9) * (lick - 0.25) * 1.1
        heat = np.where(back > 0.97, 0, np.clip(heat, 0, 1))
        blobs, count = ndimage.label(heat > 0.05)
        sizes = ndimage.sum_labels(heat > 0.05, blobs, range(1, count + 1))
        heat[~np.isin(blobs, 1 + np.argsort(sizes)[-4:])] = 0
        rgb, alpha = np.zeros(heat.shape + (3,), np.float32), (heat > 0.05).astype(np.float32)
        for start, colour in TONES["fire"]:
            rgb[heat > start] = colour
        rgba = (np.dstack([rgb * alpha[..., None], alpha]) * 255).astype(np.uint8)
        small = np.asarray(Image.fromarray(rgba, "RGBA").resize((w, h), Image.BOX)).astype(np.float32)
        small[..., :3] = np.where(small[..., 3:] > 0, small[..., :3] * 255 / np.maximum(small[..., 3:], 1), 0)  # the sheet is not premultiplied
        out.paste(Image.fromarray(np.clip(small, 0, 255).astype(np.uint8), "RGBA"), (k * w, 0))
    return out


def solid_rounds() -> Image.Image:
    """The two rounds that are slow enough to be seen as objects: a 40 mm grenade and a cannon shell, nose to the right."""
    s, w, h = 4, 96, 64
    sheet = Image.new("RGBA", (w, h * 2))
    for i, kind in enumerate(["grenade", "shell"]):
        im = Image.new("RGBA", (w * s, h * s))
        d = ImageDraw.Draw(im)
        p = lambda pts: [(x * s, y * s) for x, y in pts]
        if kind == "grenade":
            d.polygon(p([(20, 14), (52, 14), (52, 50), (20, 50)]), fill=(96, 104, 92, 255))
            d.pieslice([32 * s, 14 * s, 76 * s, 50 * s], -90, 90, fill=(196, 148, 58, 255))
            d.rectangle([44 * s, 12 * s, 52 * s, 52 * s], fill=(58, 62, 62, 255))
            d.rectangle([14 * s, 18 * s, 22 * s, 46 * s], fill=(70, 74, 76, 255))
        else:
            d.polygon(p([(12, 16), (54, 16), (76, 24), (88, 32), (76, 40), (54, 48), (12, 48)]), fill=(120, 124, 130, 255))
            d.rectangle([20 * s, 14 * s, 27 * s, 50 * s], fill=(176, 112, 52, 255))
            d.polygon(p([(70, 21.5), (76, 24), (88, 32), (76, 40), (70, 42.5)]), fill=(64, 68, 74, 255))
        a = np.asarray(im).astype(np.float32) / 255
        y = np.linspace(0, 1, h * s)[:, None]
        shade = np.clip(1.25 - np.abs(y - 0.33) * 2.0, 0.28, 1.2) + 0.5 * np.exp(-((y - 0.33) / 0.045) ** 2)
        a[..., :3] = np.clip(a[..., :3] * shade[..., None], 0, 1)
        im = Image.fromarray((a * 255).astype(np.uint8), "RGBA")
        outline = im.getchannel("A").filter(ImageFilter.MaxFilter(7))
        base = Image.new("RGBA", im.size, (14, 16, 20, 255))
        base.putalpha(outline)
        base.alpha_composite(im)
        sheet.paste(base.resize((w, h), Image.LANCZOS), (0, i * h))
    return sheet


def soft_rounds() -> Image.Image:
    """The projectiles that are not metal: a gob of spit and a sheet of paper. White or pale, tinted by the game."""
    s, w, h = 4, 96, 64
    sheet = Image.new("RGBA", (w, h * 2))
    y, x = np.mgrid[0:h * s, 0:w * s] / s
    # spit: a few blobs melting together, with a wet highlight
    field = np.zeros_like(x)
    for cx, cy, r in ((60, 32, 15), (44, 35, 11), (30, 31, 7), (18, 34, 4), (66, 22, 7)):
        field += r * r / ((x - cx) ** 2 + (y - cy) ** 2 + 1)
    body = np.clip((field - 1.0) * 3, 0, 1)
    rim = np.clip((field - 1.0) * 0.9, 0, 1)
    shine = np.exp(-(((x - 63) / 7) ** 2 + ((y - 25) / 3) ** 2) * 1.6) + 0.6 * np.exp(-(((x - 45) / 4) ** 2 + ((y - 30) / 2) ** 2) * 1.6)
    rgb = np.clip(0.3 + rim * 0.45 + shine, 0, 1)
    sheet.paste(Image.fromarray((np.dstack([rgb, rgb, rgb, body]) * 255).astype(np.uint8), "RGBA").resize((w, h), Image.LANCZOS), (0, 0))
    # paper: a crumpled bill, folded once, with rows of print too small to be letters and a red stamp
    im = Image.new("RGBA", (w * s, h * s))
    d = ImageDraw.Draw(im)
    p = lambda pts: [(a * s, b * s) for a, b in pts]
    d.polygon(p([(10, 22), (46, 10), (50, 44), (16, 54)]), fill=(226, 219, 200, 255))
    d.polygon(p([(46, 10), (86, 18), (82, 50), (50, 44)]), fill=(196, 188, 168, 255))
    for i in range(6):
        d.line(p([(16 + i * 0.6, 26 + i * 4), (41 + i * 0.6 - (i % 3) * 5, 17.5 + i * 4.2)]), fill=(118, 112, 102, 255), width=5)
        if i < 3:
            d.line(p([(53 + i * 0.6, 18 + i * 4.4), (78 - (i % 2) * 9, 23 + i * 4.2)]), fill=(112, 106, 96, 255), width=5)
    d.ellipse([63 * s, 32 * s, 76 * s, 44 * s], outline=(178, 40, 34, 255), width=7)
    a = np.asarray(im).astype(np.float32) / 255
    a[..., :3] *= (0.86 + 0.2 * noise(w * s, h * s, 26, 16, 71))[..., None]
    sheet.paste(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "RGBA").resize((w, h), Image.LANCZOS), (0, h))
    return sheet


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--sheet")
    args = parser.parse_args()
    spec = json.loads((HERE / "sheets.json").read_text(encoding="utf-8"))
    cells = []
    for group in spec["groups"]:
        source = Image.open(HERE / group["image"])
        for cut in group["cuts"]:
            if group["kind"] == "light":
                image = cut_light(source, cut, group.get("cover", 0.5))
            elif group["kind"] == "matter":
                image = cut_matter(source, cut, group.get("gain", 1.6))
            else:
                image = cut_scar(source, cut)
            x0, y0, x1, y1 = cut["box"]
            anchor = cut.get("anchor", [(x0 + x1) / 2, (y0 + y1) / 2])
            anchor = ((anchor[0] - x0) / (x1 - x0), (anchor[1] - y0) / (y1 - y0))
            scale = group.get("scale", 1.0)
            if scale != 1.0:
                image = shrink(image, (max(1, round(image.width * scale)), max(1, round(image.height * scale))))
            cells.append((cut.get("name", group["name"]), image, anchor))
    cells += [("brass", casing("brass"), (0.5, 0.5)), ("hull", casing("hull"), (0.5, 0.5))]
    cells += [(name, *burst(name, 100 * (i + 1) + k)) for i, (name, look) in enumerate(BURSTS.items()) for k in range(look["count"])]
    cells += [("cut", slit(i), (0.5, 0.5)) for i in range(3)]
    clouds = spec["clouds"]
    source = Image.open(HERE / clouds["image"])
    lumps = [cut_cloud(source, cut, clouds["scale"]) for cut in clouds["cuts"]]
    cells += [("puff", puff(700 + i * 10), (0.5, 0.5)) for i in range(4)]
    cells += [("blast_smoke", smoke, (0.5, 0.5)) for smoke, _ in lumps] + [("blast_fire", fire, (0.5, 0.5)) for _, fire in lumps]
    cells += [(name + "_cold", cold(image), anchor) for name, image, anchor in cells if name == "blast_fire"]
    cells += [("wake", ion_wake(), (0.5, 0.5))]
    cells += [("chip", chip(i), (0.5, 0.5)) for i in range(4)]
    cells += [("rupture", rupture(i), (0.5, 0.5)) for i in range(4)]
    cells = [cell for cell in cells if cell[0] != "scar_concrete"] + painted_scars()
    atlas, table = pack(cells)
    target = ROOT / "art/vfx/gunfire"
    target.mkdir(parents=True, exist_ok=True)
    atlas.save(target / "gunfire_atlas.png", optimize=True)
    (target / "gunfire_atlas.json").write_text(json.dumps({"size": list(atlas.size), "cells": table}, indent=1) + "\n", encoding="utf-8", newline="\n")
    tracers = tracer_rows()
    tracers.paste(solid_rounds(), (384, 0))
    tracers.paste(soft_rounds(), (384, 128))
    hard = hard_rounds()
    sheet = Image.new("RGBA", (tracers.width, tracers.height + 64 * (len(HARD_ROUNDS) + 1)), (255, 255, 255, 0))
    sheet.paste(tracers, (0, 0))
    sheet.paste(hard, (0, tracers.height))
    sheet.paste(shell_flames(), (0, sheet.height - 64))
    tracers = sheet
    tracers.save(ROOT / "art/projectiles/tracers.png", optimize=True)
    print(atlas.size, {name: len(items) for name, items in table.items()})
    if args.sheet:
        view = Image.new("RGB", (atlas.width, atlas.height + tracers.height), (46, 50, 58))
        view.paste(atlas.convert("RGB"), (0, 0), atlas.getchannel("A").point(lambda v: 255 if v > 3 else 0))
        view.paste(tracers, (0, atlas.height), tracers)
        view.save(args.sheet)


if __name__ == "__main__":
    main()
