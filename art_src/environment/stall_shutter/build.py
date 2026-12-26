"""市集攤位的鐵捲門（NE-638 市集進場短片）：從攤位牆面自己的圖取出鐵門，再把遮雨棚與燈籠切成蓋在鐵門前面的一片。
python art_src/environment/stall_shutter/build.py  → art/environment/facades/stall_shutter.png、stall_front_{a,b,c}.png
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

FACADES = Path(__file__).resolve().parents[3] / "art/environment/facades"
# 菜攤那扇拉到一半的鐵門：上面沒有被東西擋住的一段（來源像素）。
SHUTTER = (125, 96, 440, 178)
ROWS = 4
# 比原圖亮一點：拉起來的時候要看得出一節一節在動。
BRIGHT = 1.45
LANTERN = 120
# 每種店的開口（來源像素）：左、上緣大約在哪裡、右、下緣。
SHOPS = {"a": ((0, 1), 72, 60, 452, 288), "b": ((2, 3), 50, 84, 446, 306), "c": ((4, 5), 40, 60, 452, 278)}


def shop(modules: tuple[int, int], kind: str = "") -> Image.Image:
    left, right = (Image.open(FACADES / f"street_stall_g{i}{kind}.png").convert("RGB") for i in modules)
    joined = Image.new("RGB", (left.width + right.width, left.height))
    joined.paste(left, (0, 0))
    joined.paste(right, (left.width, 0))
    return joined


def front(name: str) -> Image.Image:
    """遮雨棚、燈籠：從上緣往下連著的亮色與紅色部分，留在鐵門前面。"""
    modules, left, top, right, bottom = SHOPS[name]
    picture = shop(modules).crop((left, 0, right, bottom))
    pixels = np.asarray(picture).astype(int)
    bright, warm = pixels.max(2), pixels[..., 0] - pixels[..., 1]
    solid = (bright > 78) | (warm > 34)
    solid[: top - 14] = True
    solid[top + 62:] = False
    labels, count = ndimage.label(solid)
    sizes = ndimage.sum(solid, labels, range(count + 1))
    awning = labels[2, picture.width // 2]
    lanterns = [i for i in range(1, count + 1) if sizes[i] > LANTERN and warm[labels == i].mean() > 34]
    keep = ndimage.binary_opening(ndimage.binary_fill_holes(np.isin(labels, [awning, *lanterns])), iterations=1)
    keep = ndimage.binary_closing(np.pad(keep, 4, mode="edge"), np.ones((7, 7)))[4:-4, 4:-4]
    alpha = Image.fromarray((ndimage.gaussian_filter(keep.astype(float), 0.6) * 255).astype("uint8"))
    picture.putalpha(alpha)
    return picture.crop((0, 0, picture.width, top + 64))


def main() -> None:
    plain = np.asarray(shop((0, 1)).crop(SHUTTER)).astype(float)
    rows = plain.mean((1, 2))
    even = plain * (rows.mean() / ndimage.uniform_filter1d(rows, 21, mode="nearest"))[:, None, None]  # 上暗下亮的漸層拿掉，接起來才沒有橫帶
    slats = Image.fromarray(np.clip(even * BRIGHT, 0, 255).astype("uint8"))
    for part, suffix in ((slats, ""), (shop((0, 1), "_n").crop(SHUTTER), "_n")):
        tall = Image.new("RGB", (part.width, part.height * ROWS))
        for i in range(ROWS):
            tall.paste(part, (0, i * part.height))
        tall.save(FACADES / f"stall_shutter{suffix}.png")
    for name, (modules, left, _top, _right, _bottom) in SHOPS.items():
        picture = front(name)
        picture.save(FACADES / f"stall_front_{name}.png")
        shop(modules, "_n").crop((left, 0, left + picture.width, picture.height)).save(FACADES / f"stall_front_{name}_n.png")


if __name__ == "__main__":
    main()
