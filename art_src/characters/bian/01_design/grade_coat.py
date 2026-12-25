"""Dye the coat of the approved picture the blue-grey of the coat that lies on the basement steps, and soak its hem.

    python art_src/characters/bian/01_design/grade_coat.py [mask.png]      reads design_s55901.png, writes ../base_rgba.png

Only colours change: every alpha value and everything that is not coat cloth (skin, hair, lining, buttons, shirt, trousers, boots) stays
byte for byte. The steps show the same coat after the fight, so the two have to look like one garment.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
STEPS = ROOT / "art/environment/scene_props/basement_door/basement_door__grey_coat_on_steps.png"
# The two pieces of cloth: near panel with collar and sleeve, and the far panel seen past the lining. Drawn along the ink lines.
NEAR = [(300, 160), (457, 160), (459, 169), (490, 192), (533, 243), (557, 297), (576, 345), (590, 385), (594, 420), (594, 700), (589, 1188),
        (560, 1190), (450, 1190), (372, 1174), (326, 1161), (300, 900)]
FAR = [(537, 205), (640, 205), (720, 1172), (658, 1158), (658, 700), (650, 633), (623, 400), (600, 335), (567, 257), (558, 247), (536, 224)]
HEM_SLACK = 9  # the hem wavers this much around the lower edge of the panels
SOAKED, DAMP = 0.58, 0.80  # how much light the wet cloth keeps
SOAK, REACH = 130, 260  # soaked through up to about here, damp up to about here, in pixels above the hem


def cloth(rgb: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    """Everything inside the two panels that is not skin, brass or the wine-red lining."""
    r, g, b = (rgb[..., i].astype(int) for i in range(3))
    lum = (r * 299 + g * 587 + b * 114) // 1000
    drawn = Image.new("1", rgb.shape[1::-1])
    for panel in (NEAR, FAR):
        ImageDraw.Draw(drawn).polygon(panel, fill=1)
    panels = np.array(drawn)
    below = np.zeros_like(panels)
    for step in range(1, HEM_SLACK + 1):
        below[step:] |= panels[:-step]
    below[:1100] = False
    warm = ndimage.binary_closing(ndimage.binary_opening((r - b >= 24) | (r - g >= 14)), iterations=3)
    return (panels | (below & (lum > 62))) & ~warm & (alpha > 0)


def wetness(shape: tuple, bottom: np.ndarray) -> np.ndarray:
    """1 at the hem, 0 at REACH, pulled up and down in narrow streaks the way cloth draws water along its folds."""
    noise = ndimage.gaussian_filter(np.random.default_rng(11).standard_normal(shape), (46, 3.2), mode="wrap")
    broad = ndimage.gaussian_filter(np.random.default_rng(5).standard_normal(shape), (30, 40), mode="wrap")
    height = bottom[None, :] - np.arange(shape[0])[:, None]
    return 1 - height / REACH + noise / noise.std() * 0.09 + broad / broad.std() * 0.07


def main() -> None:
    image = np.array(Image.open(HERE / "design_s55901.png").convert("RGBA"))
    rgb, alpha = image[..., :3], image[..., 3]
    coat = cloth(rgb, alpha)
    steps = np.array(Image.open(STEPS).convert("RGBA")).astype(float)
    flat = steps[(steps[..., 3] > 250) & (np.abs(steps[..., 0] - steps[..., 2]) < 40) & (steps[..., :3].mean(-1) > 70)][:, :3]
    want, have = np.median(flat, 0), np.median(rgb[coat & (alpha > 250) & (rgb.mean(-1) > 100)], 0)
    out = rgb.astype(float)
    out[coat] *= want / have
    bottom = np.where(coat.any(0), rgb.shape[0] - 1 - coat[::-1].argmax(0), 0)
    bottom = ndimage.gaussian_filter1d(ndimage.maximum_filter1d(bottom, 41).astype(float), 12)
    wet = wetness(coat.shape, bottom)
    for level, keep in ((0.12, DAMP), (1 - SOAK / REACH, SOAKED / DAMP)):
        share = np.clip((wet - level) * 40 + 0.5, 0, 1) * coat  # a hard edge, two pixels soft
        out *= 1 - (1 - np.array([keep * 0.97, keep, keep * 1.03])) * share[..., None]
    image[..., :3] = np.where(coat[..., None], out.clip(0, 255).round(), rgb).astype(np.uint8)
    Image.fromarray(image).save(HERE.parent / "base_rgba.png")
    print(f"coat {have.round()} -> {want.round()}, {coat.sum()} pixels; base_rgba.png written")
    if len(sys.argv) > 1:  # a picture of what counted as cloth, to look at
        Image.fromarray((coat * 255).astype(np.uint8)).save(sys.argv[1])


if __name__ == "__main__":
    main()
