"""Which texels have to exist so that no sampled frame shows a hole at a joint (NE-222). Headless: reads tools/motion_atlas.gd dumps.

    python art_src/characters/rin_neck_waist_underlap/find_holes.py --rest <rest_0.jsonl> --dumps <rigs_0.jsonl> <melee_0.jsonl>

For every frame and joint the two parts are drawn with their real textures at 1.0x and 3.4x (four sub-pixel positions). Each enclosed
background pixel is projected back through the part's transform or mesh; when the texel it lands on is transparent and completely hidden
by a part drawn above it in the standing pose, a disc the size of one cutscene pixel is added to masks/<texture>.png. Texels that show
in the standing pose are never added: those holes are gaps on the outline of the drawing and are only counted.
"""
from __future__ import annotations

import argparse
import json
import sys
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools"))
import motion_atlas as atlas  # noqa: E402

HERE = Path(__file__).resolve().parent
JOINTS = {  # joint -> (bone at the joint, the two bones whose parts meet there); the pairs of tools/rig_joint_audit.gd that the torso belongs to
    "neck": ("neck", ("chest", "head")), "waist": ("chest", ("hip", "chest")),
    "shoulder_back": ("arm_back_upper", ("chest", "arm_back_upper")), "shoulder_front": ("arm_front_upper", ("chest", "arm_front_upper")),
}
FILL = {"torso.png"}  # textures this job may grow (the damaged twin gets the same mask)
ZOOMS = (1.0, 3.4)
OFFSETS = ((0, 0), (0.5, 0), (0, 0.5), (0.5, 0.5))


def to_texel(part: dict, world: np.ndarray) -> np.ndarray | None:
    if "m" in part:
        a, b, c, d, ox, oy = part["m"]
        q = np.linalg.solve(np.array([[a, c], [b, d]]), world - [ox, oy])
        return q if 0 <= q[0] < part["r"][2] and 0 <= q[1] < part["r"][3] else None
    v, uv = np.asarray(part["v"]).reshape(-1, 2), np.asarray(part["uv"]).reshape(-1, 2)
    for i, j, k in np.asarray(part["tri"]).reshape(-1, 3):
        edge = np.array([v[j] - v[i], v[k] - v[i]]).T
        if abs(np.linalg.det(edge)) < 1e-9:
            continue
        s, t = np.linalg.solve(edge, world - v[i])
        if s >= -1e-6 and t >= -1e-6 and s + t <= 1 + 1e-6:
            return uv[i] + s * (uv[j] - uv[i]) + t * (uv[k] - uv[i])
    return None


def rest_affine(part: dict) -> np.ndarray:
    """texel (x, y, 1) -> world in the standing pose (the meshes are undeformed there)."""
    if "m" in part:
        a, b, c, d, ox, oy = part["m"]
        return np.array([[a, c, ox], [b, d, oy]])
    uv = np.asarray(part["uv"]).reshape(-1, 2)
    coef, *_ = np.linalg.lstsq(np.c_[uv, np.ones(len(uv))], np.asarray(part["v"]).reshape(-1, 2), rcond=None)
    return coef.T


def hidden_map(rest: dict, name: str) -> np.ndarray:
    """Texels of a part that some part drawn above it covers with full alpha in the standing pose."""
    part = next(p for p in rest["parts"] if p["n"] == name)
    w, h = int(part["ts"][0]), int(part["ts"][1])
    ys, xs = np.mgrid[0:h, 0:w]
    pts = (rest_affine(part) @ np.c_[xs.ravel() + 0.5, ys.ravel() + 0.5, np.ones(xs.size)].T).T
    out = np.zeros(xs.size, bool)
    for other in rest["parts"]:
        if tuple(other["z"]) <= tuple(part["z"]):
            continue
        m = np.vstack([rest_affine(other), [0, 0, 1]])
        q = (np.linalg.inv(m) @ np.c_[pts, np.ones(len(pts))].T).T
        alpha, _ = atlas.texture(other["t"])
        x, y = np.floor(q[:, 0]).astype(int), np.floor(q[:, 1]).astype(int)
        ok = (x >= 0) & (y >= 0) & (x < alpha.shape[1]) & (y < alpha.shape[0])
        out[ok] |= alpha[y[ok], x[ok]] >= 0.999
    return out.reshape(h, w)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rest", required=True)
    ap.add_argument("--dumps", nargs="+", required=True)
    args = ap.parse_args()
    rest = json.loads(Path(args.rest).read_text(encoding="utf8").splitlines()[0])["actors"][0]
    for name in FILL:  # always measure the original images, so a rerun gives the same masks
        image = np.asarray(Image.open(HERE / "before" / name).convert("RGBA"))
        atlas._textures["res://art/characters/rin/parts/" + name] = (image[..., 3].astype(np.float32) / 255.0, image[..., :3])
    hidden = {p["n"]: hidden_map(rest, p["n"]) for p in rest["parts"] if Path(p["t"]).name in FILL}
    masks = {n: np.zeros_like(h) for n, h in hidden.items()}
    texel = float(np.hypot(*rest_affine(next(p for p in rest["parts"] if p["n"] == "head"))[:, 0]))  # world px per texel
    total, fixable = Counter(), Counter()
    where = defaultdict(Counter)
    for dump in args.dumps:
        for line in open(dump, encoding="utf8"):
            sample = json.loads(line)
            if sample.get("kind") != "sample" or sample["f"] % 2:
                continue
            actor = sample["actors"][0]
            for joint, (bone, bones) in JOINTS.items():
                parts = [p for p in actor["parts"] if p["b"] in bones]
                for zoom in ZOOMS:
                    r = int(np.ceil(8 * zoom * 1.15))
                    for off in OFFSETS:
                        cv = atlas.Canvas([dict(actor, parts=parts)], scale=zoom)
                        cv.origin = np.array(actor["bones"][bone][:2]) - (np.array([r, r]) + off) / zoom
                        cv.w = cv.h = 2 * r
                        solid = np.zeros((cv.h, cv.w), bool)
                        for p in parts:
                            solid |= atlas.raster_part(p, cv)
                        for y, x in np.argwhere(ndimage.binary_fill_holes(solid) & ~solid):
                            world = np.array([x + 0.5, y + 0.5]) / zoom + cv.origin
                            total[joint] += 1
                            for p in parts:
                                if p["n"] not in masks:
                                    continue
                                t = to_texel(p, world)
                                if t is None:
                                    continue
                                ty, tx = int(t[1]), int(t[0])
                                if hidden[p["n"]][min(ty, hidden[p["n"]].shape[0] - 1), min(tx, hidden[p["n"]].shape[1] - 1)]:
                                    rad = 0.75 / max(ZOOMS) / texel  # one cutscene pixel; game-scale discs were 19 texels wide and stuck out at the waist
                                    ys, xs = np.ogrid[: masks[p["n"]].shape[0], : masks[p["n"]].shape[1]]
                                    masks[p["n"]] |= (np.hypot(ys - t[1], xs - t[0]) <= rad)
                                    fixable[joint] += 1
                                    where[joint][sample["seq"]] += 1
                                    break
    (HERE / "masks").mkdir(exist_ok=True)
    (HERE / "masks" / ".gdignore").touch()
    for name, mask in masks.items():
        file = Path(next(p["t"] for p in rest["parts"] if p["n"] == name)).name
        mask &= hidden[name]
        Image.fromarray((mask * 255).astype(np.uint8)).save(HERE / "masks" / file)
        print(f"masks/{file}: {int(mask.sum())} texels")
    for joint in JOINTS:
        print(f"{joint}: hole pixels {total[joint]}, can be filled from a hidden texel {fixable[joint]}; {where[joint].most_common(4)}")


if __name__ == "__main__":
    main()
