"""Turn the approved raw images into game textures for the morning-counter appraisal (NE-562).

    python art_src/minigames/appraisal/build.py [--check]

APPROVED names the raw file chosen for each texture (seed and prompt sit next to it in raw/*.json). Each texture is
trimmed to its alpha with a small margin, the faint haze around the outline is dropped, and it is written to
art/minigames/appraisal/<id>.png (portraits: art/portraits/<id>.png at 256x256, like every other dialogue portrait;
props that only show small on the counter are capped at their third field's longest side).
The scene around them is built here too, from numbers and from art already in the game (SCENE):
  counter.webp   the counter top seen from behind it: dark wood with grain, the brass edge, a felt pad with a stitched
                 border and its shadow, and the green desk lamp's light on the pad (screen pixels 0-640 x 214-360, at 2x)
  paper.webp     paper fibre for the pawn ticket and the ledger pages
  backdrop.webp  the pawnshop interior in the morning (art/environment/scenes/pawnshop_front_morning.webp), blurred
  lamp.png, bell.png  the green desk lamp and the brass bell cut from the shop's counter prop, so it reads as the same desk
--check verifies the outputs match what this script would write, without writing.
"""
import argparse
import hashlib
import io
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
APPROVED = {
    "watch": ("watch_6103.png", ROOT / "art/minigames/appraisal/watch.png", None),
    "camera": ("camera_6201.png", ROOT / "art/minigames/appraisal/camera.png", None),
    "ring": ("ring_6301.png", ROOT / "art/minigames/appraisal/ring.png", None),
    "young_customer": ("young_man_6401.png", ROOT / "art/portraits/young_customer.png", 256),
    "stamp": ("stamp_6501.png", ROOT / "art/minigames/appraisal/stamp.png", -256),
    "inkpad": ("inkpad_6601.png", ROOT / "art/minigames/appraisal/inkpad.png", -256),
}
OUT = ROOT / "art/minigames/appraisal"
COUNTER_PROP = ROOT / "art/environment/scene_props/pawnshop_front/pawnshop_front__counter_register.png"
MORNING = ROOT / "art/environment/scenes/pawnshop_front_morning.webp"
# Counter layout in screen pixels (640x360), shared with appraisal_screen.gd: COUNTER_TOP, MAT_*, LAMP_AT.
COUNTER_TOP = 214
MAT_TOP, MAT_BOTTOM, MAT_X = 232, 318, 200
MAT_FAR, MAT_NEAR = 236, 272          # pad width at its far and near edge
LAMP_AT = (34, 196)                    # where the lamp's shade hangs over the counter
SCALE = 2                              # counter.webp is drawn at twice the screen resolution
# Cut-outs from the counter prop: (left, top, right, bottom), and from which row down only the object's base stays.
CUTS = {"lamp": ((470, 0, 546, 94), 84, (474, 509)), "bell": ((410, 60, 440, 95), 84, (411, 439))}
MARGIN = 0.04
ALPHA_FLOOR = 0.04


def build(raw: Path, portrait_size: int | None) -> Image.Image:
    a = np.asarray(Image.open(raw).convert("RGBA")).astype(np.float32) / 255.0
    a[..., 3] = np.clip((a[..., 3] - ALPHA_FLOOR) / (1.0 - ALPHA_FLOOR), 0.0, 1.0)
    img = Image.fromarray((a * 255.0 + 0.5).astype(np.uint8), "RGBA")
    if portrait_size and portrait_size > 0:
        return img.resize((portrait_size, portrait_size), Image.LANCZOS)
    box = img.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    if box is None:
        raise ValueError(f"{raw}: fully transparent")
    pad = int(max(img.size) * MARGIN)
    box = (max(0, box[0] - pad), max(0, box[1] - pad), min(img.width, box[2] + pad), min(img.height, box[3] + pad))
    img = img.crop(box)
    if portrait_size and portrait_size < 0 and max(img.size) > -portrait_size:
        k = -portrait_size / max(img.size)
        img = img.resize((round(img.width * k), round(img.height * k)), Image.LANCZOS)
    return img


def _smooth_noise(rng, n: int, scale: float) -> np.ndarray:
    """1D value noise, smooth over `scale` samples."""
    knots = rng.standard_normal(int(n / scale) + 3)
    x = np.arange(n) / scale
    i = np.floor(x).astype(int)
    f = x - i
    f = f * f * (3 - 2 * f)
    return knots[i] * (1 - f) + knots[i + 1] * f


def _blur(a: np.ndarray, radius: float) -> np.ndarray:
    from PIL import ImageFilter
    img = Image.fromarray(np.clip(a * 255.0, 0, 255).astype(np.uint8), "L")
    return np.asarray(img.filter(ImageFilter.GaussianBlur(radius))).astype(np.float32) / 255.0


def _mat_mask(w: int, h: int, top: float) -> np.ndarray:
    """The felt pad: a rounded trapezoid in counter.webp pixels, anti-aliased."""
    from PIL import ImageDraw
    ss = 4
    img = Image.new("L", (w * ss, h * ss), 0)
    t0, t1 = (MAT_TOP - top) * SCALE, (MAT_BOTTOM - top) * SCALE
    cx = MAT_X * SCALE
    pts = []
    r = 12 * SCALE
    corners = [(cx - MAT_FAR, t0, -1, -1), (cx + MAT_FAR, t0, 1, -1), (cx + MAT_NEAR, t1, 1, 1), (cx - MAT_NEAR, t1, -1, 1)]
    order = [0, 1, 2, 3]
    for k in order:
        x, y, sx, sy = corners[k]
        start = {0: 180, 1: 270, 2: 0, 3: 90}[k]
        ox, oy = x - sx * r, y - sy * r
        for d in range(0, 91, 10):
            a = np.radians(start + d)
            pts.append(((ox + np.cos(a) * r) * ss, (oy + np.sin(a) * r) * ss))
    ImageDraw.Draw(img).polygon(pts, fill=255)
    img = img.resize((w, h), Image.LANCZOS)
    return np.asarray(img).astype(np.float32) / 255.0


def counter() -> Image.Image:
    rng = np.random.default_rng(562)
    w, h = 640 * SCALE, (360 - COUNTER_TOP) * SCALE
    y = (np.arange(h, dtype=np.float32)[:, None] / h)
    x = np.arange(w, dtype=np.float32)[None, :]
    # Wood: boards run left to right; rows bunch up toward the far edge (perspective). The grain is long streaks of
    # noise in board space (stretched along the board), each board a slightly different tone, thin dark seams between.
    rows = 900
    row = np.clip((y[:, 0] * (0.45 + 0.55 * y[:, 0])) * rows, 0, rows - 1).astype(int)
    def streaks(n_rows: int, n_cols: int, amp: float) -> np.ndarray:
        f = (rng.random((n_rows, n_cols)) * 255).astype(np.uint8)
        return np.asarray(Image.fromarray(f).resize((w, rows), Image.BICUBIC)).astype(np.float32) / 255.0 * amp
    board_space = streaks(rows // 3, 24, 1.0) * 0.55 + streaks(rows // 2, 70, 1.0) * 0.30 + streaks(rows, 200, 1.0) * 0.15
    board_h = 64
    board = (np.arange(rows) // board_h)
    board_tone = rng.uniform(-0.08, 0.08, board.max() + 1)[board][:, None]
    lines = np.clip((board_space - 0.62) * 6.0, 0, 1) * 0.35
    field = np.clip(board_space - lines + board_tone, 0, 1)
    seam_rows = (np.arange(rows) % board_h) < 2
    tone = field[row]
    dark, light = np.array([40, 19, 13], np.float32), np.array([104, 56, 36], np.float32)
    rgb = dark + (light - dark) * tone[..., None]
    rgb[seam_rows[row]] *= 0.5
    # Felt pad with its shadow, darker rim and a stitched border.
    mask = _mat_mask(w, h, COUNTER_TOP)
    shadow = np.roll(np.roll(_blur(mask, 9 * SCALE), 5 * SCALE, axis=0), 3 * SCALE, axis=1)
    rgb *= (1.0 - 0.55 * shadow)[..., None]
    fibre = _blur(rng.random((h, w)).astype(np.float32), 0.7) - 0.5
    felt = np.array([30, 64, 56], np.float32) * (1.0 + 0.35 * fibre)[..., None]
    inner = _blur((mask > 0.5).astype(np.float32), 6 * SCALE)
    felt *= (0.72 + 0.28 * np.clip((inner - 0.5) * 2.0, 0, 1))[..., None]
    rgb = rgb * (1 - mask[..., None]) + felt * mask[..., None]
    ring = np.clip(_blur((mask > 0.5).astype(np.float32), 5 * SCALE) * 1.0, 0, 1)
    stitch_band = (np.abs(ring - 0.62) < 0.035) & (mask > 0.9)
    yy = np.arange(h)[:, None]
    dash = ((x + yy) // (4 * SCALE)) % 2 == 0
    rgb[stitch_band & dash] = rgb[stitch_band & dash] * 0.4 + np.array([150, 170, 150], np.float32) * 0.6
    # Brass edge on the far side, and the step down into its shadow.
    for r in range(8):
        k = r / 7.0
        brass = np.array([188, 142, 66], np.float32) * (1.0 - 0.45 * k) + (np.array([255, 222, 150], np.float32) * 0.5 if r == 1 else 0)
        rgb[r] = brass * (0.92 + 0.16 * np.sin(x[0] * 0.011))[:, None]
    for r in range(8, 18):
        rgb[r] *= 0.45 + 0.55 * (r - 8) / 10.0
    # Light: the green-shaded desk lamp at the back left pools warm light on the pad; the near edge falls off.
    lx, ly = LAMP_AT[0] * SCALE + 60 * SCALE, (LAMP_AT[1] - COUNTER_TOP) * SCALE + 70 * SCALE
    d2 = ((x - lx) / (260.0 * SCALE)) ** 2 + ((np.arange(h)[:, None] - ly) / (120.0 * SCALE)) ** 2
    pool = np.exp(-d2 * 1.3)
    rgb = rgb * (0.55 + 1.0 * pool)[..., None] + np.array([90, 62, 28], np.float32) * (pool * 0.6)[..., None]
    rgb *= (1.0 - 0.35 * y ** 1.5)[..., None]
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB")


def paper() -> Image.Image:
    rng = np.random.default_rng(1562)
    n = 512
    fibre = _blur(rng.random((n, n)).astype(np.float32), 0.6) - 0.5
    cloud = _blur(rng.random((n, n)).astype(np.float32), 28) - 0.5
    streak = np.asarray(Image.fromarray(((rng.random((n, n // 8)) * 255).astype(np.uint8))).resize((n, n), Image.BILINEAR)).astype(np.float32) / 255.0 - 0.5
    v = 1.0 + 0.10 * fibre + 0.9 * cloud + 0.04 * streak
    base = np.array([222, 212, 190], np.float32)
    return Image.fromarray(np.clip(base * v[..., None], 0, 255).astype(np.uint8), "RGB")


def backdrop() -> Image.Image:
    from PIL import ImageEnhance, ImageFilter
    img = Image.open(MORNING).convert("RGB").resize((640, 360), Image.LANCZOS).filter(ImageFilter.GaussianBlur(3))
    img = ImageEnhance.Brightness(img).enhance(1.22)
    a = np.asarray(img).astype(np.float32)
    a = a * np.array([1.06, 1.0, 0.92], np.float32)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB")


def cut(name: str) -> Image.Image:
    (l, t, r, b), base_row, (bl, br) = CUTS[name]
    a = np.array(Image.open(COUNTER_PROP).convert("RGBA"))
    a[base_row:, :bl, 3] = 0
    a[base_row:, br:, 3] = 0
    return Image.fromarray(a, "RGBA").crop((l, t, r, b))


SCENE = {
    "counter": (counter, OUT / "counter.webp"),
    "paper": (paper, OUT / "paper.webp"),
    "backdrop": (backdrop, OUT / "backdrop.webp"),
    "lamp": (lambda: cut("lamp"), OUT / "lamp.png"),
    "bell": (lambda: cut("bell"), OUT / "bell.png"),
}


def encode(img: Image.Image, out: Path) -> bytes:
    buf = io.BytesIO()
    if out.suffix == ".webp":
        img.save(buf, format="WEBP", quality=88, method=6)
    else:
        img.save(buf, format="PNG", optimize=True)
    return buf.getvalue()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    bad = 0
    jobs = [(key, out, (lambda raw=raw, portrait=portrait: build(HERE / "raw" / raw, portrait))) for key, (raw, out, portrait) in APPROVED.items()]
    jobs += [(key, out, make) for key, (make, out) in SCENE.items()]
    for key, out, make in jobs:
        img = make()
        data = encode(img, out)
        if args.check:
            same = out.exists() and hashlib.sha256(out.read_bytes()).digest() == hashlib.sha256(data).digest()
            print(f"{'ok  ' if same else 'DIFF'} {key} -> {out.relative_to(ROOT)}")
            bad += 0 if same else 1
        else:
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_bytes(data)
            print(f"wrote {out.relative_to(ROOT)} {img.size}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
