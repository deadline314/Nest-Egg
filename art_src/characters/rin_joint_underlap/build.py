"""Rin's limb underlap (NE-488, NE-489, NE-533): grow the jacket sleeves, hands and legs by the hidden texels that find_holes.py marked,
so the inside of an elbow, knee or wrist never opens a one-pixel hole in a melee move, without changing the standing pose.

    python art_src/characters/rin_joint_underlap/build.py [--check]

Each masks/<texture>.png applies to that texture, its normal map and its damaged twin (same size). New texels take their colour and normal
from the nearest existing texels of the same image (the sleeve continues as sleeve, the stocking as stocking). The masks only cover texels
that a part drawn above hides completely in the standing pose (find_holes.py), so the standing composite is unchanged by construction.
The torso is grown by ../rin_neck_waist_underlap/build.py from its own mask (find_holes.py adds to it).
Originals are kept in before/ with SHA-256; --check rebuilds from before/ and compares with the shipped PNGs byte for byte.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
PARTS = ROOT / "art/characters/rin/parts"
BEFORE = HERE / "before"
sys.path.insert(0, str(HERE.parent / "rin_neck_waist_underlap"))
from build import dilate_fill, sha  # noqa: E402  (NE-222)


# textures shared by the front and back limb, split so each side can grow only where it is hidden (NE-488): new name -> (copy of, part)
SPLIT = {"jacket_sleeve_upper_far": ("jacket_sleeve_upper", "jacket_sleeve_back_upper")}

# the grown texels stick out of a straight arm; cutscenes and scene characters (npc_texture in character.json) use the drawing without them (NE-585)
PLAIN = ["jacket_sleeve_lower_far"]


def split_shared() -> None:
    """Give the back arm its own copy of a shared texture (pixel-identical, so nothing changes until a mask grows it)."""
    path = ROOT / "art/characters/rin/character.json"
    raw = path.read_text(encoding="utf8")
    data = json.loads(raw)
    for new, (source, part) in SPLIT.items():
        for suffix in (".png", "_n.png"):
            if not (PARTS / f"{new}{suffix}").exists():
                (PARTS / f"{new}{suffix}").write_bytes((PARTS / f"{source}{suffix}").read_bytes())
        if new not in data["textures"]:
            data["textures"][new] = dict(data["textures"][source], file=f"parts/{new}.png",
                                         note=f"{source} 的同一張，給後手用，才能只在後手被蓋住處補底層（NE-488）；art_src/characters/rin_joint_underlap/build.py")
        next(p for p in data["parts"] if p["name"] == part)["texture"] = new
    text = json.dumps(data, ensure_ascii=False, indent=2) + ("\n" if raw.endswith("\n") else "")
    if text != raw:
        path.write_text(text, encoding="utf8", newline="\n")


def targets(mask_file: str) -> list[str]:
    """The texture, its normal map and its damaged twin with its normal map, when they exist with the mask's size."""
    stem = Path(mask_file).stem
    size = Image.open(HERE / "masks" / mask_file).size
    names = [f"{stem}.png", f"{stem}_n.png", f"{stem}_dmg.png", f"{stem}_dmg_n.png"]
    return [n for n in names if (PARTS / n).exists() and Image.open(PARTS / n).size == size]


def build() -> dict:
    report = {}
    for mask_path in sorted((HERE / "masks").glob("*.png")):
        mask = np.asarray(Image.open(mask_path).convert("L")) > 0
        files = targets(mask_path.name)
        for name in files:
            if not (BEFORE / name).exists():
                (BEFORE / name).write_bytes((PARTS / name).read_bytes())
        new = {}
        for name in files:
            src = np.asarray(Image.open(BEFORE / name).convert("RGBA"))
            # the alpha of the colour image decides which texels are new (a normal map's own alpha can differ at the soft rim)
            colour = np.asarray(Image.open(BEFORE / name.replace("_n.png", ".png")).convert("RGBA"))
            grow = mask & (colour[..., 3] < 128)
            Image.fromarray(dilate_fill(src, grow)).save(PARTS / name)
            new[name] = {"new_texels": int(grow.sum()), "before": sha(BEFORE / name), "after": sha(PARTS / name)}
        report[mask_path.name] = new
    for stem in PLAIN:
        for suffix in ("", "_n"):
            (PARTS / f"{stem}_plain{suffix}.png").write_bytes((BEFORE / f"{stem}{suffix}.png").read_bytes())
    return report


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="rebuild from before/ and compare with the shipped PNGs")
    args = ap.parse_args()
    BEFORE.mkdir(exist_ok=True)
    (BEFORE / ".gdignore").touch()
    split_shared()
    if args.check:
        shipped = {n: sha(PARTS / n) for m in (HERE / "masks").glob("*.png") for n in targets(m.name)}
        build()
        same = all(sha(PARTS / n) == h for n, h in shipped.items())
        print("reproducible" if same else "MISMATCH")
        raise SystemExit(0 if same else 1)
    report = build()
    (HERE / "report.json").write_text(json.dumps(report, indent=1) + "\n", encoding="utf8", newline="\n")
    print(json.dumps(report, indent=1))


if __name__ == "__main__":
    main()
