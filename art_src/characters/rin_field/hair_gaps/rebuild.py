"""Reopen the gaps between the strands of Rin's ponytail: the cut filled them with a blur that reads as a pale bubble."""
from __future__ import annotations

from pathlib import Path
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

WORK = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(WORK.parents[2] / "tools/comfyui"))
from part_overlap import approved_pixels

PART, SOURCE_SHA256 = "hair_back_2", "eb23fb64c8d012469ef0e46050ec60253c3715eeac36846cc6668850560e6838"
MIN_GAP = 60  # px; smaller differences are only the soft outline
RIM = 3  # px around a gap, where the blur had eaten into the strands


def reopen(part: np.ndarray, portrait: np.ndarray) -> np.ndarray:
    labels, count = ndimage.label((part[..., 3] > 8) & (portrait[..., 3] < 128))
    sizes = ndimage.sum(labels > 0, labels, range(1, count + 1))
    gaps = np.isin(labels, 1 + np.flatnonzero(np.asarray(sizes) >= MIN_GAP))
    touched = ndimage.binary_dilation(gaps, iterations=RIM) & (part[..., 3] > 0)
    result = part.copy()
    result[touched] = portrait[touched]
    result[result[..., 3] == 0] = 0
    return result


def build(work: Path) -> None:
    portrait = np.asarray(Image.open(work / "base_rgba.png").convert("RGBA"))
    source = approved_pixels(work / f"07_refined/{PART}.png", SOURCE_SHA256)
    Image.fromarray(reopen(source, portrait)).save(work / f"overrides/refined/{PART}.png")


if __name__ == "__main__":
    build(WORK)
