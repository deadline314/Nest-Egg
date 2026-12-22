"""Draw the money that lies on the ground (NE-578): sealed credit chips, one for a small sum and a strapped bundle for a large one.

    python tools/art/build_credit_chips.py

Credits only exist as numbers and as these chips; coins are old keepsakes in this world. No writing on them, only a seal and contacts.
Writes art/items/world/credits_small|credits_large.png and _glow.png (96 x 96, resting on y = 86).
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "art/items/world"
SIZE, S, FLOOR = 96, 4, 86
W, H = 66 * S, 44 * S
INK = (16, 15, 19, 255)


def card(lit_only: bool) -> Image.Image:
    """Flat chip, one corner cut off. lit_only keeps the parts that glow."""
    art = Image.new("RGBA", (W, H))
    pen = ImageDraw.Draw(art)
    cut = 13 * S
    body = [(5 * S, 0), (W - cut, 0), (W, cut), (W, H - 5 * S), (W - 5 * S, H), (5 * S, H), (0, H - 5 * S), (0, 5 * S)]
    window = [(23 * S, 8 * S), (W - 15 * S, 8 * S), (W - 7 * S, 16 * S), (W - 7 * S, H - 8 * S), (23 * S, H - 8 * S)]
    if not lit_only:
        pen.polygon(body, fill=(64, 70, 80, 255), outline=INK, width=3 * S)
        pen.line([(6 * S, 4 * S), (W - cut - S, 4 * S)], fill=(150, 160, 172, 255), width=2 * S)
        pen.rounded_rectangle((7 * S, 9 * S, 18 * S, H - 9 * S), 2 * S, fill=(196, 160, 92, 255), outline=INK, width=S)
        for i in range(1, 4):
            y = 9 * S + i * (H - 18 * S) // 4
            pen.line([(7 * S, y), (18 * S, y)], fill=(92, 66, 30, 255), width=S)
        pen.polygon(window, fill=(214, 112, 30, 255), outline=INK, width=2 * S)
        pen.polygon([(26 * S, 11 * S), (44 * S, 11 * S), (32 * S, H - 11 * S), (26 * S, H - 11 * S)], fill=(255, 176, 84, 255))
    ring = (39 * S, 14 * S, 55 * S, 30 * S)
    pen.arc(ring, 0, 360, fill=(255, 232, 178, 255), width=3 * S)
    pen.ellipse((45 * S, 20 * S, 49 * S, 24 * S), fill=(255, 232, 178, 255))
    if lit_only:
        pen.polygon(window, outline=(255, 150, 60, 150), width=2 * S)
    return art


def lay(art: Image.Image, canvas: Image.Image, at: tuple[int, int], angle: float, squash: float, thick: int) -> None:
    """Lean the chip back and give it a thick dark edge."""
    flat = art.rotate(angle, Image.BICUBIC, expand=True)
    flat = flat.resize((flat.width, round(flat.height * squash)), Image.LANCZOS)
    x, y = at[0] * S - flat.width // 2, at[1] * S - flat.height - thick * S
    side = Image.new("RGBA", flat.size, (34, 36, 43, 255))
    side.putalpha(flat.getchannel("A"))
    for i in range(thick * S, 0, -1):
        canvas.alpha_composite(side, (x, y + i))
    canvas.alpha_composite(flat, (x, y))


def outline(art: Image.Image) -> Image.Image:
    edge = Image.new("RGBA", art.size, INK)
    edge.putalpha(art.getchannel("A").filter(ImageFilter.MaxFilter(2 * S + 1)))
    edge.alpha_composite(art)
    return edge


def draw(name: str, chips: list, strap: bool) -> None:
    base = Image.new("RGBA", (SIZE * S, SIZE * S))
    glow = Image.new("RGBA", base.size)
    for i, (at, angle, squash, thick) in enumerate(chips):
        lay(card(False), base, at, angle, squash, thick)
        if i == len(chips) - 1:
            lay(card(True), glow, at, angle, squash, 0)
            glow = glow.transform(glow.size, Image.AFFINE, (1, 0, 0, 0, 1, thick * S))
    if strap:
        pen = ImageDraw.Draw(base)
        pen.polygon([(43 * S, 35 * S), (52 * S, 33 * S), (54 * S, 62 * S), (55 * S, 84 * S), (46 * S, 85 * S), (45 * S, 64 * S)], fill=(168, 44, 40, 255), outline=INK, width=S)
        pen.line([(45 * S, 38 * S), (48 * S, 82 * S)], fill=(222, 96, 78, 255), width=S)
    base = outline(base).resize((SIZE, SIZE), Image.LANCZOS)
    base.save(OUT / f"{name}.png")
    glow.resize((SIZE, SIZE), Image.LANCZOS).save(OUT / f"{name}_glow.png")


if __name__ == "__main__":
    draw("credits_small", [((48, FLOOR), 14, 0.86, 6)], False)
    draw("credits_large", [((47, FLOOR), 4, 0.72, 8), ((50, FLOOR - 14), 12, 0.72, 8), ((47, FLOOR - 27), 6, 0.72, 8)], True)
