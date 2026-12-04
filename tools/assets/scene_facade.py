"""Turn generated scene pictures into building-facade modules (NE-462 outdoor background pilot).

Usage: python tools/assets/scene_facade.py [--pipeline market_scene]

Reads assets_src/pipeline/<pipeline>.json; every image with a "facade_png" path is converted from its WebP "out" into an
opaque PNG module plus a flat normal map (`_n.png`) and a glow layer (`_glow.png`: lit windows by the pipeline's
"facade_glow" rule from qwen_scenes.json; empty when nothing is lit, e.g. daytime), the format FacadeData expects
(ground 384x240, body 384x192, cap 384x48 at 6x). Generate the pictures first with `qwen_scenes.py --pipeline <pipeline>`.

Pipeline key "facade_variants": true (or {"off": share}) also writes two variants per module so a row of buildings
does not read as wallpaper (NE-462): `<stem>_o` (same picture, each painted lamp switched off with probability `off`,
default 0.5) and `<stem>_m` (mirrored, drawn again). List them in the FacadeData next to (or instead of) the originals.

Entry key "windows" (BG-114): {"": [], "_l": [0], "_r": [1]} writes one module per suffix from the same painted wall; the
list names the windows (left to right) that stay lit, every other window turns into dark glass. The windows keep their
size, spacing and colour, so a whole street reads as one set. The picture must be painted with all its windows lit.

Entry key "level" (BG-114): an average brightness (0-255). Evens out the slow top-to-bottom shading of a module that is
stacked floor on floor, so a tall wall shows no bright and dark band at every joint.
"""
from __future__ import annotations

import argparse
import zlib
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).parent))
import qwen_matte as qm  # noqa: E402


def convert(entry: dict, recede: dict, glow_rule: dict | None) -> bool:
    src = ROOT / entry["out"]
    dst = ROOT / entry["facade_png"]
    if not src.exists():
        print(f"FAIL  {entry['id']}: {src} missing; run qwen_scenes.py first", file=sys.stderr)
        return False
    dst.parent.mkdir(parents=True, exist_ok=True)
    img = Image.open(src).convert("RGB")
    # Background modules sit a step behind the playable layer (characters and enemies must read in front of them):
    # dim, desaturate and flatten by the pipeline's "facade_recede" (brightness, saturation, contrast).
    img = ImageEnhance.Color(img).enhance(float(recede.get("saturation", 1.0)))
    img = ImageEnhance.Contrast(img).enhance(float(recede.get("contrast", 1.0)))
    img = ImageEnhance.Brightness(img).enhance(float(recede.get("brightness", 1.0)))
    if "level" in entry:
        rgb = np.asarray(img).astype(np.float32)
        rows = ndimage.gaussian_filter1d(np.median(rgb.mean(axis=2), axis=1), 24, mode="nearest")
        img = Image.fromarray(np.clip(rgb * (float(entry["level"]) / np.maximum(rows, 1.0))[:, None, None], 0, 255).astype(np.uint8))
    img = img.convert("RGBA")  # modules are opaque wall pieces
    img.save(dst)
    Image.new("RGBA", img.size, (128, 128, 255, 255)).save(dst.with_name(dst.stem + "_n.png"))
    glow = qm.glow_mask(np.asarray(img).astype(np.float32) / 255.0, glow_rule) if glow_rule else None
    (qm.to_image(glow) if glow is not None else Image.new("RGBA", img.size, (0, 0, 0, 0))).save(dst.with_name(dst.stem + "_glow.png"))
    print(f"ok    {entry['id']:20} -> {entry['facade_png']} {img.size[0]}x{img.size[1]}")
    return True


def _lamp_blobs(rgb: np.ndarray) -> tuple[np.ndarray, int]:
    """Painted lamps and lit windows: bright, warm, compact blobs. Returns (label image, count)."""
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722])
    warm = rgb[..., 0] - rgb[..., 2]
    core = ndimage.binary_dilation((lum > 0.55) & (warm > 0.08), iterations=5)
    # The painted light the lamp throws on the wall around it: warm and brighter than the wall a little further out.
    # Only washes that touch a lamp count; switching the lamp off removes the glass and its wash together.
    wall = ndimage.gaussian_filter(np.where(core, np.median(lum), lum), 28.0)
    wash = ((lum - wall) > 0.05) & (warm > 0.03)
    wash_labels, _ = ndimage.label(wash | core)
    touching = np.unique(wash_labels[core])
    mask = ndimage.binary_dilation(np.isin(wash_labels, touching[touching > 0]), iterations=2)
    labels, count = ndimage.label(mask)
    return labels, count


def _fill_from_surroundings(rgb: np.ndarray, region: np.ndarray) -> np.ndarray:
    """Paint `region` with the wall around it (normalised blur of the pixels outside), keeping the rest untouched."""
    keep = (~region).astype(np.float32)
    out = rgb.copy()
    weight = ndimage.gaussian_filter(keep, 14.0)
    for c in range(3):
        # Wall colour from around the lamp, times the wall's own fine detail (bricks, seams) so the patch is not flat.
        detail = np.clip(rgb[..., c] / np.maximum(ndimage.gaussian_filter(rgb[..., c], 3.0), 1e-3), 0.6, 1.4)
        filled = ndimage.gaussian_filter(rgb[..., c] * keep, 14.0) / np.maximum(weight, 1e-4) * detail
        out[..., c] = np.where(region, filled * 0.92, rgb[..., c])
    return out


def variants(entry: dict, off_share: float) -> bool:
    """Write `<stem>_o` and `<stem>_m` next to a converted module (lamps on and off in different places, one mirrored).
    Each painted lamp is switched off with probability `off_share`, drawn separately for the two variants."""
    dst = ROOT / entry["facade_png"]
    rgb = np.asarray(Image.open(dst).convert("RGB")).astype(np.float32) / 255.0
    glow = np.asarray(Image.open(dst.with_name(dst.stem + "_glow.png")).convert("RGBA")).astype(np.float32) / 255.0
    labels, count = _lamp_blobs(rgb)
    rng = np.random.default_rng(zlib.crc32(entry["id"].encode("utf-8")))
    off_first = rng.random(count + 1) < off_share
    off_second = rng.random(count + 1) < off_share
    for suffix, off, mirror in (("_o", off_first, False), ("_m", off_second, True)):
        region = np.isin(labels, [blob for blob in range(1, count + 1) if off[blob]])
        # Switched off: the light and its halo give way to the wall around them.
        out_rgb = _fill_from_surroundings(rgb, region)
        out_glow = glow.copy()
        out_glow[region] = 0.0
        if mirror:
            out_rgb, out_glow = out_rgb[:, ::-1], out_glow[:, ::-1]
        base = dst.with_name(dst.stem + suffix)
        Image.fromarray((np.clip(out_rgb, 0, 1) * 255).astype(np.uint8), "RGB").convert("RGBA").save(base.with_suffix(".png"))
        Image.new("RGBA", (rgb.shape[1], rgb.shape[0]), (128, 128, 255, 255)).save(base.with_name(base.name + "_n.png"))
        Image.fromarray((np.clip(out_glow, 0, 1) * 255).astype(np.uint8), "RGBA").save(base.with_name(base.name + "_glow.png"))
    print(f"ok    {entry['id']:20} variants _o/_m ({count} lamps, {int(off_first[1:].sum())} off in _o)")
    return True


def windows(entry: dict, recede: dict) -> bool:
    """Write the modules named by the entry's "windows" key: same wall, different windows lit."""
    dst = ROOT / entry["facade_png"]
    painted = np.asarray(Image.open(ROOT / entry["out"]).convert("RGB")).astype(np.float32) / 255.0
    wall = np.asarray(Image.open(dst).convert("RGB")).astype(np.float32) / 255.0
    glass = (painted[..., 0] - painted[..., 2]) > 0.04
    # The panes of one window join across its thin frame; windows stay apart.
    labels, count = ndimage.label(ndimage.binary_closing(np.pad(glass, 12), iterations=8)[12:-12, 12:-12])
    sizes = ndimage.sum(glass, labels, range(1, count + 1))
    blobs = [i + 1 for i in range(count) if sizes[i] > 0.004 * glass.size]
    blobs.sort(key=lambda i: ndimage.center_of_mass(labels == i)[1])
    lists = entry["windows"]
    if any(index >= len(blobs) for lit in lists.values() for index in lit):
        print(f"FAIL  {entry['id']}: found {len(blobs)} lit windows, the list asks for more", file=sys.stderr)
        return False
    lum = (painted @ np.array([0.2126, 0.7152, 0.0722]))[..., None]
    dark = lum * np.array([0.34, 0.42, 0.56]) * float(recede.get("brightness", 1.0))
    for suffix, lit in lists.items():
        shut = np.zeros(glass.shape, bool)
        for box in ndimage.find_objects(np.where(np.isin(labels, [b for i, b in enumerate(blobs) if i not in lit]), labels, 0)):
            if box is not None:  # the whole opening, frame bars included: the painted light does not reach every pane edge
                shut[box] = True
        soft = ndimage.gaussian_filter(shut.astype(np.float32), 0.7)[..., None]
        open_mask = np.isin(labels, [b for i, b in enumerate(blobs) if i in lit]) & glass
        base = dst.with_name(dst.stem + suffix)
        rgb = wall * (1.0 - soft) + dark * soft
        Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8), "RGB").convert("RGBA").save(base.with_name(base.name + ".png"))
        Image.new("RGBA", (rgb.shape[1], rgb.shape[0]), (128, 128, 255, 255)).save(base.with_name(base.name + "_n.png"))
        glow = np.dstack([wall, ndimage.gaussian_filter(open_mask.astype(np.float32), 0.8) * float(entry.get("window_glow", 0.6))])
        Image.fromarray((np.clip(glow, 0, 1) * 255).astype(np.uint8), "RGBA").save(base.with_name(base.name + "_glow.png"))
    print(f"ok    {entry['id']:20} {len(lists)} window sets ({len(blobs)} windows)")
    return True


def below_module(spec: dict) -> bool:
    """The wall shown under the ground line (pits, shafts): a darkened crop of a terrain material with pour joints and
    tie holes, 384x192 like a body module. Pipeline key "facade_below": {"out", "material", "brightness"}."""
    src = ROOT / "art" / "environment" / "materials" / f"{spec['material']}_body.png"
    if not src.exists():
        print(f"FAIL  facade_below: {src} missing", file=sys.stderr)
        return False
    img = ImageEnhance.Brightness(Image.open(src).convert("RGB").crop((0, 0, 384, 192))).enhance(float(spec.get("brightness", 0.62)))
    draw = ImageDraw.Draw(img)
    for y in (64, 128):
        draw.line([(0, y), (383, y)], fill=(28, 30, 34), width=2)
    for x in (96, 288):
        for y in (32, 96, 160):
            draw.ellipse([x - 3, y - 3, x + 3, y + 3], fill=(24, 26, 30))
    dst = ROOT / spec["out"]
    img.convert("RGBA").save(dst)
    Image.new("RGBA", img.size, (128, 128, 255, 255)).save(dst.with_name(dst.stem + "_n.png"))
    Image.new("RGBA", img.size, (0, 0, 0, 0)).save(dst.with_name(dst.stem + "_glow.png"))
    print(f"ok    facade_below         -> {spec['out']}")
    return True


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--pipeline", default="market_scene")
    args = ap.parse_args()
    cfg = json.loads((ROOT / "assets_src" / "pipeline" / f"{args.pipeline}.json").read_text(encoding="utf-8"))
    entries = [e for e in cfg["images"] if e.get("facade_png")]
    recede = cfg.get("facade_recede", {})
    presets = json.loads((ROOT / "assets_src" / "pipeline" / "qwen_scenes.json").read_text(encoding="utf-8"))["glow_presets"]
    glow_rule = presets.get(cfg["facade_glow"]) if cfg.get("facade_glow") else None
    ok = all([convert(e, recede, glow_rule) for e in entries])
    if cfg.get("facade_variants"):
        spec = cfg["facade_variants"]
        off_share = float(spec.get("off", 0.5)) if isinstance(spec, dict) else 0.5
        ok = all([variants(e, off_share) for e in entries]) and ok
    ok = all([windows(e, recede) for e in entries if e.get("windows")]) and ok
    if cfg.get("facade_below"):
        ok = below_module(cfg["facade_below"]) and ok
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
