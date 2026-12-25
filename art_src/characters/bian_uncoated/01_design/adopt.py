"""Take design_s55911.png as Bian without his coat: his rolled sleeve gets the shirt's grey back, and the head is the approved one.

    python art_src/characters/bian_uncoated/01_design/adopt.py      writes ../base_rgba.png

The reference edit carried the blue of the coat into the rolled-up shirt sleeve. The head differs from the approved picture only by the
noise of redrawing, so the approved pixels are put back: both outfits then wear the same face, texel for texel.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = Path(__file__).resolve().parent
coated = np.array(Image.open(HERE.parents[1] / "bian/base_rgba.png").convert("RGBA"))
image = np.array(Image.open(HERE / "design_s55911.png").convert("RGBA"))
rgb = image[..., :3].astype(float)
yy, xx = np.mgrid[:image.shape[0], :image.shape[1]]
roll = (rgb[..., 2] - rgb[..., 0] > 0) & (image[..., 3] > 40) & (yy > 415) & (yy < 540) & (xx > 340) & (xx < 500)
roll = ndimage.binary_closing(ndimage.binary_opening(roll, iterations=1), iterations=4)
rgb[roll] = rgb[roll].mean(-1, keepdims=True) * np.array([0.80, 0.79, 0.77])
image[..., :3] = rgb.round().astype(np.uint8)
print("sleeve pixels", roll.sum(), "head difference", np.abs(coated[:165, :, :3].astype(int) - image[:165, :, :3])[coated[:165, :, 3] > 250].mean())
image[:165] = coated[:165]
Image.fromarray(image).save(HERE.parent / "base_rgba.png")
