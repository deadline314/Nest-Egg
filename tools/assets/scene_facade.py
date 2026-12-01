"""Turn generated scene pictures into building-facade modules (NE-462 outdoor background pilot).

Usage: python tools/assets/scene_facade.py [--pipeline market_scene]

Reads assets_src/pipeline/<pipeline>.json; every image with a "facade_png" path is converted from its WebP "out" into an
opaque PNG module plus a flat normal map (`_n.png`) and a glow layer (`_glow.png`: lit windows by the pipeline's
"facade_glow" rule from qwen_scenes.json; empty when nothing is lit, e.g. daytime), the format FacadeData expects
(ground 384x240, body 384x192, cap 384x48 at 6x). Generate the pictures first with `qwen_scenes.py --pipeline <pipeline>`.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np

from PIL import Image, ImageDraw, ImageEnhance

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
    img = img.convert("RGBA")  # modules are opaque wall pieces
    img.save(dst)
    Image.new("RGBA", img.size, (128, 128, 255, 255)).save(dst.with_name(dst.stem + "_n.png"))
    glow = qm.glow_mask(np.asarray(img).astype(np.float32) / 255.0, glow_rule) if glow_rule else None
    (qm.to_image(glow) if glow is not None else Image.new("RGBA", img.size, (0, 0, 0, 0))).save(dst.with_name(dst.stem + "_glow.png"))
    print(f"ok    {entry['id']:20} -> {entry['facade_png']} {img.size[0]}x{img.size[1]}")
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
    if cfg.get("facade_below"):
        ok = below_module(cfg["facade_below"]) and ok
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
