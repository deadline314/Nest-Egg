"""Stitch the name into the brim close-up of Su's cap and draw the small cap she holds in the booth (NE-574).

The picture of the hands and the cap comes from assets_src/pipeline/ch6_hat.json (qwen_scenes.py) and has no lettering;
the one character is stitched on here so it stays readable and correct. The small cap uses the same brown and patch.

Usage: python tools/assets/build_ch6_hat_insert.py
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont, ImageOps

import texture_import

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets_src/generated/ch6_hat_brim.webp"
OUT = ROOT / "art/environment/scene_props/ch6_su_hat"
FONT = ROOT / "assets_src/fonts/NestEggSansTC-Regular.ttf"
NAME = "桐"
CENTER, TILT, SIZE = (640, 334), -8.0, 88      # 襯條的中間、斜度與字高（1280×720）
THREAD, THREAD_LIGHT, SHADE = (44, 58, 92), (92, 110, 150), (120, 108, 88)
CLOTH, CLOTH_DARK, INK, PATCH = (118, 86, 70), (48, 34, 28), (20, 14, 12), (150, 88, 48)


def _name_mask(size: tuple[int, int]) -> Image.Image:
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).text(CENTER, NAME, font=ImageFont.truetype(str(FONT), SIZE), fill=255, anchor="mm")
    return mask.rotate(TILT, resample=Image.BICUBIC, center=CENTER)


def brim() -> Image.Image:
    picture = Image.open(SOURCE).convert("RGB")
    mask = _name_mask(picture.size)
    # 一針一針：斜的亮暗線，針與針之間露一點布
    yy, xx = np.mgrid[0:picture.height, 0:picture.width]
    turn = (xx + yy * 0.7) % 7.0
    threads = np.where(turn[..., None] < 3.2, THREAD_LIGHT, THREAD).astype(np.uint8)
    gaps = Image.fromarray(np.where(turn > 6.1, 150, 255).astype(np.uint8))
    shadow = ImageChops.offset(mask, 2, 3).filter(ImageFilter.GaussianBlur(1.6)).point(lambda v: v * 3 // 5)
    picture.paste(SHADE, (0, 0), shadow)
    picture.paste(Image.fromarray(threads), (0, 0), ImageChops.multiply(mask, gaps))
    return picture


def cap() -> Image.Image:
    """側面的扁帽，帽舌朝左（畫的時候朝右，最後翻過來）；四倍大畫完再縮，邊緣才平順。"""
    k = 4
    img = Image.new("RGBA", (128 * k, 64 * k), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    s = lambda pts: [(x * k, y * k) for x, y in pts]  # noqa: E731
    crown = [(10, 44), (8, 32), (16, 20), (34, 11), (58, 9), (82, 15), (98, 27), (104, 38), (98, 46), (54, 49), (22, 49)]
    peak = [(74, 45), (98, 36), (116, 42), (122, 49), (108, 53), (84, 52)]
    d.polygon(s(peak), fill=CLOTH_DARK)
    d.line(s([*peak, peak[0]]), fill=INK, width=3 * k, joint="curve")
    d.polygon(s(crown), fill=CLOTH)
    d.polygon(s([(10, 44), (9, 36), (40, 40), (100, 38), (98, 46), (54, 49), (22, 49)]), fill=CLOTH_DARK)
    d.line(s([(58, 10), (62, 24), (60, 39)]), fill=INK, width=k)
    d.polygon(s([(74, 18), (88, 23), (84, 33), (71, 28)]), fill=PATCH)
    d.line(s([*crown, crown[0]]), fill=INK, width=3 * k, joint="curve")
    return ImageOps.mirror(img.resize((128, 64), Image.LANCZOS))


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, picture in (("brim", brim()), ("cap", cap())):
        path = OUT / f"ch6_su_hat__{name}.png"
        picture.save(path, optimize=True)
        print(path.relative_to(ROOT), picture.size, path.stat().st_size // 1024, "KB")
    return 0


if __name__ == "__main__":
    sys.exit(texture_import.finish_pipeline(main()))
