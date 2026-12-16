"""Which hidden texels have to exist so that no frame of Rin's melee moves shows a hole at an elbow, knee, wrist, shoulder or the waist
(NE-488, NE-489, NE-533). The same method as ../rin_neck_waist_underlap/find_holes.py (NE-222), for every frame and for every part worn
at the joint (jacket sleeves included), not only the torso.

    godot --headless --path . res://tools/motion_atlas.tscn --fixed-fps 60 -- --out=<dir>/rest --mode=rest --chars=rin
    godot --headless --path . res://tools/motion_atlas.tscn --fixed-fps 60 -- --out=<dir>/melee --mode=melee --every=1
    python art_src/characters/rin_joint_underlap/find_holes.py --rest <dir>/rest/rest_0.jsonl --dumps <dir>/melee/melee_0.jsonl [--jobs 3]
    python art_src/characters/rin_joint_underlap/build.py && python art_src/characters/rin_neck_waist_underlap/build.py --rest <rest.json>
    ... then again with --again (frames drawn with the grown textures, masks added to) and rebuild, until no fillable hole is left:
    a grown texel can close a new pinhole against the other part.

For every frame and joint the parts on the joint's two bones are drawn with their real textures at 3.4x (two sub-pixel positions; the
1x holes are the same openings seen smaller). Each enclosed background pixel is projected back through each part's transform or mesh;
the first part whose texel there is transparent and completely hidden by a part drawn above it in the standing pose gets a disc the size
of one cutscene pixel in masks/<texture>.png (kept only where every part using that texture hides it). Texels that show in the standing pose are never added, so the standing pose cannot change;
holes that land only on such texels are counted as "outline" and reported.
Torso texels go to ../rin_neck_waist_underlap/masks/torso.png (OR-ed into it), so the torso keeps one builder.
"""
from __future__ import annotations

import argparse
import json
import sys
from collections import Counter
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "tools"))
sys.path.insert(0, str(HERE.parent / "rin_neck_waist_underlap"))
import motion_atlas as atlas  # noqa: E402
from find_holes import hidden_map, rest_affine, to_texel  # noqa: E402  (NE-222)

# joint -> (bone at the joint, the two bones whose parts meet there): the pairs of tools/rig_joint_audit.gd
JOINTS = {
    "elbow_back": ("arm_back_lower", ("arm_back_upper", "arm_back_lower")),
    "elbow_front": ("arm_front_lower", ("arm_front_upper", "arm_front_lower")),
    "wrist_back": ("hand_back", ("arm_back_lower", "hand_back")),
    "wrist_front": ("hand_front", ("arm_front_lower", "hand_front")),
    "knee_back": ("leg_back_lower", ("leg_back_upper", "leg_back_lower")),
    "knee_front": ("leg_front_lower", ("leg_front_upper", "leg_front_lower")),
    "shoulder_back": ("arm_back_upper", ("chest", "arm_back_upper")),
    "shoulder_front": ("arm_front_upper", ("chest", "arm_front_upper")),
    "waist": ("chest", ("hip", "chest")),
}
ZOOM = 3.4
OFFSETS = ((0.0, 0.0), (0.5, 0.5))
NEVER = {"head.png"}  # the head is drawn art, never grown
TORSO = "torso.png"
CLOSE = 3  # texels
TORSO_MASK = HERE.parent / "rin_neck_waist_underlap" / "masks" / TORSO

_rest: dict = {}
_hidden: dict = {}
_texel = 1.0


def _init(rest: dict, hidden: dict, texel: float) -> None:
    global _rest, _hidden, _texel
    _rest, _hidden, _texel = rest, hidden, texel


def _scan(line: str) -> list:
    """Holes of one frame: [(joint, part name, texel x, texel y) or (joint, None, -1, -1) for an outline hole]."""
    sample = json.loads(line)
    if sample.get("kind") != "sample":
        return []
    actor = sample["actors"][0]
    found = []
    for joint, (bone, bones) in JOINTS.items():
        parts = [p for p in actor["parts"] if p["b"] in bones]
        r = int(np.ceil(8 * ZOOM * 1.15))
        seen = set()
        for off in OFFSETS:
            cv = atlas.Canvas([dict(actor, parts=parts)], scale=ZOOM)
            cv.origin = np.array(actor["bones"][bone][:2]) - (np.array([r, r]) + off) / ZOOM
            cv.w = cv.h = 2 * r
            solid = np.zeros((cv.h, cv.w), bool)
            for p in parts:
                solid |= atlas.raster_part(p, cv)
            # a see-through hole: closed even when the background may leak diagonally (check_joint_frames.py "enclosed")
            for y, x in np.argwhere(ndimage.binary_fill_holes(solid, structure=np.ones((3, 3))) & ~solid):
                world = np.array([x + 0.5, y + 0.5]) / ZOOM + cv.origin
                key = tuple(np.round(world, 1))
                if key in seen:
                    continue
                seen.add(key)
                hit = (joint, None, -1.0, -1.0)
                for p in parts:
                    if p["n"] not in _hidden:
                        continue
                    t = to_texel(p, world)
                    if t is None:
                        continue
                    h = _hidden[p["n"]]
                    if h[min(int(t[1]), h.shape[0] - 1), min(int(t[0]), h.shape[1] - 1)]:
                        hit = (joint, p["n"], float(t[0]), float(t[1]))
                        break
                found.append(hit)
    return found


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rest", required=True)
    ap.add_argument("--dumps", nargs="+", required=True)
    ap.add_argument("--jobs", type=int, default=3)
    ap.add_argument("--again", action="store_true", help="draw the frames with the shipped (grown) textures and add to the existing masks")
    args = ap.parse_args()
    rest = json.loads(Path(args.rest).read_text(encoding="utf8").splitlines()[0])["actors"][0]
    # always measure the original images, so a rerun gives the same masks
    for p in rest["parts"]:
        name = Path(p["t"]).name
        before = (HERE / "before" / name) if name != TORSO else (HERE.parent / "rin_neck_waist_underlap" / "before" / name)
        if before.exists():
            image = np.asarray(Image.open(before).convert("RGBA"))
            atlas._textures[p["t"]] = (image[..., 3].astype(np.float32) / 255.0, image[..., :3])
    hidden = {p["n"]: hidden_map(rest, p["n"]) for p in rest["parts"] if Path(p["t"]).name not in NEVER}
    if args.again:
        atlas._textures.clear()  # hidden texels stay measured on the originals; the frames use what ships
    texel = float(np.hypot(*rest_affine(next(p for p in rest["parts"] if p["n"] == "head"))[:, 0]))  # world px per texel
    lines = [line for dump in args.dumps for line in open(dump, encoding="utf8")]
    with Pool(args.jobs, initializer=_init, initargs=(rest, hidden, texel)) as pool:
        results = pool.map(_scan, lines, chunksize=16)
    file_of = {p["n"]: Path(p["t"]).name for p in rest["parts"]}
    masks: dict[str, np.ndarray] = {}
    total, fixable = Counter(), Counter()
    rad = 0.75 / ZOOM / texel  # one cutscene pixel in texels
    for found in results:
        for joint, part, tx, ty in found:
            total[joint] += 1
            if part is None:
                continue
            fixable[joint] += 1
            h = hidden[part]
            mask = masks.setdefault(file_of[part], np.zeros_like(h))
            ys, xs = np.ogrid[: h.shape[0], : h.shape[1]]
            mask |= np.hypot(ys - ty, xs - tx) <= rad
    (HERE / "masks").mkdir(exist_ok=True)
    if args.again:  # earlier passes' masks take part in the closing below too
        for old in (HERE / "masks").glob("*.png"):
            if old.name in file_of.values():
                masks[old.name] = masks.get(old.name, np.zeros_like(hidden[next(n for n, f in file_of.items() if f == old.name)])) \
                    | (np.asarray(Image.open(old).convert("L")) > 0)
    (HERE / "masks" / ".gdignore").touch()
    for file, mask in sorted(masks.items()):
        for part, f in file_of.items():  # a texture shared by two parts (front and back sleeve) may only grow where both hide it
            if f == file:
                mask &= hidden[part]
        # scattered discs leave gaps between themselves and the outline, which open new pinholes: close the grown shape (hidden texels only)
        before = (HERE / "before" / file) if file != TORSO else (HERE.parent / "rin_neck_waist_underlap" / "before" / file)
        if before.exists():
            solid = np.asarray(Image.open(before).convert("RGBA"))[..., 3] >= 128
            closed = ndimage.binary_closing(np.pad(solid | mask, CLOSE), iterations=CLOSE)[CLOSE:-CLOSE, CLOSE:-CLOSE]
            mask |= closed & ~solid & np.logical_and.reduce([hidden[q] for q, f in file_of.items() if f == file])
        if file == TORSO:
            old = np.asarray(Image.open(TORSO_MASK).convert("L")) > 0
            Image.fromarray(((mask | old) * 255).astype(np.uint8)).save(TORSO_MASK)
            print(f"{TORSO_MASK.relative_to(ROOT)}: {int(mask.sum())} texels from these frames, {int((mask | old).sum())} in all")
        else:
            old = HERE / "masks" / file
            if args.again and old.exists():
                mask |= np.asarray(Image.open(old).convert("L")) > 0
            Image.fromarray((mask * 255).astype(np.uint8)).save(old)
            print(f"masks/{file}: {int(mask.sum())} texels")
    for joint in JOINTS:
        print(f"{joint}: hole pixels {total[joint]}, fillable from a hidden texel {fixable[joint]}, on the outline {total[joint] - fixable[joint]}")


if __name__ == "__main__":
    main()
