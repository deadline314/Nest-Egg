"""Draw the fishery co-op's old painted sign on the blind wall behind the fish cart in chapter one's street (BG-114):
one flat fish over three waves in a ring, faded and streaked by rain. One colour, low contrast, no lettering.

Usage: python tools/assets/harbour_mural.py [--out <png>]     (deterministic)
"""
from __future__ import annotations

import argparse
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "art" / "environment" / "scene_props" / "harbor_street" / "harbor_street__fish_mural.png"
SIZE = 448  # 4x of 112 logical pixels
SUPER = 4
PAINT = (196, 204, 214)
STRENGTH = 0.27


def shape() -> np.ndarray:
    n = SIZE * SUPER
    mask = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(mask)

    def p(x, y):
        return (x * n, y * n)

    d.ellipse([*p(0.03, 0.03), *p(0.97, 0.97)], fill=255)
    d.ellipse([*p(0.065, 0.065), *p(0.935, 0.935)], fill=0)
    # fish, facing left: a lens for the body, a forked tail, two fins
    top = [(0.17 + 0.5 * t, 0.43 - 0.145 * math.sin(math.pi * t ** 0.8)) for t in np.linspace(0, 1, 60)]
    low = [(0.17 + 0.5 * t, 0.43 + 0.135 * math.sin(math.pi * t ** 0.8)) for t in np.linspace(1, 0, 60)]
    d.polygon([p(*q) for q in top + low], fill=255)
    d.polygon([p(*q) for q in [(0.63, 0.43), (0.83, 0.28), (0.775, 0.43), (0.83, 0.58)]], fill=255)
    d.polygon([p(*q) for q in [(0.36, 0.30), (0.45, 0.215), (0.56, 0.235), (0.55, 0.335)]], fill=255)
    d.polygon([p(*q) for q in [(0.42, 0.55), (0.50, 0.625), (0.555, 0.61), (0.53, 0.53)]], fill=255)
    # cut-outs: eye, gill, belly line, scales
    d.ellipse([*p(0.235, 0.375), *p(0.27, 0.41)], fill=0)
    d.arc([*p(0.17, 0.30), *p(0.35, 0.56)], -62, 62, fill=0, width=int(0.011 * n))
    for x in (0.42, 0.50, 0.58):
        d.arc([*p(x - 0.1, 0.36), *p(x, 0.50)], -55, 55, fill=0, width=int(0.009 * n))
    for i, y in enumerate((0.70, 0.765, 0.83)):  # waves, shorter towards the bottom of the ring
        half = (0.335, 0.285, 0.2)[i]
        line = [p(x, y + 0.014 * math.sin((x - 0.5) * 2 * math.pi / 0.135)) for x in np.linspace(0.5 - half, 0.5 + half, 160)]
        d.line(line, fill=255, width=int(0.021 * n), joint="curve")
    return np.asarray(mask.resize((SIZE, SIZE), Image.LANCZOS), np.float32) / 255.0


def noise(rng, cells_x: int, cells_y: int) -> np.ndarray:
    grid = Image.fromarray((rng.random((cells_y, cells_x)) * 255).astype(np.uint8))
    return np.asarray(grid.resize((SIZE, SIZE), Image.BICUBIC), np.float32) / 255.0


def worn() -> np.ndarray:
    """How much paint is left, 0 to 1: big faded patches, small flakes and vertical rain streaks."""
    rng = np.random.default_rng(7)
    patches = 0.65 * noise(rng, 6, 6) + 0.35 * noise(rng, 18, 18)
    flakes = 0.6 * noise(rng, 70, 70) + 0.4 * noise(rng, 150, 150)
    streaks = noise(rng, 90, 5)
    keep = np.clip((flakes + 0.75 * patches - 0.5) * 5.0, 0, 1)
    fade = np.linspace(1.0, 0.62, SIZE)[:, None]
    return keep * (0.55 + 0.45 * patches) * (0.7 + 0.3 * streaks) * fade


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", type=Path, default=OUT)
    out = ap.parse_args().out
    alpha = Image.fromarray((shape() * worn() * STRENGTH * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7))
    image = Image.new("RGBA", (SIZE, SIZE), (*PAINT, 255))
    image.putalpha(alpha)
    out.parent.mkdir(parents=True, exist_ok=True)
    image.save(out)
    Image.new("RGBA", image.size, (128, 128, 255, 255)).save(out.with_name(out.stem + "_n.png"))  # flat: paint on a wall
    print(f"ok  {out.name} {SIZE}x{SIZE}")


if __name__ == "__main__":
    main()
