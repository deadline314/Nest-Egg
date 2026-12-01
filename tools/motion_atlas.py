"""Motion atlas analysis (NE-535): rasterize every sampled frame from the parts' real textures and flag poses that read wrong.

    python tools/motion_atlas.py analyze --data D:/NestEggMotionAtlas/data --out D:/NestEggMotionAtlas/results.jsonl [--jobs 3]
    python tools/motion_atlas.py report  --results D:/NestEggMotionAtlas/results.jsonl --out D:/NestEggMotionAtlas/report.md
    python tools/motion_atlas.py render  --data <file.jsonl> --line N --out frame.png [--scale 3]   (debug: colour raster of one sample)
    python tools/motion_atlas.py controls --results <results of --mode=controls>                   (every broken control must be caught)

Input comes from tools/motion_atlas.gd (headless Godot). Each sample lists every visible part with its texture, its texture-to-world
transform (sprites) or its deformed vertices and UVs (meshes), its draw order, and every bone's world position and axis.
Checks and where their thresholds come from are documented in design/12-cast-redraw/MOTION_ATLAS.md.
"""
from __future__ import annotations

import argparse
import json
import math
import sys
from collections import Counter, defaultdict
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
GROUPS = ["head", "torso", "arm_f", "arm_b", "leg_f", "leg_b"]
GI = {g: i for i, g in enumerate(GROUPS)}
MAX_CANVAS = 360          # raster size of the longer side (pixels)
ALPHA = 0.5
# Joint limits in degrees: AAOS normal range of motion (Greene & Heckman 1994, "The Clinical Measurement of Joint Motion")
# plus PROJECTION_TOL for a 3D limb drawn in 2D (out-of-plane rotation changes the apparent angle).
PROJECTION_TOL = 10.0
ROM = {
    "shoulder_flex": 180.0, "shoulder_ext": 60.0,
    "elbow_flex": 150.0, "elbow_hyper": 5.0,
    "hip_flex": 120.0, "hip_ext": 30.0,
    "knee_flex": 135.0, "knee_hyper": 5.0,
    # weight-bearing dorsiflexion (knee over toes, lunge test) reaches ~40-45 deg, well past the 20 deg non-weight-bearing value
    "ankle_dorsi": 45.0, "ankle_plantar": 50.0,
    "neck": 45.0,
    "trunk_flex": 80.0, "trunk_ext": 25.0,
}
SLR_HIP = 90.0            # straight-leg raise: hip flexion above this with the knee straight (< 20 deg) needs unusual hamstrings
# Dempster segment masses (Winter, Biomechanics and Motor Control of Human Movement, table 4.1): fraction of body mass and
# centre-of-mass position from the proximal joint along the segment.
SEGMENTS = [  # (proximal bone, distal bone, mass, com fraction)
    ("hip", "neck", 0.497, 0.5), ("neck", "head", 0.081, 1.0),
    ("arm_front_upper", "arm_front_lower", 0.028, 0.436), ("arm_front_lower", "hand_front", 0.016, 0.43), ("hand_front", "hand_front", 0.006, 0.0),
    ("arm_back_upper", "arm_back_lower", 0.028, 0.436), ("arm_back_lower", "hand_back", 0.016, 0.43), ("hand_back", "hand_back", 0.006, 0.0),
    ("leg_front_upper", "leg_front_lower", 0.100, 0.433), ("leg_front_lower", "foot_front", 0.0465, 0.433), ("foot_front", "foot_front", 0.0145, 0.0),
    ("leg_back_upper", "leg_back_lower", 0.100, 0.433), ("leg_back_lower", "foot_back", 0.0465, 0.433), ("foot_back", "foot_back", 0.0145, 0.0),
]
STATIC_POSES = {"stand", "crouch", "stoop", "half_squat", "low_kneel", "kneel", "double_kneel", "idle"}
FREE_POSES = {"lie", "carried", "sit", "lean", "rest"}
HAND_TO_HEAD = {"rub_eyes", "scratch_head", "touch_headset", "think", "cover_head", "hair_sweep", "rub_neck", "adjust_collar", "phone_call",
                "chin_up", "flinch", "yawn", "cough", "glance"}

_textures: dict[str, tuple[np.ndarray, np.ndarray]] = {}


def texture(path: str) -> tuple[np.ndarray, np.ndarray]:
    if path not in _textures:
        file = ROOT / path.replace("res://", "")
        img = Image.open(file).convert("RGBA")
        arr = np.asarray(img)
        _textures[path] = (arr[..., 3].astype(np.float32) / 255.0, arr[..., :3])
    return _textures[path]


# ------------------------------------------------------------------------------------------------ raster

def part_bounds(part: dict) -> np.ndarray:
    if "m" in part:
        a, b, c, d, ox, oy = part["m"]
        w, h = part["r"][2], part["r"][3]
        corners = np.array([[0, 0], [w, 0], [w, h], [0, h]], dtype=np.float64)
        return np.stack([corners[:, 0] * a + corners[:, 1] * c + ox, corners[:, 0] * b + corners[:, 1] * d + oy], 1)
    return np.asarray(part["v"], dtype=np.float64).reshape(-1, 2)


class Canvas:
    def __init__(self, actors: list[dict], max_side: int = MAX_CANVAS, scale: float | None = None):
        pts = [part_bounds(p) for a in actors for p in a["parts"]]
        pts = np.concatenate(pts) if pts else np.zeros((1, 2))
        lo, hi = pts.min(0) - 2, pts.max(0) + 2
        self.k = scale if scale else min(4.0, max_side / max(1.0, float((hi - lo).max())))
        self.origin = lo
        self.w = int(math.ceil((hi[0] - lo[0]) * self.k)) + 1
        self.h = int(math.ceil((hi[1] - lo[1]) * self.k)) + 1

    def to_px(self, world: np.ndarray) -> np.ndarray:
        return (world - self.origin) * self.k


def raster_part(part: dict, cv: Canvas, rgb: np.ndarray | None = None) -> np.ndarray:
    """Boolean coverage of one part on the canvas (alpha >= ALPHA). Paints colour into rgb when given."""
    alpha, colour = texture(part["t"])
    th, tw = alpha.shape
    sx, sy = tw / part["ts"][0], th / part["ts"][1]
    mask = np.zeros((cv.h, cv.w), bool)
    if "m" in part:
        a, b, c, d, ox, oy = part["m"]
        k = cv.k
        A = np.array([[a * k, c * k], [b * k, d * k]])
        t = (np.array([ox, oy]) - cv.origin) * k
        det = np.linalg.det(A)
        if abs(det) < 1e-9:
            return mask
        inv = np.linalg.inv(A)
        box = cv.to_px(part_bounds(part))
        x0, y0 = np.floor(box.min(0)).astype(int)
        x1, y1 = np.ceil(box.max(0)).astype(int)
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, cv.w), min(y1, cv.h)
        if x1 <= x0 or y1 <= y0:
            return mask
        ys, xs = np.mgrid[y0:y1, x0:x1]
        px = np.stack([xs + 0.5 - t[0], ys + 0.5 - t[1]], -1) @ inv.T
        rx, ry, fw, fh = part["r"]
        u, v = px[..., 0], px[..., 1]
        inside = (u >= 0) & (v >= 0) & (u < fw) & (v < fh)
        if part["fl"][0]:
            u = fw - u
        if part["fl"][1]:
            v = fh - v
        su = np.clip(((rx + u) * sx).astype(int), 0, tw - 1)
        sv = np.clip(((ry + v) * sy).astype(int), 0, th - 1)
        hit = inside & (alpha[sv, su] >= ALPHA)
        mask[y0:y1, x0:x1] = hit
        if rgb is not None:
            rgb[y0:y1, x0:x1][hit] = colour[sv, su][hit]
        return mask
    verts = cv.to_px(np.asarray(part["v"], np.float64).reshape(-1, 2))
    uvs = np.asarray(part["uv"], np.float64).reshape(-1, 2)
    tri = np.asarray(part["tri"], int).reshape(-1, 3)
    for i0, i1, i2 in tri:
        p0, p1, p2 = verts[i0], verts[i1], verts[i2]
        m = np.array([p1 - p0, p2 - p0]).T
        det = np.linalg.det(m)
        if abs(det) < 1e-9:
            continue
        inv = np.linalg.inv(m)
        lo = np.floor(np.minimum(np.minimum(p0, p1), p2)).astype(int)
        hi = np.ceil(np.maximum(np.maximum(p0, p1), p2)).astype(int)
        x0, y0 = max(lo[0], 0), max(lo[1], 0)
        x1, y1 = min(hi[0] + 1, cv.w), min(hi[1] + 1, cv.h)
        if x1 <= x0 or y1 <= y0:
            continue
        ys, xs = np.mgrid[y0:y1, x0:x1]
        rel = np.stack([xs + 0.5 - p0[0], ys + 0.5 - p0[1]], -1) @ inv.T
        l1, l2 = rel[..., 0], rel[..., 1]
        inside = (l1 >= -1e-6) & (l2 >= -1e-6) & (l1 + l2 <= 1 + 1e-6)
        uv = uvs[i0] + l1[..., None] * (uvs[i1] - uvs[i0]) + l2[..., None] * (uvs[i2] - uvs[i0])
        su = np.clip((uv[..., 0] * sx).astype(int), 0, tw - 1)
        sv = np.clip((uv[..., 1] * sy).astype(int), 0, th - 1)
        hit = inside & (alpha[sv, su] >= ALPHA)
        mask[y0:y1, x0:x1] |= hit
        if rgb is not None:
            rgb[y0:y1, x0:x1][hit] = colour[sv, su][hit]
    return mask


def rasterize(actors: list[dict], cv: Canvas):
    """Per actor and group: full coverage masks; plus the composite id map in real draw order (later on top)."""
    full = [[np.zeros((cv.h, cv.w), bool) for _ in GROUPS] for _ in actors]
    order = []
    for ai, actor in enumerate(actors):
        for part in actor["parts"]:
            try:
                mask = raster_part(part, cv)
            except (OSError, ValueError, IndexError):
                continue
            g = GI.get(part["g"], 1)
            full[ai][g] |= mask
            order.append((tuple(part["z"]), ai, g, mask))
    order.sort(key=lambda item: item[0])
    comp = np.zeros((cv.h, cv.w), np.int16)
    for _z, ai, g, mask in order:
        comp[mask] = ai * 8 + g + 1
    return full, comp


# ------------------------------------------------------------------------------------------------ joints

def normalized(actor: dict) -> dict[str, tuple[np.ndarray, np.ndarray, float]]:
    """Bones in a frame where the character faces right (mirror x when the rig is flipped)."""
    s = -1.0 if actor["flip"] else 1.0
    return {name: (np.array([b[0] * s, b[1]]), np.array([b[2] * s, b[3]]), b[4]) for name, b in actor["bones"].items()}


def signed(a: np.ndarray, b: np.ndarray) -> float:
    """Signed angle from a to b in degrees, screen coordinates (y down): positive = clockwise on screen."""
    return math.degrees(math.atan2(a[0] * b[1] - a[1] * b[0], a[0] * b[0] + a[1] * b[1]))


def joint_angles(actor: dict) -> dict[str, float]:
    """Anatomical angles (degrees) in the right-facing frame. Hinges come from bone positions; ankle, wrist and neck from
    rotation relative to rest (the rest pose is the neutral standing pose of each rig)."""
    b = normalized(actor)
    out: dict[str, float] = {}
    need = ["hip", "chest", "neck", "head"]
    if not all(n in b for n in need):
        return out
    trunk = b["neck"][0] - b["hip"][0]
    down = -trunk / (np.linalg.norm(trunk) + 1e-9)
    for side in ("front", "back"):
        su, sl, sh = f"arm_{side}_upper", f"arm_{side}_lower", f"hand_{side}"
        if su in b and sl in b and sh in b:
            upper, fore = b[sl][0] - b[su][0], b[sh][0] - b[sl][0]
            flex = -signed(down, upper)          # arm swinging forward (toward +x) from hanging = flexion
            out[f"shoulder_{side}"] = flex
            bend = signed(upper, fore)           # elbow flexion turns the forearm anticlockwise on screen
            out[f"elbow_{side}"] = -bend
        tu, tl, tf = f"leg_{side}_upper", f"leg_{side}_lower", f"foot_{side}"
        if tu in b and tl in b and tf in b:
            thigh, shin = b[tl][0] - b[tu][0], b[tf][0] - b[tl][0]
            out[f"hip_{side}"] = -signed(down, thigh)
            out[f"knee_{side}"] = signed(thigh, shin)  # knee flexion turns the shin clockwise on screen
            out[f"ankle_{side}"] = math.degrees(b[tf][2])
    out["neck"] = math.degrees(b["neck"][2] + b["head"][2])
    out["trunk"] = math.degrees(b["chest"][2])
    return out


def rom_flags(angles: dict[str, float]) -> list[tuple[str, float]]:
    """(problem, how far past the limit in degrees)."""
    tol = PROJECTION_TOL
    found = []

    def over(name: str, value: float, limit: float) -> None:
        if value > limit + tol:
            found.append((name, value - limit - tol))

    for side in ("front", "back"):
        if f"shoulder_{side}" in angles:
            s = angles[f"shoulder_{side}"]
            over("rom_shoulder", s, ROM["shoulder_flex"])
            over("rom_shoulder", -s, ROM["shoulder_ext"])
            e = angles[f"elbow_{side}"]
            over("rom_elbow_hyper", -e, ROM["elbow_hyper"])
            over("rom_elbow_flex", e, ROM["elbow_flex"])
        if f"hip_{side}" in angles:
            h, k = angles[f"hip_{side}"], angles[f"knee_{side}"]
            over("rom_hip", h, ROM["hip_flex"])
            over("rom_hip", -h, ROM["hip_ext"])
            over("rom_knee_hyper", -k, ROM["knee_hyper"])
            over("rom_knee_flex", k, ROM["knee_flex"])
            if abs(k) < 20.0:
                over("rom_straight_leg_raise", h, SLR_HIP)
            # Foot rotation relative to the shin, from the rig's neutral standing pose. Dorsiflexion turns the toes up
            # (anticlockwise on screen for a right-facing foot); the sign follows the bone's local rotation.
            a = angles[f"ankle_{side}"]
            over("rom_ankle", -a, ROM["ankle_dorsi"])
            over("rom_ankle", a, ROM["ankle_plantar"])
    if "neck" in angles:
        over("rom_neck", abs(angles["neck"]), ROM["neck"])
        over("rom_trunk", angles["trunk"], ROM["trunk_flex"])
        over("rom_trunk", -angles["trunk"], ROM["trunk_ext"])
    return found


def com_x(actor: dict) -> float | None:
    b = actor["bones"]
    total, acc = 0.0, 0.0
    for prox, dist, mass, frac in SEGMENTS:
        if prox not in b or dist not in b:
            continue
        x = b[prox][0] + (b[dist][0] - b[prox][0]) * frac
        acc += x * mass
        total += mass
    return acc / total if total > 0 else None


# ------------------------------------------------------------------------------------------------ checks

def analyze_sample(sample: dict) -> dict:
    actors = sample["actors"]
    cv = Canvas(actors)
    full, comp = rasterize(actors, cv)
    flags: list[tuple[str, float, str]] = []  # (problem, severity 0..1+, actor id)
    k = cv.k
    seq = sample.get("seq", "")
    gesture = seq.split(":", 1)[1] if seq.startswith(("gesture:", "loop:", "action:")) else ""
    for ai, actor in enumerate(actors):
        masks = full[ai]
        area = [int(m.sum()) for m in masks]
        visible = [int((comp == ai * 8 + g + 1).sum()) for g in range(len(GROUPS))]
        body = np.logical_or.reduce(masks)
        if not body.any():
            continue
        ys = np.nonzero(body.any(1))[0]
        height_px = ys[-1] - ys[0] + 1
        pose = str(actor.get("pose", ""))
        aid = actor["id"]
        # one leg hides the other: the far leg is almost entirely behind the near one
        seated = pose in FREE_POSES or seq.split(":")[-1] in FREE_POSES or "sit" in seq.split(":")[-1].split(">")[-1:]
        if area[GI["leg_b"]] > 30 and area[GI["leg_f"]] > 30 and not seated:  # 側坐、躺：一條腿蓋住另一條是正常的
            hidden = 1.0 - visible[GI["leg_b"]] / area[GI["leg_b"]]
            if hidden > 0.85:
                flags.append(("one_leg_visible", hidden, aid))
        # draw order inside one body
        def layer(top: str, under: str, problem: str) -> None:
            ov = masks[GI[top]] & masks[GI[under]]
            n = int(ov.sum())
            if n > 25:
                wrong = float((comp[ov] == ai * 8 + GI[top] + 1).mean())
                if wrong > 0.5:
                    flags.append((problem, wrong, aid))
        layer("arm_b", "torso", "far_arm_in_front")
        layer("leg_b", "leg_f", "far_leg_in_front")
        ov = masks[GI["arm_f"]] & masks[GI["torso"]]
        if ov.sum() > 25:
            hidden = float((comp[ov] == ai * 8 + GI["torso"] + 1).mean())
            if hidden > 0.5:
                flags.append(("near_arm_behind_body", hidden, aid))
        # own limbs over the face
        head = masks[GI["head"]]
        if area[GI["head"]] > 20:
            for limb in ("arm_f", "arm_b"):
                over = head & (comp == ai * 8 + GI[limb] + 1)
                share = over.sum() / area[GI["head"]]
                if share > 0.25 and gesture not in HAND_TO_HEAD:
                    flags.append(("hand_in_face", float(share), aid))
            for limb in ("leg_f", "leg_b"):
                share = (head & masks[GI[limb]]).sum() / area[GI["head"]]
                if share > 0.1 and pose not in FREE_POSES:
                    flags.append(("leg_through_head", float(share), aid))
        # ground contact (grounded samples only)
        grounded = sample.get("grounded", True) and pose not in FREE_POSES and not pose.startswith(("death", "jump", "fall", "dash"))
        ground_px = (actor["ground"] - cv.origin[1]) * k
        lowest = ys[-1] + 1
        if grounded:
            gap = (ground_px - lowest) / k
            if gap > 1.5:
                flags.append(("floating", gap / 10.0, aid))
            sink = (lowest - ground_px) / k
            if sink > 3.0:
                flags.append(("sinking", sink / 10.0, aid))
        # centre of mass over the support (standing, crouching, kneeling holds and cutscene stills)
        static = sample.get("cat") in ("pose", "overlay", "gesture", "loop", "control") or seq in ("idle", "crouch", "block", "stop") or (
            sample.get("cat") == "cutscene" and pose in STATIC_POSES)
        if grounded and static and seq.split(":")[-1] not in FREE_POSES:
            band = body[max(0, int(lowest - 2 * k)):int(lowest), :]
            cols = np.nonzero(band.any(0))[0]
            cx = com_x(actor)
            if cols.size and cx is not None:
                cpx = (cx - cv.origin[0]) * k
                margin = 0.05 * height_px
                off = max(cols[0] - margin - cpx, cpx - cols[-1] - margin, 0.0)
                if off > 0:
                    flags.append(("com_off_support", off / height_px * 5.0, aid))
        for problem, excess in rom_flags(joint_angles(actor)):
            flags.append((problem, excess / 30.0, aid))
    # two actors: one body cannot be both in front of and behind another; a face should not be covered by someone else
    for ai in range(len(actors)):
        for bi in range(ai + 1, len(actors)):
            a_body = np.logical_or.reduce(full[ai])
            b_body = np.logical_or.reduce(full[bi])
            ov = a_body & b_body
            n = int(ov.sum())
            if n > 40:
                top = comp[ov]
                a_top = int(((top >= ai * 8 + 1) & (top <= ai * 8 + 8)).sum())
                b_top = int(((top >= bi * 8 + 1) & (top <= bi * 8 + 8)).sum())
                mixed = min(a_top, b_top) / n
                if mixed > 0.15 and min(a_top, b_top) > 40:
                    flags.append(("depth_interleaved", mixed * 2.0, f"{actors[ai]['id']}+{actors[bi]['id']}"))
            for x, y in ((ai, bi), (bi, ai)):
                head = full[y][GI["head"]]
                if head.sum() > 20:
                    covered = head & (comp >= x * 8 + 1) & (comp <= x * 8 + 8)
                    share = covered.sum() / head.sum()
                    if share > 0.3 and not actors[x].get("busy"):
                        flags.append(("face_covered_by_other", float(share), f"{actors[x]['id']}>{actors[y]['id']}"))
    return {"flags": flags, "k": cv.k}


def _work(args: tuple[str, int, str]) -> list[dict]:
    path, index, line = args
    sample = json.loads(line)
    if sample.get("kind") != "sample":
        return [sample | {"file": path, "line": index}]
    result = analyze_sample(sample)
    return [{"kind": "result", "file": path, "line": index, "seq": sample.get("seq"), "cat": sample.get("cat"),
             "char": sample.get("char") or "+".join(a["skin"] for a in sample["actors"]), "facing": sample.get("facing"),
             "scene": sample.get("scene"), "where": sample.get("where"), "f": sample.get("f"),
             "actors": [a["id"] for a in sample["actors"]], "flags": result["flags"]}]


def iter_lines(data: Path):
    for file in sorted(data.glob("*.jsonl")):
        with file.open(encoding="utf8") as handle:
            for index, line in enumerate(handle):
                if line.strip():
                    yield (str(file), index, line)


def cmd_analyze(args) -> None:
    out = Path(args.out)
    count = 0
    with out.open("w", encoding="utf8") as sink, Pool(args.jobs) as pool:
        for rows in pool.imap(_work, iter_lines(Path(args.data)), chunksize=8):
            for row in rows:
                sink.write(json.dumps(row, ensure_ascii=False) + "\n")
                count += 1
    print(f"analyzed {count} lines -> {out}")


# ------------------------------------------------------------------------------------------------ report

PROBLEM_NAMES = {
    "one_leg_visible": "只看得到一條腿", "far_arm_in_front": "遠側手臂畫在身體前面", "far_leg_in_front": "遠側腿畫在近側腿前面",
    "near_arm_behind_body": "近側手臂被身體蓋住", "hand_in_face": "手臂蓋在自己臉上", "leg_through_head": "腿穿過頭",
    "floating": "腳離地懸空", "sinking": "陷進地面", "com_off_support": "重心不在支撐上",
    "rom_shoulder": "肩超出可動範圍", "rom_elbow_hyper": "手肘反折", "rom_elbow_flex": "手肘彎過頭",
    "rom_hip": "髖超出可動範圍", "rom_knee_hyper": "膝反折", "rom_knee_flex": "膝彎過頭", "rom_straight_leg_raise": "直膝抬腿過高",
    "rom_ankle": "腳掌方向和小腿對不上", "rom_neck": "頸彎過頭", "rom_trunk": "腰彎過頭",
    "depth_interleaved": "兩人前後交錯（一個人同時在另一人前後）", "face_covered_by_other": "臉被別人蓋住", "pop": "單格跳動",
}
CAT_NAMES = {"locomotion": "移動", "combat": "戰鬥狀態", "air": "空中", "action": "專屬動作", "death": "倒下", "melee": "主角近戰",
             "transition": "NPC 姿勢切換", "pose": "NPC 停住的姿勢", "overlay": "說話／聆聽／揮手", "loop": "工作循環", "gesture": "手勢",
             "cutscene": "過場", "control": "對照"}


def load_results(path: Path):
    rows, seqs = [], []
    with path.open(encoding="utf8") as handle:
        for line in handle:
            row = json.loads(line)
            (rows if row.get("kind") == "result" else seqs).append(row)
    return rows, [s for s in seqs if s.get("kind") == "seq"]


def cmd_report(args) -> None:
    rows, seqs = load_results(Path(args.results))
    rows = [r for r in rows if r["cat"] != "control"]
    by_cat: dict[str, list] = defaultdict(list)
    by_char: dict[tuple, list] = defaultdict(list)
    problem_count = Counter()
    for r in rows:
        kinds = {f[0] for f in r["flags"]}
        by_cat[r["cat"]].append(kinds)
        by_char[(r["char"], r["cat"])].append(kinds)
        problem_count.update(kinds)
    pops = [s for s in seqs if s.get("pops", 0) > 0 and s.get("cat") != "control"]
    lines = [f"# 動作圖譜結果（{len(rows)} 個取樣影格）", ""]
    flagged = sum(1 for r in rows if r["flags"])
    lines.append(f"有任何一項問題的影格：{flagged}／{len(rows)}（{flagged / max(1, len(rows)) * 100:.1f}%）")
    lines.append(f"有單格跳動的段落：{len(pops)}／{len([s for s in seqs if s.get('cat') != 'control'])}")
    lines += ["", "## 依動作類別", "", "| 類別 | 影格 | 有問題 | " + " | ".join(PROBLEM_NAMES[p] for p, _ in problem_count.most_common(8)) + " |",
              "|---|---|---|" + "---|" * min(8, len(problem_count))]
    top = [p for p, _ in problem_count.most_common(8)]
    for cat, items in sorted(by_cat.items(), key=lambda kv: -len(kv[1])):
        n = len(items)
        bad = sum(1 for s in items if s)
        cells = [f"{sum(1 for s in items if p in s) / n * 100:.0f}%" for p in top]
        lines.append(f"| {CAT_NAMES.get(cat, cat)} | {n} | {bad / n * 100:.0f}% | " + " | ".join(cells) + " |")
    lines += ["", "## 依問題", "", "| 問題 | 影格 | 比例 |", "|---|---|---|"]
    for p, c in problem_count.most_common():
        lines.append(f"| {PROBLEM_NAMES.get(p, p)} | {c} | {c / max(1, len(rows)) * 100:.1f}% |")
    lines += ["", "## 依角色 × 類別（有問題的影格比例）", "", "| 角色 | 類別 | 影格 | 有問題 | 最多的問題 |", "|---|---|---|---|---|"]
    for (char, cat), items in sorted(by_char.items()):
        n = len(items)
        bad = sum(1 for s in items if s)
        common = Counter(k for s in items for k in s).most_common(2)
        lines.append(f"| {char} | {CAT_NAMES.get(cat, cat)} | {n} | {bad / n * 100:.0f}% | " + "、".join(f"{PROBLEM_NAMES.get(p, p)} {c}" for p, c in common) + " |")
    Path(args.out).write_text("\n".join(lines) + "\n", encoding="utf8")
    worst = sorted(rows, key=lambda r: -sum(min(2.0, f[1]) for f in r["flags"]))
    picked, seen = [], set()
    for r in worst:
        key = (r["char"], r["seq"], r.get("scene"))
        if key in seen or not r["flags"]:
            continue
        seen.add(key)
        picked.append(r)
        if len(picked) >= args.worst:
            break
    Path(args.out).with_suffix(".worst.json").write_text(json.dumps(picked, ensure_ascii=False, indent=1), encoding="utf8")
    print(f"report -> {args.out}; flagged {flagged}/{len(rows)}; worst {len(picked)}")


def cmd_controls(args) -> None:
    rows, seqs = load_results(Path(args.results))
    expect = {"base": set(), "ankle": {"rom_ankle"}, "elbow_reverse": {"rom_elbow_hyper"}, "knee_reverse": {"rom_knee_hyper"},
              "legs_merge": {"one_leg_visible"}, "far_arm_front": {"far_arm_in_front"}, "hand_face": {"hand_in_face"},
              "float": {"floating"}, "sink": {"sinking"}, "com": {"com_off_support"}, "pair": {"depth_interleaved"}}
    seen: dict[str, set] = defaultdict(set)
    for r in rows:
        seen[r["seq"].split(":", 1)[1]].update(f[0] for f in r["flags"])
    for s in seqs:
        if s["seq"] == "control:pop" and s["pops"] > 0:
            seen["pop"].add("pop")
    expect["pop"] = {"pop"}
    failed = 0
    for control, want in expect.items():
        got = seen.get(control, set())
        ok = want <= got if want else not (got - {"pop"})
        failed += 0 if ok else 1
        print(f"{'OK ' if ok else 'MISS'} {control:14s} want={sorted(want)} got={sorted(got)}")
    print(f"controls failed={failed}")
    sys.exit(1 if failed else 0)


def cmd_render(args) -> None:
    with open(args.data, encoding="utf8") as handle:
        for index, line in enumerate(handle):
            if index == args.line:
                sample = json.loads(line)
                break
    actors = sample["actors"]
    cv = Canvas(actors, scale=args.scale)
    rgb = np.full((cv.h, cv.w, 3), 32, np.uint8)
    parts = sorted(((tuple(p["z"]), p) for a in actors for p in a["parts"]), key=lambda t: t[0])
    for _z, part in parts:
        raster_part(part, cv, rgb)
    Image.fromarray(rgb).save(args.out)
    print(f"{args.out} {cv.w}x{cv.h} k={cv.k:.2f}; flags={analyze_sample(sample)['flags']}")


# ------------------------------------------------------------------------------------------------ pose-model readback

JOINTS = {"shoulder": "arm_{}_upper", "elbow": "arm_{}_lower", "wrist": "hand_{}", "hip": "leg_{}_upper", "knee": "leg_{}_lower", "ankle": "foot_{}"}


def render_actor(actor: dict, height: int = 480) -> tuple[Image.Image, dict, float]:
    """One actor drawn from its real textures on a neutral background, plus where each rig joint lands in the picture."""
    probe = Canvas([actor], max_side=height)
    pad = int(height * 0.15)
    cv = Canvas([actor], scale=probe.k)
    cv.origin = cv.origin - pad / cv.k
    cv.w += 2 * pad
    cv.h += 2 * pad
    rgb = np.full((cv.h, cv.w, 3), 118, np.uint8)
    for _z, part in sorted(((tuple(p["z"]), p) for p in actor["parts"]), key=lambda t: t[0]):
        raster_part(part, cv, rgb)
    joints = {}
    for name, bone in JOINTS.items():
        for side in ("front", "back"):
            b = actor["bones"].get(bone.format(side))
            if b:
                joints[f"{name}_{side}"] = cv.to_px(np.array(b[:2])).tolist()
    return Image.fromarray(rgb), joints, cv.k


def cmd_readback_prep(args) -> None:
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    picked: dict[str, list] = defaultdict(list)
    for file in sorted(Path(args.data).glob(args.glob)):
        with file.open(encoding="utf8") as handle:
            for index, line in enumerate(handle):
                if '"kind":"sample"' not in line.replace(" ", ""):
                    continue
                picked[file.name].append((index, line))
    meta = {}
    for name, items in picked.items():
        by_char: dict[str, list] = defaultdict(list)
        for index, line in items:
            sample = json.loads(line)
            for ai, actor in enumerate(sample["actors"]):
                by_char[actor["skin"]].append((index, ai, sample.get("seq"), actor))
        for skin, entries in by_char.items():
            if args.chars and skin not in args.chars.split(","):
                continue
            step = max(1, len(entries) // args.per_char)
            for index, ai, seq, actor in entries[::step][: args.per_char]:
                image, joints, k = render_actor(actor)
                key = f"{skin.replace('/', '_')}_{name.split('.')[0]}_{index}_{ai}.png"
                image.save(out / key)
                body = np.array([v for v in joints.values()])
                meta[key] = {"skin": skin, "seq": seq, "file": name, "line": index, "actor": ai, "joints": joints, "flip": actor["flip"]}
    (out / "joints.json").write_text(json.dumps(meta, ensure_ascii=False), encoding="utf8")
    print(f"readback images: {len(meta)} -> {out}")


def cmd_readback_compare(args) -> None:
    meta = json.loads((Path(args.images) / "joints.json").read_text(encoding="utf8"))
    found = json.loads(Path(args.keypoints).read_text(encoding="utf8"))
    rows = []
    for key, info in meta.items():
        got = found.get(key)
        if got is None:
            continue
        j = info["joints"]
        if not got.get("people") or "points" not in got:
            rows.append((key, info, None, "nobody"))
            continue
        pts = got["points"]
        pts_j = np.array(list(j.values()))
        height = max(1.0, float((pts_j.max(0) - pts_j.min(0)).max()) * 1.15)  # body length along its longer side (lying poses too)
        best = None
        for front, back in (("left", "right"), ("right", "left")):
            errs = {}
            for name in JOINTS:
                for side, lr in (("front", front), ("back", back)):
                    if f"{name}_{side}" in j and f"{lr}_{name}" in pts:
                        errs[f"{name}_{side}"] = float(np.hypot(*(np.array(j[f"{name}_{side}"]) - np.array(pts[f"{lr}_{name}"])))) / height
            if errs and (best is None or np.mean(list(errs.values())) < np.mean(list(best.values()))):
                best = errs
        rows.append((key, info, best, ""))
    by_skin: dict[str, list] = defaultdict(list)
    for key, info, errs, why in rows:
        if errs is None:
            by_skin[info["skin"]].append((1.0, "nobody", key))
            continue
        worst_joint = max(errs, key=errs.get)
        by_skin[info["skin"]].append((float(np.mean(list(errs.values()))), worst_joint, key))
    lines = ["| 角色 | 張數 | 讀錯（平均誤差 > 0.10 身高或沒讀到人） | 平均誤差（身高） | 最常讀錯的關節 |", "|---|---|---|---|---|"]
    total, wrong = 0, 0
    for skin, items in sorted(by_skin.items()):
        bad = [i for i in items if i[0] > args.limit]
        total += len(items)
        wrong += len(bad)
        common = Counter(i[1] for i in bad).most_common(2)
        lines.append(f"| {skin} | {len(items)} | {len(bad)}（{len(bad) / len(items) * 100:.0f}%） | {np.mean([i[0] for i in items]):.3f} | "
                     + "、".join(f"{n} {c}" for n, c in common) + " |")
    lines.append(f"| 合計 | {total} | {wrong}（{wrong / max(1, total) * 100:.0f}%） | | |")
    Path(args.out).write_text("\n".join(lines) + "\n", encoding="utf8")
    worst = sorted((i for items in by_skin.values() for i in items), key=lambda t: -t[0])[:12]
    print("\n".join(lines))
    print("worst:", worst)


# ------------------------------------------------------------------------------------------------ contact sheets

def _sheet_job(job: tuple) -> str:
    title, out, rows, flagged = job
    from PIL import ImageDraw, ImageFont
    font = ImageFont.truetype("C:/Windows/Fonts/msjh.ttc", 13)
    tile_h, label_w = 170, 230
    rendered = []
    for label, samples in rows:
        tiles = []
        for key, sample in samples:
            actors = sample["actors"]
            cv = Canvas(actors, max_side=tile_h - 10)
            rgb = np.full((cv.h, cv.w, 3), 52, np.uint8)
            for _z, part in sorted(((tuple(p["z"]), p) for a in actors for p in a["parts"]), key=lambda t: t[0]):
                try:
                    raster_part(part, cv, rgb)
                except (OSError, ValueError, IndexError):
                    pass
            img = Image.fromarray(rgb)
            img = img.resize((max(1, int(img.width * (tile_h - 10) / img.height)), tile_h - 10))
            tile = Image.new("RGB", (img.width + 10, tile_h), (200, 40, 40) if key in flagged else (36, 40, 48))
            tile.paste(img, (5, 5))
            if key in flagged:
                ImageDraw.Draw(tile).text((6, 4), ",".join(sorted(flagged[key]))[:40], font=font, fill=(255, 230, 120))
            tiles.append(tile)
        rendered.append((label, tiles))
    width = label_w + max((sum(t.width for t in tiles) for _l, tiles in rendered), default=0)
    sheet = Image.new("RGB", (width, tile_h * len(rendered) + 30), (24, 26, 32))
    draw = ImageDraw.Draw(sheet)
    draw.text((8, 6), title, font=font, fill=(255, 255, 255))
    for r, (label, tiles) in enumerate(rendered):
        y = 30 + r * tile_h
        draw.text((8, y + tile_h // 2 - 8), label[:30], font=font, fill=(200, 210, 230))
        x = label_w
        for tile in tiles:
            sheet.paste(tile, (x, y))
            x += tile.width
    sheet.save(out, optimize=True)
    return out


def cmd_sheets(args) -> None:
    """Contact sheets: one per character (rigs, npc, melee) and one per cutscene, a few frames per sequence; flagged frames get a red
    frame and the problem names. Drawn from the real part textures without lighting (for browsing; judge real frames in Forward+)."""
    flagged: dict[tuple, set] = {}
    for line in open(args.results, encoding="utf8"):
        r = json.loads(line)
        if r.get("kind") == "result" and r["flags"]:
            flagged[(Path(r["file"]).name, r["line"])] = {f[0] for f in r["flags"]}
    # pass 1: which lines belong to which sheet row (only light fields are parsed); pass 2: load just the chosen lines
    index: dict[str, dict[str, list]] = defaultdict(lambda: defaultdict(list))
    for file in sorted(Path(args.data).glob("*.jsonl")):
        for number, line in enumerate(open(file, encoding="utf8")):
            head = json.loads(line)
            if head.get("kind") != "sample":
                continue
            if head.get("facing", 1) == -1 and not args.both_facings:
                continue
            owner = "cutscene_" + head["scene"] if head.get("cat") == "cutscene" else f"{head.get('char')}_{file.stem.split('_')[0]}"
            row = str(head.get("where") or head["seq"]).replace("場景 " + str(head.get("scene")), "").strip() if head.get("cat") == "cutscene" else head["seq"]
            index[owner][row].append((file.name, number))
    wanted: dict[str, set] = defaultdict(set)
    plan: dict[str, list] = {}
    for owner, seqs in index.items():
        rows = []
        for seq, keys in seqs.items():
            step = max(1, len(keys) // args.per_row)
            chosen = keys[::step][: args.per_row]
            rows.append((seq, chosen))
            for f, n in chosen:
                wanted[f].add(n)
        plan[owner] = rows
    loaded: dict[tuple, dict] = {}
    for file in sorted(Path(args.data).glob("*.jsonl")):
        need = wanted.get(file.name, set())
        for number, line in enumerate(open(file, encoding="utf8")):
            if number in need:
                loaded[(file.name, number)] = json.loads(line)
    groups = {owner: [(seq, [(k, loaded[k]) for k in keys]) for seq, keys in rows] for owner, rows in plan.items()}
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    jobs = []
    for owner, rows in groups.items():
        keys = {k for _seq, items in rows for k, _s in items}
        jobs.append((owner, str(out / f"{owner.replace('/', '_')}.png"), rows, {k: v for k, v in flagged.items() if k in keys}))
    with Pool(args.jobs) as pool:
        done = pool.map(_sheet_job, jobs, chunksize=1)
    links = "".join(f'<li><a href="{Path(p).name}">{Path(p).stem}</a></li>' for p in sorted(done))
    (out / "index.html").write_text(f"<!doctype html><meta charset=utf-8><title>Motion atlas</title><h1>動作圖譜</h1><ul>{links}</ul>", encoding="utf8")
    print(f"sheets: {len(done)} -> {out}")


def main() -> None:
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    a = sub.add_parser("analyze")
    a.add_argument("--data", required=True)
    a.add_argument("--out", required=True)
    a.add_argument("--jobs", type=int, default=3)
    r = sub.add_parser("report")
    r.add_argument("--results", required=True)
    r.add_argument("--out", required=True)
    r.add_argument("--worst", type=int, default=30)
    c = sub.add_parser("controls")
    c.add_argument("--results", required=True)
    d = sub.add_parser("render")
    d.add_argument("--data", required=True)
    d.add_argument("--line", type=int, required=True)
    d.add_argument("--out", required=True)
    d.add_argument("--scale", type=float, default=3.0)
    rp = sub.add_parser("readback-prep")
    rp.add_argument("--data", required=True)
    rp.add_argument("--glob", default="*.jsonl")
    rp.add_argument("--out", required=True)
    rp.add_argument("--per-char", type=int, default=24)
    rp.add_argument("--chars", default="")
    rc = sub.add_parser("readback-compare")
    rc.add_argument("--images", required=True)
    rc.add_argument("--keypoints", required=True)
    rc.add_argument("--out", required=True)
    rc.add_argument("--limit", type=float, default=0.10)
    sh = sub.add_parser("sheets")
    sh.add_argument("--data", required=True)
    sh.add_argument("--results", required=True)
    sh.add_argument("--out", required=True)
    sh.add_argument("--per-row", type=int, default=6)
    sh.add_argument("--jobs", type=int, default=3)
    sh.add_argument("--both-facings", action="store_true")
    args = ap.parse_args()
    {"sheets": cmd_sheets, "analyze": cmd_analyze, "report": cmd_report, "controls": cmd_controls, "render": cmd_render,
     "readback-prep": cmd_readback_prep, "readback-compare": cmd_readback_compare}[args.cmd](args)


if __name__ == "__main__":
    main()
