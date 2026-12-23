"""Cuts source.png into the pieces game/props/conveyor.gd puts together and paints the rubber that runs over them (NE-620). usage: python cut.py"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[2] / "art/props/conveyor"
sys.path.insert(0, str(HERE.parents[2] / "tools/assets"))
from depth_normals import depth_normal_map  # noqa: E402

PAD = 48  # sideways, so a piece that goes on in the next one gets no rounded edge there
TOP, BOTTOM = 226, 374  # from the upper edge of the belt to the underside of the beam
source = np.array(Image.open(HERE / "source.png").convert("RGBA"))
source[source[..., 3] <= 8] = 0


def piece(x0: int, x1: int, y0: int = TOP, y1: int = BOTTOM) -> np.ndarray:
    return source[y0:y1, x0:x1].copy()


def save(name: str, pixels: np.ndarray) -> None:
    Image.fromarray(pixels).save(OUT / f"{name}.png")


def wheel(name: str, cx: int, cy: int, r: int) -> None:
    """A round cut-out that can turn: two worn spokes make the turning visible, its even light stays with the picture below."""
    cut = Image.fromarray(piece(cx - r, cx + r + 1, cy - r, cy + r + 1))
    big = cut.resize((cut.width * 4, cut.height * 4), Image.LANCZOS)
    pen, m = ImageDraw.Draw(big), big.width / 2
    for a in (0.6, 2.7, 4.8):
        d = np.array([np.cos(a), np.sin(a)])
        pen.line([tuple(m + d * m * 0.42), tuple(m + d * m * 0.86)], (28, 26, 27, 255), max(4, r // 2))
    mask = Image.new("L", big.size, 0)
    ImageDraw.Draw(mask).ellipse([2, 2, big.width - 3, big.height - 3], fill=255)
    big.putalpha(mask)
    big.resize(cut.size, Image.LANCZOS).save(OUT / f"{name}.png")


def rubber() -> None:
    """One period of the belt seen a little from above: slanted ribs, two worn yellow stripes, scuffs. It repeats sideways."""
    w, h = 192, 26
    rng = np.random.default_rng(620)
    wide = Image.new("RGB", (w * 3, h), (43, 43, 47))
    pen = ImageDraw.Draw(wide)
    for x in range(-48, w * 3 + 48, 48):
        if x % w in (48, 96):
            pen.polygon([(x + 12, 2), (x + 30, 2), (x + 22, h - 5), (x + 4, h - 5)], (150, 112, 38))
        pen.line([(x + 4, 1), (x - 4, h - 4)], (84, 84, 90), 4)
        pen.line([(x + 8, 1), (x, h - 4)], (20, 20, 23), 3)
    pixels = np.array(wide.filter(ImageFilter.GaussianBlur(0.7))).astype(float)
    grain = rng.normal(0, 1, (h, w))
    worn = np.array(Image.fromarray((rng.random((h // 2, w // 4)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)) / 255
    grain, worn = np.tile(grain, 3), np.tile(worn, 3)
    yellow = (pixels[..., 0] - pixels[..., 2] > 40) & (worn > 0.62)
    pixels[yellow] = (47, 45, 44)
    pixels += (grain * 4 + (worn - 0.5) * 16)[..., None]
    pixels[:2] = (96, 97, 103)   # the far edge catches the light
    pixels[-5:] = (19, 19, 22)   # the near edge, in its own shadow
    pixels[-5] = (62, 62, 67)
    save("belt", np.dstack([np.clip(pixels[:, w:w * 2], 0, 255).astype(np.uint8), np.full((h, w), 255, np.uint8)]))


OUT.mkdir(parents=True, exist_ok=True)
save("tail", piece(14, 190))
span = np.concatenate([piece(722, 899), piece(1074, 1251)], axis=1)
save("span", span)
head = piece(1251, 1421)
head[:262 - TOP, 1386 - 1251:] = 0  # the motor's shaft
save("head", head)
motor = piece(1386, 1646, 164, 318)
motor[262 - 164:, :1421 - 1386] = 0  # the bracket of the beam
motor[134:152, 173:208, :3] = np.linspace((48, 48, 50), (37, 38, 39), 18)[:, None]  # scratches that looked like raised letters
save("motor", motor)
wheel("drum", 75, 264, 25)
wheel("roller", 810, 259, 16)
rubber()
for path in sorted(OUT.glob("*.png")):
    if not path.stem.endswith("_n"):
        wide = np.pad(np.array(Image.open(path).convert("RGBA"), np.float32) / 255, ((0, 0), (PAD, PAD), (0, 0)), mode="edge")
        lit = depth_normal_map(wide, "dome" if path.stem in ("drum", "roller") else "pillow")[:, PAD:-PAD, :3]
        Image.fromarray((lit * 255 + .5).astype(np.uint8)).save(path.with_name(f"{path.stem}_n.png"), optimize=True)
