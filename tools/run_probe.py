"""Summarize tools/run_probe.gd output: torso lean, upper-body motion relative to the pelvis, pelvis bob, foot strike placement.

    python tools/run_probe.py <probe.json> [<probe2.json> ...]
Steady run = frames from 40 after the press to the release. L = leg length (hip to ankle, rig rest).
"""
import json
import math
import sys

import numpy as np


def summarize(path: str) -> dict:
    d = json.load(open(path, encoding="utf8"))
    L = d["leg_length"]
    f = d["frames"]
    idle, run = d["idle"], d["run"]
    steady = f[idle + 40: idle + run]
    start = f[idle: idle + 20]
    stop = f[idle + run: idle + run + 30]

    def rng(seq, key, axis=None):
        vals = np.array([s[key] if axis is None else s[key][axis] for s in seq], float)
        return float(vals.min()), float(vals.max())

    hip_y = np.array([s["hip"][1] for s in steady])
    out = {"L": round(L, 2)}
    out["lean_steady_deg"] = [round(v, 1) for v in rng(steady, "lean")]
    out["lean_start_max_deg"] = round(max(s["lean"] for s in start), 1)
    out["lean_stop_min_deg"] = round(min(s["lean"] for s in stop), 1)
    out["pelvis_tilt_range_deg"] = round(np.ptp([s["hip_rot"] for s in steady]), 1)
    out["pelvis_bob_px"] = round(float(np.ptp(hip_y)), 2)
    out["pelvis_bob_L"] = round(float(np.ptp(hip_y)) / L, 3)
    for key in ("head", "chest", "muzzle"):
        xs, ys = np.array([s[key][0] for s in steady]), np.array([s[key][1] for s in steady])
        out[f"{key}_vs_pelvis_px"] = {"x": round(float(np.ptp(xs)), 2), "y": round(float(np.ptp(ys)), 2)}
        # world vertical motion (pelvis bob + own motion)
        wy = ys + hip_y
        out[f"{key}_world_y_px"] = round(float(np.ptp(wy)), 2)
    # foot strike: the frame a foot becomes planted (world x stops moving, foot at its lowest)
    strikes, toe_offs = [], []
    for foot in ("foot_f", "foot_b"):
        ab = np.array([s[foot + "_abs"] for s in steady])
        rel = np.array([s[foot] for s in steady])
        vx = np.abs(np.diff(ab[:, 0]))
        planted = (vx < 0.9) & (ab[1:, 1] > ab[:, 1].max() - 0.6)
        for k in range(1, len(planted)):
            if planted[k] and not planted[k - 1]:
                strikes.append(rel[k + 1][0] / L)
            if planted[k - 1] and not planted[k]:
                toe_offs.append(rel[k][0] / L)
    out["foot_strike_ahead_of_pelvis_L"] = [round(min(strikes), 2), round(max(strikes), 2)] if strikes else None
    out["toe_off_behind_pelvis_L"] = [round(min(toe_offs), 2), round(max(toe_offs), 2)] if toe_offs else None
    # swing foot: highest point behind/under/ahead of the pelvis and the knee height
    for foot, knee in (("foot_f", "knee_f"),):
        rel = np.array([s[foot] for s in steady])
        heights = -rel[:, 1]
        k = int(np.argmax(heights))
        out["swing_foot_peak"] = {"x_L": round(rel[k][0] / L, 2), "above_pelvis_L": round(heights[k] / L, 2)}
        knee_rel = np.array([s[knee] for s in steady])
        out["knee_highest_above_pelvis_L"] = round(float((-knee_rel[:, 1]).max()) / L, 2)
    # joint angles of each leg from positions (facing-normalized, y down): hip joint -> knee -> ankle
    swing_knee, thigh_fwd, mid_knee, slide = [], [], [], []
    for side, foot in (("f", "foot_f"), ("b", "foot_b")):
        for k, s in enumerate(steady):
            hip_j, knee, ankle = np.array(s["thigh_" + side]), np.array(s["knee_" + side]), np.array(s[foot])
            thigh, shin = knee - hip_j, ankle - knee
            flex = math.degrees(math.atan2(thigh[0] * shin[1] - thigh[1] * shin[0], thigh @ shin))  # knee flexion turns the shin clockwise
            fwd = math.degrees(math.atan2(thigh[0], thigh[1]))  # thigh forward of straight down
            ab = s[foot + "_abs"]
            on_ground = ab[1] > max(t[foot + "_abs"][1] for t in steady) - 0.6
            if on_ground and abs(s[foot][0]) < 0.06 * L:
                mid_knee.append(flex)
            if not on_ground:
                swing_knee.append(flex)
            thigh_fwd.append(fwd)
            if on_ground and k > 0 and steady[k - 1][foot + "_abs"][1] > ab[1] - 0.6 and False:
                pass
        ab = np.array([s[foot + "_abs"] for s in steady])
        planted = ab[:, 1] > ab[:, 1].max() - 0.3
        run, start = 0.0, None
        for k in range(len(ab)):
            if planted[k] and start is None:
                start = ab[k][0]
            elif not planted[k] and start is not None:
                slide.append(abs(ab[k - 1][0] - start))
                start = None
    steps = []
    for side in ("f", "b"):
        prev = None
        for s in steady:
            th = np.array(s["knee_" + side]) - np.array(s["thigh_" + side])
            ang = math.degrees(math.atan2(th[0], th[1]))
            if prev is not None:
                steps.append(abs(ang - prev))
            prev = ang
    out["thigh_step_max_deg"] = round(max(steps), 1)
    out["swing_knee_max_deg"] = round(max(swing_knee), 1) if swing_knee else None
    out["thigh_forward_max_deg"] = round(max(thigh_fwd), 1)
    out["stance_mid_knee_deg"] = round(float(np.mean(mid_knee)), 1) if mid_knee else None
    out["planted_slide_px"] = round(max(slide), 2) if slide else None
    out["speed_px_s"] = round(float(np.mean([s["vx"] for s in steady])), 1)
    return out


if __name__ == "__main__":
    for p in sys.argv[1:]:
        print(p)
        print(json.dumps(summarize(p), ensure_ascii=False, indent=1))
