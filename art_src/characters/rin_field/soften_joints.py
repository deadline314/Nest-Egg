"""Finish two of Rin's freshly cut parts so they do not show a straight cut next to a big portrait (NE-665).

Run once after art/characters/rin/parts was cut again:  python art_src/characters/rin_field/soften_joints.py
- The two halves of the ponytail fade into each other over the 25 px where they overlap.
- The neon trim on the hip only glows where the trim is painted, and fades in under the torso's own glow.
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

PARTS = Path(__file__).resolve().parents[3] / "art/characters/rin/parts"
OVERRIDES = Path(__file__).resolve().parent / "overrides"


def smooth(ramp: np.ndarray) -> np.ndarray:
    ramp = np.clip(ramp, 0.0, 1.0)
    return (ramp * ramp * (3.0 - 2.0 * ramp))[:, None]


def load(name: str) -> np.ndarray:
    return np.asarray(Image.open(PARTS / f"{name}.png").convert("RGBA")).astype(float)


def fade(name: str, ramp: np.ndarray) -> None:
    part = load(name)
    part[..., 3] *= smooth(ramp)
    Image.fromarray(part.round().astype(np.uint8)).save(PARTS / f"{name}.png", optimize=True)


def hip_glow() -> None:
    red, green, blue, alpha = np.moveaxis(load("pelvis"), 2, 0)
    trim = ((green > 150) & (blue > 150) & (red < 130) & (alpha > 128)).astype(np.uint8) * 255
    around = np.asarray(Image.fromarray(trim).filter(ImageFilter.GaussianBlur(4))) / 255.0 * 1.3
    old = load("pelvis_glow")
    glow = np.zeros_like(old)
    glow[..., :3] = np.median(old[old[..., 3] > 200][:, :3], axis=0)
    glow[..., 3] = 255.0 * np.clip(np.maximum(around, trim / 255.0), 0.0, 1.0) * smooth(np.arange(len(old)) / 24.0)
    for folder in (PARTS, OVERRIDES):
        Image.fromarray(glow.astype(np.uint8)).save(folder / "pelvis_glow.png", optimize=True)


if __name__ == "__main__":
    fade("hair_back_1", (288 - np.arange(289)) / 21.0)
    fade("hair_back_2", (np.arange(237) + 1) / 6.0)
    hip_glow()
