"""Every picture of the dagger outside her hand comes from the one painting (NE-653): the two bag icons, the loadout page, the one lying on the ground and its glow.

    python art_src/weapons/melee_dagger/build.py
"""
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
ITEMS = HERE.parents[2] / "art/items"
BLADE = Image.open(HERE / "dagger.png").convert("RGBA")


def lifted(picture: Image.Image) -> Image.Image:
    """The grip is black and so are the bag and the street at night: raise the dark half, leave the steel alone."""
    curve = [round(255 * (v / 255) ** 0.62) for v in range(256)]
    alpha = picture.getchannel("A")
    out = picture.convert("RGB").point(curve * 3).convert("RGBA")
    out.putalpha(alpha)
    return out


READABLE = lifted(BLADE)


def lit(picture: Image.Image) -> Image.Image:
    """Only the green groove."""
    out = picture.copy()
    out.putdata([(r, g, b, a if g > r + 40 and g > 90 else 0) for r, g, b, a in picture.get_flattened_data()])
    return out


def laid(size: int, span: int, tilt: float, picture: Image.Image) -> Image.Image:
    """Span pixels long, turned tilt degrees, in the middle of a square."""
    turned = picture.rotate(tilt, Image.Resampling.BICUBIC, expand=True)
    box = BLADE.rotate(tilt, Image.Resampling.BICUBIC, expand=True).getbbox()
    turned = turned.crop(box)
    small = turned.resize((span, round(turned.height * span / turned.width)), Image.Resampling.LANCZOS)
    out = Image.new("RGBA", (size, size))
    out.alpha_composite(small, ((size - small.width) // 2, (size - small.height) // 2))
    return out


def main() -> None:
    laid(384, 340, 24, READABLE).save(ITEMS / "icons/mono_dagger_hd.png")
    laid(128, 116, 24, READABLE).resize((32, 32), Image.Resampling.LANCZOS).save(ITEMS / "icons/mono_dagger.png")
    laid(96, 84, 24, READABLE).save(ITEMS / "world/melee_dagger.png")
    laid(96, 84, 24, lit(BLADE)).save(ITEMS / "world/melee_dagger_glow.png")
    menu = Image.new("RGBA", (1098, 274))
    long = BLADE.crop(BLADE.getbbox())
    long = long.resize((1090, round(long.height * 1090 / long.width)), Image.Resampling.LANCZOS)
    menu.alpha_composite(long, (4, (274 - long.height) // 2))
    menu.save(ITEMS / "menu/mono_dagger.png")


if __name__ == "__main__":
    main()
