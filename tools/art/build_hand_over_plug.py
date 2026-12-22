"""Draw the hand-over plug (NE-582): the bag icons, and the open tool tin it lies in on the street.

    python tools/art/build_hand_over_plug.py

Writes art/items/icons/plug_hand_over.png (32), _hd.png (384) and art/items/world/plug_hand_over.png, _glow.png (96, resting on y = 86). No writing on it.
"""
from pathlib import Path

from PIL import Image, ImageDraw

from build_credit_chips import FLOOR, INK, S, SIZE, outline

ART = Path(__file__).resolve().parents[2] / "art/items"
STEEL, DARK, EDGE = (72, 80, 92, 255), (38, 42, 50, 255), (158, 170, 184, 255)
GOLD, GOLD_DARK = (206, 170, 98, 255), (98, 70, 32, 255)
AMBER, PALE = (255, 158, 62, 255), (255, 228, 170, 255)


def plug(lit_only: bool = False) -> Image.Image:
    """The plug standing upright on a 384 canvas: grip on top, contacts at the bottom, three rounds in the window."""
    art = Image.new("RGBA", (384, 384))
    pen = ImageDraw.Draw(art)
    if not lit_only:
        for x in (120, 158, 196, 234):
            pen.rounded_rectangle((x, 286, x + 26, 348), 6, fill=GOLD, outline=INK, width=8)
            pen.line([(x + 9, 300), (x + 9, 336)], fill=PALE, width=4)
        pen.polygon([(92, 96), (128, 60), (292, 60), (292, 296), (92, 296)], fill=STEEL, outline=INK, width=12)
        pen.line([(108, 108), (108, 282)], fill=EDGE, width=7)
        pen.rectangle((92, 252, 292, 296), fill=DARK, outline=INK, width=10)
        pen.polygon([(140, 60), (152, 28), (250, 28), (262, 60)], fill=DARK, outline=INK, width=10)
        pen.line([(162, 44), (240, 44)], fill=EDGE, width=5)
        pen.rounded_rectangle((132, 92, 268, 236), 12, fill=(24, 22, 26, 255), outline=INK, width=8)
    for i, top in enumerate((150, 128, 106)):  # 一發比一發高：往上補進彈匣
        x = 146 + i * 40
        pen.polygon([(x, top + 26), (x + 14, top), (x + 28, top + 26), (x + 28, 222), (x, 222)], fill=PALE if i == 2 else AMBER)
        if not lit_only:
            pen.line([(x, 200), (x + 28, 200)], fill=GOLD_DARK, width=5)
    return art


def tin(lit_only: bool = False) -> Image.Image:
    art = Image.new("RGBA", (SIZE * S, SIZE * S))
    pen = ImageDraw.Draw(art)
    left, right, rim, floor = 8 * S, 88 * S, 56 * S, FLOOR * S
    if not lit_only:
        pen.polygon([(left + 3 * S, rim), (left + 8 * S, 26 * S), (right - 3 * S, 26 * S), (right, rim)], fill=(112, 44, 38, 255), outline=INK, width=2 * S)
        pen.polygon([(left + 9 * S, rim), (left + 13 * S, 31 * S), (right - 8 * S, 31 * S), (right - 6 * S, rim)], fill=(58, 26, 26, 255))
        pen.line([(60 * S, 60 * S), (76 * S, 34 * S)], fill=(150, 158, 168, 255), width=4 * S)  # 扳手柄
        pen.ellipse((70 * S, 27 * S, 82 * S, 39 * S), outline=(150, 158, 168, 255), width=3 * S)
    small = plug(lit_only).rotate(-10, Image.BICUBIC).resize((52 * S, 52 * S), Image.LANCZOS)
    art.alpha_composite(small, (14 * S, 14 * S))
    front = [(left, rim), (right, rim), (right - 2 * S, floor), (left + 2 * S, floor)]
    if lit_only:
        pen.polygon(front, fill=(0, 0, 0, 0))
        return art
    pen.polygon(front, fill=(164, 58, 46, 255), outline=INK, width=2 * S)
    pen.line([(left + 3 * S, rim + 3 * S), (right - 3 * S, rim + 3 * S)], fill=(222, 112, 92, 255), width=2 * S)
    pen.line([(left + 4 * S, 78 * S), (right - 4 * S, 78 * S)], fill=(118, 38, 34, 255), width=2 * S)
    for x in (22, 66):
        pen.rounded_rectangle((x * S, 53 * S, (x + 9) * S, 66 * S), S, fill=(140, 148, 158, 255), outline=INK, width=S)
    pen.polygon([(12 * S, 84 * S), (20 * S, 74 * S), (25 * S, 84 * S)], fill=(120, 74, 48, 255))  # 底角的鏽
    return art


if __name__ == "__main__":
    hd = plug()
    hd.save(ART / "icons/plug_hand_over_hd.png")
    hd.resize((32, 32), Image.LANCZOS).save(ART / "icons/plug_hand_over.png")
    outline(tin()).resize((SIZE, SIZE), Image.LANCZOS).save(ART / "world/plug_hand_over.png")
    tin(True).resize((SIZE, SIZE), Image.LANCZOS).save(ART / "world/plug_hand_over_glow.png")
