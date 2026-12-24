#!/usr/bin/env python3
"""The drawings for the Atropos fight -> game pictures (NE-609).

    python tools/assets/place_atropos_art.py

Sources: assets_src/generated/atropos/ (much larger than needed). The cut shelf goes through place_drawn_props.py like every other prop.
"""
from __future__ import annotations

import numpy as np
from PIL import Image

from build_props import ROOT

SRC = ROOT / "assets_src/generated/atropos"
OUT = ROOT / "art/bosses/atropos"
ICONS = ROOT / "art/items/icons"
# source name: (game name, size in texture pixels). What she wears has 10 pixels per world pixel, the stacks have 8.
SIZES = {
    "atropos_ruler": ("ruler", (250, 30)),
    "atropos_ruler_broken": ("ruler_broken", (250, 30)),
    "atropos_visor": ("visor", (80, 40)),
    "atropos_visor_broken": ("visor_broken", (80, 40)),
    "goods_a": ("goods_a", (352, 272)),
    "goods_b": ("goods_b", (496, 208)),
}
# The nail: rows of the drawing. The rod slides into the collar, and a piece of plain rod is repeated so that it reaches as high as the wire.
COLLAR = 684
PLAIN_ROD = (540, 652)
# The floor is seen almost from the side: 114 x 1.6 world pixels, so that a sole is as long as Rin's boot. Darker than drawn, or it is lost.
FLOOR_VIEW = (1824, 26)
PRESSED = 1.6


def shrink(picture: Image.Image, size: tuple[int, int]) -> Image.Image:
    """Premultiplied, so that the colour under transparent pixels does not bleed into the edge."""
    a = np.asarray(picture.convert("RGBA")).astype(np.float32) / 255.0
    pre = np.dstack([a[..., :3] * a[..., 3:], a[..., 3]])
    small = np.dstack([np.asarray(Image.fromarray(pre[..., c]).resize(size, Image.LANCZOS)) for c in range(4)])
    alpha = np.clip(small[..., 3:], 0.0, 1.0)
    out = np.dstack([np.clip(small[..., :3] / np.maximum(alpha, 1e-3), 0.0, 1.0), alpha])
    return Image.fromarray((out * 255.0 + 0.5).astype(np.uint8), "RGBA")


def nail() -> Image.Image:
    a = np.asarray(Image.open(SRC / "atropos_nail.png").convert("RGBA"))
    a = np.vstack([a[:PLAIN_ROD[1]], a[PLAIN_ROD[0]:PLAIN_ROD[1]], a[PLAIN_ROD[1]:]])
    return shrink(Image.fromarray(a, "RGBA"), (a.shape[1] // 2, a.shape[0] // 2))


def footprints() -> Image.Image:
    a = np.asarray(Image.open(SRC / "footprints_return.png").convert("RGBA")).astype(np.float32)
    a[..., 3] = np.clip(a[..., 3] * PRESSED, 0, 255)
    picture = Image.fromarray(a.astype(np.uint8), "RGBA")
    return shrink(picture.crop(picture.getbbox()), FLOOR_VIEW)


if __name__ == "__main__":
    for source, (name, size) in SIZES.items():
        shrink(Image.open(SRC / f"{source}.png"), size).save(OUT / f"{name}.png")
    nail().save(OUT / "nail.png")
    footprints().save(ROOT / "assets_src/generated/drawn_props/abandoned_factory__footprints_return.png")
    for suffix in ("", "_hd"):
        Image.open(SRC / f"doc_recount{suffix}.png").save(ICONS / f"doc_recount{suffix}.png")
    print("rod rows:", (COLLAR + PLAIN_ROD[1] - PLAIN_ROD[0]) // 2)
