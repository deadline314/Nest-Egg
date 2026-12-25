"""Rin's back under the jacket (NE-701): the top had no back because the jacket always covered it, so with the jacket gone a piece
of her body was missing and the metal arm hung beside her.

back.png is the painted back at three times the size of torso.png on a plain backdrop, mask.png the area the painter was allowed to
touch. Writes torso.png, torso_n.png and torso_glow.png; run rin_worn_clothes/build.py afterwards for the battered copies.
Run from the repository root: python art_src/characters/rin_bare_back/build.py
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = Path("art_src/characters/rin_bare_back")
PARTS = Path("art/characters/rin/parts")
TIMES = 3
CORNER = (44, 12)  # upper left corner of torso.png on the painted sheet, in torso texels
BACKDROP_REACH = 42  # colour distance (sum of three channels) that still counts as the backdrop
SOCKET = (29, 164)  # the flat brown disc that stood in for the shoulder
SOCKET_RADIUS = 30
PIPING = (10, 225, 225)
HALO = 150
HALO_REACH = 8.0


def lighting(rgba: np.ndarray) -> np.ndarray:
    """The same relief as tools/art/normal_map_maker.gd."""
    alpha = rgba[..., 3] / 255.0
    luma = (rgba[..., :3] / 255.0) @ np.array([0.2126, 0.7152, 0.0722]) * alpha
    height = np.pad(ndimage.uniform_filter(alpha, 5, mode="nearest") * 3.0 + luma * 1.4, 1, mode="edge")
    dx, dy = height[1:-1, 2:] - height[1:-1, :-2], height[2:, 1:-1] - height[:-2, 1:-1]
    normal = np.stack([-dx, dy, np.full(dx.shape, 2.0)], 2)
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    return np.concatenate([(normal * 0.5 + 0.5) * 255, rgba[..., 3:]], 2)


def glowing(rgba: np.ndarray, painted: np.ndarray) -> np.ndarray:
    """The new pieces of the piping shine like the old ones: a bright middle and a soft edge."""
    old = np.asarray(Image.open(HERE / "before/torso_glow.png").convert("RGBA")).astype(float)
    red, green, blue = rgba[..., 0], rgba[..., 1], rgba[..., 2]
    piping = painted & (rgba[..., 3] > 100) & (green - red > 60) & (blue - red > 60)
    far, near = ndimage.distance_transform_edt(~piping, return_indices=True)
    middle = np.clip(ndimage.distance_transform_edt(piping) / 3.0, 0, 1)
    strength = np.where(piping, HALO + (255 - HALO) * middle, HALO * np.clip(1 - far / HALO_REACH, 0, 1)) * (rgba[..., 3] / 255.0)
    fresh = strength > old[..., 3]
    out = old.copy()
    out[fresh, :3] = PIPING
    out[fresh, 3] = strength[fresh]
    return out


def main() -> None:
    old = np.asarray(Image.open(HERE / "before/torso.png").convert("RGBA")).astype(float)
    old_light = np.asarray(Image.open(HERE / "before/torso_n.png").convert("RGBA")).astype(float)
    height, width = old.shape[:2]
    box = [CORNER[0] * TIMES, CORNER[1] * TIMES, (CORNER[0] + width) * TIMES, (CORNER[1] + height) * TIMES]
    sheet = np.asarray(Image.open(HERE / "back.png").convert("RGB")).astype(float)
    touched = np.asarray(Image.open(HERE / "mask.png").convert("L")) > 127
    plain = np.median(sheet[:60, :60].reshape(-1, 3), 0)
    empty, _ = ndimage.label(np.abs(sheet - plain).sum(2) < BACKDROP_REACH)
    body = ndimage.binary_fill_holes(empty != empty[5, 5])
    body = ndimage.binary_opening(body, iterations=2)
    # colour of the outline runs outwards before the picture is made smaller, so no backdrop gets into the rim
    near = ndimage.distance_transform_edt(~ndimage.binary_erosion(body, iterations=2), return_distances=False, return_indices=True)
    colour = sheet[near[0], near[1]]

    def small(picture: np.ndarray) -> np.ndarray:
        return np.asarray(Image.fromarray(picture.astype(np.uint8)).crop(box).resize((width, height), Image.BOX)).astype(float)

    share = small(ndimage.binary_dilation(touched, iterations=TIMES) * 255.0)[..., None] / 255.0
    ys, xs = np.mgrid[0:height, 0:width]
    disc = np.hypot(xs - SOCKET[0], ys - SOCKET[1]) < SOCKET_RADIUS
    share[disc & (xs < 40)] = 1.0
    alpha = small(body * 255.0)[..., None]
    new = old.copy()
    # inside the painted area the outline is the painted one; along its rim whichever of the two covers more, so no slit stays open
    new[..., 3:] = np.where(share >= 0.999, alpha, np.where(share > 0, np.maximum(old[..., 3:], alpha), old[..., 3:]))
    kept = (1 - share) * old[..., 3:] / 255.0
    new[..., :3] = np.where(share > 0, old[..., :3] * kept + small(colour) * (1 - kept), old[..., :3])
    light = lighting(new)
    mixed = old_light * kept + light * (1 - kept)
    mixed[share[..., 0] == 0] = old_light[share[..., 0] == 0]
    mixed[..., 3] = new[..., 3]
    for name, picture in (("torso", new), ("torso_n", mixed), ("torso_glow", glowing(new, share[..., 0] > 0))):
        Image.fromarray(picture.round().clip(0, 255).astype(np.uint8)).save(PARTS / f"{name}.png", optimize=True)


if __name__ == "__main__":
    main()
