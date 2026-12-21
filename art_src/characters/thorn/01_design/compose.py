"""Build adopted_rgba.png: design_s25613 with two repaired areas (sleeve stain, porcelain shine) taken from its edit design_s25614.

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/thorn/01_design/compose.py

The edit's cloth is a few levels lighter than the original's and it lost the black contour of the insulators, so the sleeve patch is
shifted to the original cloth colour and the contour is inked again along the original silhouette. A few see-through pixels in one
disc are filled. Every pixel outside the mask stays byte-identical to s25613.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = Path(__file__).resolve().parent
SLEEVE = np.s_[205:362, 276:455]
INSULATORS = np.s_[104:297, 180:274]
INK = np.array([16, 11, 10])
INK_WIDTH = 2.6  # px, the contour width of the rest of the drawing
HOLE = 4  # px, see-through specks up to this size inside the insulators are filled
CLOTH = np.s_[345:352, 340:400]  # plain cloth just above the armband, below the stain

source = np.array(Image.open(HERE / "design_s25613.png").convert("RGBA"))
edit = np.array(Image.open(HERE / "design_s25614.png").convert("RGBA"))
assert source.shape == edit.shape, "the edit must keep the native canvas"
patch = edit[..., :3].astype(float)
mask = np.zeros(source.shape[:2], bool)

# Sleeve: only the stain and a rim around it.
stain = np.abs(source[SLEEVE][..., :3].astype(int) - edit[SLEEVE][..., :3]).max(axis=2) > 40
stain = ndimage.binary_fill_holes(ndimage.binary_opening(stain, iterations=2))
mask[SLEEVE] = ndimage.binary_dilation(stain, iterations=6)
patch[SLEEVE] += np.median(source[CLOTH][..., :3], axis=(0, 1)) - np.median(edit[CLOTH][..., :3], axis=(0, 1))

# Insulators: brown pixels of the edit plus their contour up to the original silhouette (not the blue tunic beside them).
colour = edit[INSULATORS][..., :3].astype(int)
brown = ndimage.binary_opening((colour[..., 0] > colour[..., 2] + 8) & (colour.max(axis=2) < 130), iterations=2)
alpha = source[..., 3].copy()
specks, count = ndimage.label(alpha[INSULATORS] <= 127)
small = [i for i in range(1, count + 1) if (specks == i).sum() <= HOLE]
filled = ndimage.binary_dilation(np.isin(specks, small), structure=np.ones((3, 3)), iterations=2) & (np.arange(specks.shape[1]) < 40)
alpha[INSULATORS] = np.where(filled & (ndimage.binary_closing(alpha[INSULATORS] > 127, iterations=3)), 255, alpha[INSULATORS])
inside = alpha[INSULATORS] > 0
depth = ndimage.distance_transform_edt(alpha[INSULATORS] > 127)
blue = source[INSULATORS][..., 2].astype(int) > source[INSULATORS][..., 0].astype(int) + 12
near = ndimage.binary_dilation(brown, iterations=7) & inside & ~(blue & (np.arange(blue.shape[1]) > 66))
nearest = ndimage.distance_transform_edt(~brown, return_distances=False, return_indices=True)
ink = np.clip(INK_WIDTH + 0.5 - depth, 0, 1)[..., None]
patch[INSULATORS] = colour[nearest[0], nearest[1]] * (1 - ink) + INK * ink
mask[INSULATORS] = near

result = source.copy()
result[mask, :3] = np.clip(np.round(patch[mask]), 0, 255).astype(np.uint8)
result[mask, 3] = alpha[mask]
assert (result[~mask] == source[~mask]).all()
Image.fromarray(result).save(HERE / "adopted_rgba.png")
print(f"adopted_rgba.png: {int(mask.sum())} px repaired, the rest s25613")
