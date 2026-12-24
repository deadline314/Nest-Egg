"""Five kinds of loose paper for Yong's ledger (NE-651): front on the first row, back on the second.
Writing is smeared strokes, never letters. Light and folds come from the shader, so the sheets are painted flat.

    python art_src/vfx/paper/build.py            writes art/projectiles/paper_sheets.png
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "art/projectiles/paper_sheets.png"
W, H, S = 128, 88, 4  # one cell, painted four times larger
INK, RED = (74, 62, 52), (142, 34, 28)


def noise(w, h, cell, seed):
    rng = np.random.default_rng(seed)
    small = rng.random((h // cell + 2, w // cell + 2)).astype(np.float32)
    big = Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    return np.asarray(big).astype(np.float32) / 255 - 0.5


def ragged(points, seed, amount=1.0, step=5):
    """The outline of a sheet with worn edges."""
    rng = np.random.default_rng(seed)
    out = []
    for (x0, y0), (x1, y1) in zip(points, points[1:] + points[:1]):
        n = max(1, int(np.hypot(x1 - x0, y1 - y0) / step))
        for i in range(n):
            t = i / n
            out.append((x0 + (x1 - x0) * t + rng.normal(0, amount * 0.45), y0 + (y1 - y0) * t + rng.normal(0, amount * 0.45)))
    return [(x * S, y * S) for x, y in out]


def smear(draw, x0, x1, y, seed, color=INK, width=1.5):
    """A line of writing nobody can read: strokes of uneven length dragged sideways."""
    rng = np.random.default_rng(seed)
    x = x0
    while x < x1 - 3:
        run = min(rng.uniform(5, 17), x1 - x)
        a = int(rng.uniform(90, 190))
        draw.line([(x * S, (y + rng.normal(0, 0.25)) * S), ((x + run) * S, (y + rng.normal(0, 0.35)) * S)], fill=color + (a,), width=int(width * S * rng.uniform(0.6, 1.1)))
        x += run + rng.uniform(2, 5)


def sheet(kind, back):
    base = [(203, 187, 148), (208, 200, 178), (190, 168, 122), (198, 180, 138), (204, 190, 154)][kind]
    box = (5, 5, W - 5, H - 5)
    if kind == 1:
        box = (4, 18, W - 4, H - 18)  # a till receipt: long and narrow
    x0, y0, x1, y1 = box
    outline = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    if kind == 3:
        outline = [(x0, y0), (x1 - 30, y0), (x1 - 25, y0 + 9), (x1 - 13, y0 + 14), (x1 - 9, y0 + 25), (x1, y0 + 30), (x1, y1), (x0, y1)]
    if kind == 1:
        teeth = [(x1 - (i % 2) * 3, y0 + (y1 - y0) * i / 12) for i in range(13)]
        outline = [(x0, y0)] + teeth + [(x0, y1)]
    shape = ragged(outline, 20 + kind, 0.35 if kind == 1 else 1.0)
    mask = Image.new("L", (W * S, H * S))
    ImageDraw.Draw(mask).polygon(shape, fill=255)
    ink = Image.new("RGBA", (W * S, H * S))
    d = ImageDraw.Draw(ink)
    if not back:
        if kind in (0, 3):  # a ledger page: ruled rows, two red columns
            for i in range(9):
                y = y0 + 12 + i * 7.6
                d.line([(x0 * S, y * S), (x1 * S, y * S)], fill=(104, 112, 116, 70), width=2)
                smear(d, x0 + 8, x0 + 50 - (i * 7) % 15, y - 2.6, 100 * kind + i)
                if i % 4 != 2:
                    smear(d, x1 - 38, x1 - 22 + (i * 5) % 9, y - 2.6, 100 * kind + 40 + i)
            for x in (x0 + 64, x1 - 44):
                d.line([(x * S, (y0 + 4) * S), (x * S, (y1 - 3) * S)], fill=RED + (120,), width=4)
        elif kind == 1:
            for i in range(5):
                smear(d, x0 + 6, x0 + 58 - (i * 11) % 20, y0 + 8 + i * 9, 300 + i, width=1.9)
                smear(d, x1 - 34, x1 - 12, y0 + 8 + i * 9, 340 + i, width=1.9)
        elif kind == 2:
            for i in range(4):
                smear(d, x0 + 12, x1 - 16 - (i * 17) % 34, y0 + 17 + i * 13, 500 + i, width=2.6)
        else:
            for i in range(5):
                smear(d, x0 + 10, x1 - 14 - (i * 13) % 28, y0 + 13 + i * 9, 700 + i, width=1.8)
            # the red stamp: a square double frame with two smeared rows, no letters
            stamp = Image.new("RGBA", ink.size)
            sd = ImageDraw.Draw(stamp)
            cx, cy = (x1 - 34) * S, (y1 - 27) * S
            sd.rectangle([cx - 21 * S, cy - 15 * S, cx + 21 * S, cy + 15 * S], outline=RED + (235,), width=int(3.4 * S))
            sd.rectangle([cx - 15 * S, cy - 9 * S, cx + 15 * S, cy + 9 * S], outline=RED + (200,), width=int(1.4 * S))
            for y, dashes in ((-4.6, ((-11, -5), (-3, 0), (2, 8))), (-0.6, ((-11, -8), (-6, 2), (4, 11))), (3.4, ((-11, -3), (-1, 5)))):
                for a, b in dashes:
                    sd.rectangle([cx + a * S, cy + y * S, cx + b * S, cy + (y + 1.9) * S], fill=RED + (205,))
            wear = np.asarray(stamp).copy()
            wear[..., 3] = (wear[..., 3] * np.clip(1.15 + noise(W * S, H * S, 60, 77) * 1.6, 0, 1)).astype(np.uint8)
            ink.alpha_composite(Image.fromarray(wear, "RGBA").rotate(14, center=(cx, cy)))
    ink = ink.filter(ImageFilter.GaussianBlur(1.6))
    rgb = np.ones((H * S, W * S, 3), np.float32) * np.array(base, np.float32) / 255 * (0.9 if back else 1.0)
    rgb *= (1 + noise(W * S, H * S, 46, 5 + kind + 9 * back) * 0.2 + noise(W * S, H * S, 7, 50 + kind) * 0.07)[..., None]
    near = np.asarray(mask.filter(ImageFilter.GaussianBlur(5 * S))).astype(np.float32) / 255
    rgb *= (0.7 + 0.3 * np.clip((near - 0.45) * 2.4, 0, 1))[..., None]  # dirty, handled edges
    yy, xx = np.mgrid[0:H * S, 0:W * S] / S
    creases = {2: [(1, W * 0.35), (1, W * 0.67), (0, H * 0.5)], 0: [(1, W * 0.5)], 4: [(0, H * 0.52)]}.get(kind, [])
    for vertical, at in creases:
        off = (xx if vertical else yy) - at
        rgb *= (1 - 0.34 * np.exp(-(off / 0.9) ** 2) + 0.12 * np.exp(-((off - 2.0) / 1.2) ** 2))[..., None]
    if kind == 2:  # each folded panel catches a slightly different light
        rgb *= np.where((xx > W * 0.35) & (xx < W * 0.67), 0.9, 1.0)[..., None]
    a = np.asarray(ink).astype(np.float32) / 255
    rgb = rgb * (1 - a[..., 3:] * 0.85) + a[..., :3] * a[..., 3:] * 0.85
    full = Image.fromarray((np.dstack([np.clip(rgb, 0, 1), np.asarray(mask) / 255.0]) * 255).astype(np.uint8), "RGBA")
    d = ImageDraw.Draw(full)
    d.line(shape + shape[:1], fill=(58, 44, 32, 255), width=5)
    return full.resize((W, H), Image.LANCZOS)


def main():
    out = Image.new("RGBA", (W * 5, H * 2))
    for kind in range(5):
        out.paste(sheet(kind, False), (W * kind, 0))
        out.paste(sheet(kind, True), (W * kind, H))
    a = np.asarray(out).copy()  # colour under the transparent border, so filtering never picks up black
    empty = a[..., 3] == 0
    a[empty, :3] = (120, 104, 78)
    Image.fromarray(a, "RGBA").save(OUT, optimize=True)
    print(OUT, out.size)


if __name__ == "__main__":
    main()
