#!/usr/bin/env python3
"""Bake a backing plate under a joint so a bent joint never opens a seam crack between its two parts.

When a rig bends far (kneel, half squat, rising) the soft edges of two parts that meet at a joint can
part by a pixel: the head's lower-back edge against the collar, the boot end against the foot. The joint
audit counts that crack as a real gap. The plate is a separate part on the parent's bone, drawn under
both parts. It stays --inset pixels inside the rest-pose silhouette of the two parts and at most --grow
pixels past the parent's own edge (enough to reach across the seam), so when the child turns it can
show at most as that thin band; each pixel copies the nearest opaque colour of the rest-pose composite,
so a crack shows the cloth, skin or boot beside it.

Usage: python tools/joint_backing_plate.py <character.json> --parent=<texture> --child=<texture>
           --chain=<bone>[,<bone>...] --out=<name> [--reach=90] [--inset=3] [--grow=8]
--chain lists the bones from the parent's bone to the child's bone (their rest offsets are summed),
e.g. neck: --parent=torso --child=head --chain=neck,head; ankle: --parent=leg_lower --child=foot --chain=foot_front.
Writes <name>.png and <name>_n.png next to the parent texture and prints their size and pivot (on the parent's bone).
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1]


def main(argv: list[str]) -> int:
    args = {a.split("=", 1)[0]: a.split("=", 1)[1] for a in argv[1:] if a.startswith("--") and "=" in a}
    skin_path = Path(argv[0])
    skin = json.loads(skin_path.read_text(encoding="utf-8"))
    rig = json.loads((ROOT / skin["rig"].replace("res://", "")).read_text(encoding="utf-8"))
    bones = {b["name"]: np.array(b["pos"], np.float32) for b in rig["bones"]}
    scale = float(skin["texture_scale"])
    tex, base = skin["textures"], skin_path.parent
    parent_def, child_def = tex[args["--parent"]], tex[args["--child"]]
    parent_path = base / parent_def["file"]
    parent = np.array(Image.open(parent_path).convert("RGBA")).astype(np.float32)
    child = np.array(Image.open(base / child_def["file"]).convert("RGBA")).astype(np.float32)
    pp, cp = np.array(parent_def["pivot"], np.float32), np.array(child_def["pivot"], np.float32)
    joint = pp + sum((bones[b] for b in args["--chain"].split(",")), np.zeros(2, np.float32)) / scale
    h, w = parent.shape[:2]
    # Rest-pose composite (parent, then child over it) on a canvas padded to hold the child.
    pad = int(max(child.shape[:2]))
    comp = np.zeros((h + 2 * pad, w + 2 * pad, 4), np.float32)
    comp[pad:pad + h, pad:pad + w] = parent
    cx, cy = np.round(joint - cp).astype(int) + pad
    ch, cw = child.shape[:2]
    a = child[..., 3:4] / 255.0
    region = comp[cy:cy + ch, cx:cx + cw]
    region[..., :3] = child[..., :3] * a + region[..., :3] * (1 - a)
    region[..., 3:4] = child[..., 3:4] + region[..., 3:4] * (1 - a)
    inset, grow, reach = int(args.get("--inset", 3)), int(args.get("--grow", 8)), float(args.get("--reach", 90))
    gy, gx = np.mgrid[0:comp.shape[0], 0:comp.shape[1]]
    own = np.zeros(comp.shape[:2], bool)
    own[pad:pad + h, pad:pad + w] = parent[..., 3] > 127
    plate = ndimage.binary_erosion(comp[..., 3] > 127, iterations=inset) & ndimage.binary_dilation(own, iterations=grow)
    plate &= (gx - joint[0] - pad) ** 2 + (gy - joint[1] - pad) ** 2 <= reach * reach
    if not plate.any():
        print("parent has no silhouette within reach of the joint", joint.tolist(), file=sys.stderr)
        return 1
    opaque = comp[..., 3] > 250
    _, (iy, ix) = ndimage.distance_transform_edt(~opaque, return_indices=True)
    rows, cols = np.where(plate.any(1))[0], np.where(plate.any(0))[0]
    # Crop to the plate, widened to keep the parent's pivot (the bone origin) on the canvas.
    px, py = int(np.floor(pp[0])) + pad, int(np.floor(pp[1])) + pad
    y0, y1 = min(rows[0] - 1, py), max(rows[-1] + 2, py + 2)
    x0, x1 = min(cols[0] - 1, px), max(cols[-1] + 2, px + 2)
    crop = (slice(y0, y1), slice(x0, x1))
    out = np.zeros((y1 - y0, x1 - x0, 4), np.uint8)
    out[..., :3] = np.clip(comp[iy, ix, :3][crop], 0, 255).astype(np.uint8)
    out[..., 3] = plate[crop].astype(np.uint8) * 255
    normal = np.zeros_like(out)
    normal[..., :3] = (128, 128, 255)
    normal[..., 3] = out[..., 3]
    # The plate hangs on the parent's bone: its pivot is the parent's pivot in the cropped canvas.
    pivot = [round(float(pp[0] + pad - x0), 2), round(float(pp[1] + pad - y0), 2)]
    dest = parent_path.parent / f"{args['--out']}.png"
    Image.fromarray(out).save(dest, optimize=True)
    Image.fromarray(normal).save(dest.with_name(f"{args['--out']}_n.png"), optimize=True)
    print(json.dumps({"file": dest.name, "size": [out.shape[1], out.shape[0]], "pivot": pivot}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
