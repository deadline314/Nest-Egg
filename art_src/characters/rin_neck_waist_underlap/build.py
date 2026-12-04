"""Rin neck and waist underlap (NE-222): grow the torso under the head and along the back of the waistband, and hang a copy of the neck
on the head, so turning the head or bending the waist never opens a hole, without changing the standing pose.

    godot --headless --path . res://art_src/characters/rin_neck_waist_underlap/export_rest.tscn -- --out=<rest.json>
    python art_src/characters/rin_neck_waist_underlap/build.py --rest <rest.json> [--check]

The torso gets new opaque texels only where the texel was transparent and a part drawn above it fully covers it (alpha 255) in the
standing pose, so that composite is unchanged by construction (the only exception is NAPE_NOTCH). Which of those texels are needed comes
from masks/torso.png (find_holes.py: holes seen in sampled frames). New texels take their colour and normal from the nearest existing
texels of the same image: the neck continues as skin, the waistband as its own fabric.
Originals are kept in before/ with SHA-256; --check rebuilds from before/ and compares with the shipped PNGs byte for byte.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[3]
PARTS = ROOT / "art/characters/rin/parts"
HERE = Path(__file__).resolve().parent
BEFORE = HERE / "before"
# The neck is a column that continues the neck's own outline up into the head (torso.png texels). A disc around the joint was tried
# first: it filled the holes but swung out from behind the collar and the hair as skin-coloured lumps when Rin aims down.
# Its back edge leans forward with height like a real nape; a straight one showed behind the hair when she aims down.
NECK_COLUMN = [(60, 46), (57, 40), (56, 34), (60, 26), (68, 16), (76, 4), (80, 0), (118, 0), (124, 28), (128, 46)]
# Nothing above the collar may leave this slightly wider outline (a stray spike behind a hair wisp when she aims down).
NECK_LIMIT = [(55, 47), (54, 36), (59, 25), (67, 14), (75, 2), (77, 0), (134, 0), (134, 47)]
# The sliver (at most 4 texels = 0.16 game px) between a loose wisp of hair and the nape is open background in the drawing; it closes
# into a pinhole whenever the wisp touches the collar. These texels are the only ones that are not hidden in the standing pose.
NAPE_NOTCH = [(56, 34), (62, 34), (62, 44), (56, 44)]
SKIN_RED = 45  # red minus green of the least red skin texel that may lend its colour
OUTLINE_MARGIN = 3  # texels (0.12 game px) a hole-driven fill may grow past the existing outline
# The same for the back of the waistband, a little over one cutscene pixel (7 texels). Growing the pelvis as well formed a lip that trapped
# new pinholes, so the pelvis stays as drawn.
WAIST_MARGIN, WAIST_ROWS = 8, 300
NECK_UNDER_SIZE, NECK_UNDER_PIVOT, NECK_UNDER_ROWS = (96, 96), (40, 76), 46  # torso rows above the glowing collar ring
NECK_UNDER_OVERLAP = 10  # texels the copy continues under the head
HEAD_PIVOT = (71, 189)  # character.json textures.head.pivot
NECK_UNDER_TRIM = 1  # texels inside the neck outline
NECK_ROWS = 48  # torso.png rows above the glowing collar ring
JOBS = {"armor_torso": ["torso.png", "torso_n.png"], "torso_dmg": ["torso_dmg.png", "torso_dmg_n.png"]}  # rig part -> colour and normal texture
TEXTURE_OF = {"head": "head.png"}


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def tex_to_world(entry: dict, size: tuple[int, int]) -> np.ndarray:
    """3x3 affine: texture pixel (x, y, 1) -> world. Sprites carry it directly; rest-pose meshes are an affine of their UVs."""
    if "m" in entry:
        a, b, c, d, ox, oy = entry["m"]
        sx, sy = entry["size"][0] / size[0], entry["size"][1] / size[1]
        return np.array([[a * sx, c * sy, ox], [b * sx, d * sy, oy], [0, 0, 1.0]])
    uv = np.array(entry["uv"], float)
    world = np.array(entry["world"], float)
    design = np.c_[uv, np.ones(len(uv))]
    coef, *_ = np.linalg.lstsq(design, world, rcond=None)  # (3, 2)
    if np.abs(design @ coef - world).max() > 1e-3:
        raise SystemExit(f"rest mesh is not an affine of its UVs ({np.abs(design @ coef - world).max():.4f})")
    return np.r_[coef.T, [[0, 0, 1.0]]]


def covered(world_pts: np.ndarray, rest: dict, covers: list[str], threshold: int = 255) -> np.ndarray:
    hit = np.zeros(len(world_pts), bool)
    for name in covers:
        img = np.asarray(Image.open(BEFORE / TEXTURE_OF[name] if (BEFORE / TEXTURE_OF[name]).exists() else PARTS / TEXTURE_OF[name]).convert("RGBA"))
        m = tex_to_world(rest["parts"][name], (img.shape[1], img.shape[0]))
        inv = np.linalg.inv(m)
        p = (inv @ np.c_[world_pts, np.ones(len(world_pts))].T).T
        x, y = np.floor(p[:, 0]).astype(int), np.floor(p[:, 1]).astype(int)
        ok = (x >= 0) & (y >= 0) & (x < img.shape[1]) & (y < img.shape[0])
        alpha = np.zeros(len(world_pts))
        alpha[ok] = img[y[ok], x[ok], 3]
        hit |= alpha >= threshold
    return hit


def dilate_fill(rgba: np.ndarray, mask: np.ndarray, source: np.ndarray | None = None) -> np.ndarray:
    """Fill mask texels from their opaque neighbours, ring by ring (average of the already-filled 8-neighbours).
    source limits which existing texels may lend their colour (the neck only takes skin, never collar or bodysuit)."""
    out = rgba.astype(np.float64).copy()
    solid = out[..., 3] >= 128
    if source is not None:
        solid &= source
    todo = mask & (out[..., 3] < 128)
    for _ in range(400):
        if not todo.any():
            break
        acc = np.zeros(out.shape[:2] + (3,))
        cnt = np.zeros(out.shape[:2])
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                s = np.roll(np.roll(solid, dy, 0), dx, 1)
                c = np.roll(np.roll(out[..., :3], dy, 0), dx, 1)
                acc += c * s[..., None]
                cnt += s
        ring = todo & (cnt > 0)
        if not ring.any():
            break
        out[ring, :3] = acc[ring] / cnt[ring, None]
        out[ring, 3] = 255
        solid = solid | ring
        todo = todo & ~ring
    return np.clip(np.rint(out), 0, 255).astype(np.uint8)


def inside(polygon: list, shape: tuple[int, int]) -> np.ndarray:
    canvas = Image.new("1", (shape[1], shape[0]))
    ImageDraw.Draw(canvas).polygon(polygon, fill=1)
    return np.asarray(canvas, bool)


def build(rest: dict) -> dict:
    report = {}
    for part, files in JOBS.items():
        arr = np.asarray(Image.open(BEFORE / files[0]).convert("RGBA"))
        h, w = arr.shape[:2]
        m = tex_to_world(rest["parts"][part], (w, h))
        ys, xs = np.mgrid[0:h, 0:w]
        pts = (m @ np.c_[xs.ravel() + 0.5, ys.ravel() + 0.5, np.ones(xs.size)].T).T[:, :2]
        empty = arr[..., 3] < 128

        def under_head(zone: np.ndarray) -> np.ndarray:
            idx = np.nonzero(zone.ravel())[0]
            out = np.zeros(xs.size, bool)
            out[idx] = covered(pts[idx], rest, ["head"])
            return out.reshape(h, w)

        above = ys < NECK_ROWS
        column = inside(NECK_COLUMN, (h, w)) & empty
        mask = under_head(column)
        opened = inside(NAPE_NOTCH, (h, w)) & column & ~mask
        mask |= opened
        # texels that some sampled frame exposes (find_holes.py; hidden in the standing pose by construction), only as a margin along the
        # part's own outline: wider fills showed as a nub behind the waistband, and islands under the jacket belong to the jacket
        exposed = (np.asarray(Image.open(HERE / "masks/torso.png").convert("L")) > 0) & empty & (inside(NECK_LIMIT, (h, w)) | ~above)
        mask |= exposed & (ndimage.distance_transform_edt(empty) <= np.where(ys < WAIST_ROWS, OUTLINE_MARGIN, WAIST_MARGIN))
        # above the collar the head turns much further (maul crush), so the exposed area is used in full and closed into one smooth
        # outline; it still only exists where the head hides it at rest
        smooth = ndimage.binary_closing(np.pad(~empty | mask | exposed & above, 12), iterations=8)[12:-12, 12:-12]
        mask |= under_head(smooth & above & empty & inside(NECK_LIMIT, (h, w)) & ~mask)
        for name in files:
            src = np.asarray(Image.open(BEFORE / name).convert("RGBA"))
            # the neck first, from skin only (opaque, red clearly above green in this version's own colours: the soft rim is mixed with
            # hair and reads grey); the rest from its own garment
            colour = np.asarray(Image.open(BEFORE / name.replace("_n.png", ".png")).convert("RGBA")).astype(int)
            skin = (colour[..., 3] == 255) & (colour[..., 0] > colour[..., 1] + SKIN_RED) & (colour[..., 1] >= colour[..., 2]) & above
            Image.fromarray(dilate_fill(dilate_fill(src, mask & above, skin), mask)).save(PARTS / name)
        report[part] = {"new_texels": int(mask.sum()), "texels_visible_at_rest": int(opened.sum()),
                        "files": {n: {"before": sha(BEFORE / n), "after": sha(PARTS / n)} for n in files}}
    return report


def build_neck_under(rest: dict) -> dict:
    """neck_under.png: a copy of the torso's own neck (everything above the collar ring) mounted on the head and drawn below the torso.
    At rest both necks coincide, so it is invisible; when the head tilts back against a bent chest (maul crush: up to 28 degrees) the copy
    fans out of the same joint and fills the gap behind and below the hair. The torso column covers the other direction (head down)."""
    out = {}
    size, pivot = NECK_UNDER_SIZE, NECK_UNDER_PIVOT
    m = rest["parts"]["head"]["m"]
    lin = np.array([[m[0], m[2]], [m[1], m[3]]])
    ys, xs = np.mgrid[0:size[1], 0:size[0]]
    world = (lin @ np.stack([xs.ravel() + 0.5 - pivot[0], ys.ravel() + 0.5 - pivot[1]])).T + np.array(rest["joints"]["head"])
    torso = np.asarray(Image.open(PARTS / "torso.png").convert("RGBA"))
    inv = np.linalg.inv(tex_to_world(rest["parts"]["armor_torso"], (torso.shape[1], torso.shape[0])))
    q = (inv @ np.c_[world, np.ones(len(world))].T).T
    x, y = np.floor(q[:, 0]).astype(int), np.floor(q[:, 1]).astype(int)
    ok = (x >= 0) & (y >= 0) & (x < torso.shape[1]) & (y < NECK_UNDER_ROWS)
    # two texels inside the torso's outline in both damage states: never visible at rest, not even through rounding
    solid = ndimage.binary_erosion(torso[..., 3] >= 255, iterations=NECK_UNDER_TRIM, border_value=1)
    solid &= ndimage.binary_erosion(np.asarray(Image.open(PARTS / "torso_dmg.png").convert("RGBA"))[..., 3] >= 255, iterations=NECK_UNDER_TRIM, border_value=1)
    keep = np.zeros(len(world), bool)
    keep[ok] = solid[y[ok], x[ok]]
    # The copy and the head share a bone, so texels under opaque head can never show: run the neck up under the head's lower edge.
    # Without this overlap a one-texel line of background stays between the two.
    neck = keep.reshape(size[1], size[0])
    under_head = np.ones(neck.shape, bool)
    soft_head = np.ones(neck.shape, bool)
    for image in ("head.png", "head_half.png", "head_closed.png"):
        alpha = np.asarray(Image.open(PARTS / image).convert("RGBA"))[..., 3]
        hx, hy = xs - pivot[0] + HEAD_PIVOT[0], ys - pivot[1] + HEAD_PIVOT[1]
        valid = (hx >= 0) & (hy >= 0) & (hx < alpha.shape[1]) & (hy < alpha.shape[0])
        value = np.where(valid, alpha[np.clip(hy, 0, alpha.shape[0] - 1), np.clip(hx, 0, alpha.shape[1] - 1)], 0)
        under_head &= value >= 255
        soft_head &= value >= 64
    overlap = ndimage.binary_dilation(neck, np.ones((3, 3)), iterations=NECK_UNDER_OVERLAP) & under_head & ~neck
    # the soft edge of the head between the two (hidden at rest by the torso's own outermost texels or the head's half-opaque rim)
    torso_any = np.zeros(len(world), bool)
    torso_any[ok] = torso[y[ok], x[ok], 3] >= 128
    joined = np.pad(neck | overlap, 8)
    bridge = ndimage.binary_closing(joined, np.ones((3, 3)), iterations=4)[8:-8, 8:-8] & (torso_any.reshape(neck.shape) | soft_head) & ~neck & ~overlap
    overlap |= bridge
    for name, source in (("neck_under.png", "torso.png"), ("neck_under_n.png", "torso_n.png")):
        src = np.asarray(Image.open(PARTS / source).convert("RGBA"))
        rgba = np.zeros((len(world), 4), np.uint8)
        rgba[keep] = src[y[keep], x[keep]]
        Image.fromarray(dilate_fill(rgba.reshape(size[1], size[0], 4), overlap)).save(PARTS / name)
        out[name] = sha(PARTS / name)
    return {"texels": int(keep.sum()), "texels_under_head": int(overlap.sum()), "bone": "head", "z": -1, "files": out}


def register_neck_under() -> None:
    """Add the texture and the part to character.json once; the part goes last, so no existing part index moves."""
    path = ROOT / "art/characters/rin/character.json"
    raw = path.read_text(encoding="utf8")
    data = json.loads(raw)
    if "neck_under" in data["textures"]:
        return
    data["textures"]["neck_under"] = {"file": "parts/neck_under.png", "size": list(NECK_UNDER_SIZE), "pivot": [float(v) for v in NECK_UNDER_PIVOT],
                                      "note": "頸的底層（NE-222）：軀幹脖子的同一塊，掛在頭上；由 art_src/characters/rin_neck_waist_underlap/build.py 產生"}
    data["parts"].append({"name": "neck_under", "texture": "neck_under", "bone": "head", "z": -1})
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + ("\n" if raw.endswith("\n") else ""), encoding="utf8", newline="\n")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rest", required=True)
    ap.add_argument("--check", action="store_true", help="rebuild into memory from before/ and compare with the shipped PNGs")
    args = ap.parse_args()
    rest = json.loads(Path(args.rest).read_text(encoding="utf8"))
    BEFORE.mkdir(exist_ok=True)
    for files in JOBS.values():
        for name in files:
            if not (BEFORE / name).exists():
                (BEFORE / name).write_bytes((PARTS / name).read_bytes())
    if args.check:
        shipped = {n: sha(PARTS / n) for files in JOBS.values() for n in files} | {n: sha(PARTS / n) for n in ("neck_under.png", "neck_under_n.png")}
        report = build(rest)
        report["neck_under"] = build_neck_under(rest)
        same = all(sha(PARTS / n) == shipped[n] for n in shipped)
        print("reproducible" if same else "MISMATCH", json.dumps(report, indent=1))
        raise SystemExit(0 if same else 1)
    report = build(rest)
    report["neck_under"] = build_neck_under(rest)
    register_neck_under()
    (HERE / "report.json").write_text(json.dumps(report, indent=1) + "\n", encoding="utf8", newline="\n")
    print(json.dumps(report, indent=1))


if __name__ == "__main__":
    main()
