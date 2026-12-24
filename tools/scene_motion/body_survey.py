"""把 body_survey 的逐格紀錄整理成「哪一秒、誰、哪裡不自然」的清單（NE-635）。

用法：python tools/scene_motion/body_survey.py <紀錄資料夾> [--scene=id] [--kind=slip] [--all]
同一場中途換景、演員重新出場的那一格會被算成 pop，看步驟編號就分得出來。
距離一律是世界像素（舞台像素 ÷ 演員縮放，人約 60 高），角度是度，畫面看不到的人與全黑的時候不算。種類：
  slip     踩在地上的腳在滑：一次踩地期間累積滑多遠
  jolt     走到一半停住或突然變速：同一個方向連著走，中間卻慢到幾乎停下
  pop      一格之內跳動：骨頭的角速度突然變掉再變回來（或整個人位移）
  flip     沒有轉身動作就翻面
  head / shoulders   停著不動時頭、肩停在奇怪的角度（和同一個人同一種姿勢的平常值比）
  float / sunk       站著時鞋底離地、陷進地裡
  still / heavy      安靜站坐時胸口完全不動、起伏太大
"""
from __future__ import annotations

import json
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np

SLIP = 1.6
SPIKE = 7.0        # 度／格²
STAND = {"idle", "listen", "walk", "run", "wave", "stand"}
UPRIGHT = STAND | {"stoop", "squat", "half_squat", "lean"}


def load(folder: Path, scene: str):
    head = json.loads((folder / f"{scene}.json").read_text(encoding="utf8"))
    names = head["columns"] + [f"{b}.{k}" for b in head["bones"] for k in ("x", "y", "a")]
    data = np.fromfile(folder / f"{scene}.bin", dtype=np.float32).reshape(-1, len(names)).astype(np.float64)
    return head, names, data


def runs(mask: np.ndarray):
    edges = np.flatnonzero(np.diff(np.concatenate([[0], mask.astype(np.int8), [0]])))
    return list(zip(edges[::2], edges[1::2]))


class Track:
    """一個人連續出現在畫面上的一段。"""

    def __init__(self, scene, head, names, rows):
        self.scene, self.head, self.rows = scene, head, rows
        self.at = {n: i for i, n in enumerate(names)}
        a = int(rows[0, self.at["actor"]])
        self.actor, self.skin = head["actors"][a], head["skins"][a]
        self.pose = np.array([head["poses"][int(p)] for p in self["pose"]])
        self.size = self["scale"]
        self.visible = (self["seen"] > 0.5) & (self["fade"] < 0.7)

    def __getitem__(self, name):
        return self.rows[:, self.at[name]]

    def angle(self, bone):
        if bone == "head":  # 轉身時頭先鏡射過去：量到的是反過來的角度
            a = np.degrees(np.nan_to_num(self["head.a"]))
            return np.where(np.abs(a) > 90, np.sign(a) * 180 - a, a)
        return np.degrees(np.unwrap(np.nan_to_num(self[f"{bone}.a"])))

    def local(self, bone):
        return np.stack([(self[f"{bone}.x"] - self["x"]) * self["facing"], self[f"{bone}.y"] - self["y"]], 1) / self.size[:, None]


def tracks(folder, scene):
    head, names, data = load(folder, scene)
    if not len(data):
        return
    ai, fi = names.index("actor"), names.index("frame")
    for a in range(len(head["actors"])):
        rows = data[data[:, ai] == a]
        for part in np.split(rows, np.flatnonzero(np.diff(rows[:, fi]) > 1.5) + 1):
            if len(part) > 20:
                yield Track(scene, head, names, part)


def smooth(v, n):
    return np.convolve(np.pad(v, (n // 2, n - 1 - n // 2), mode="edge"), np.ones(n) / n, "valid")


def check(t: Track, normal: dict):
    n = len(t.rows)
    found = []

    def note(kind, i, amount, text):
        i = min(int(i), n - 1)
        if t.visible[i]:
            found.append(dict(kind=kind, scene=t.scene, actor=t.actor, skin=t.skin, frame=int(t["frame"][i]), step=int(t["step"][i]), pose=str(t.pose[i]), amount=float(amount), text=text))

    x = t["x"] / t.size
    facing = t["facing"]
    same = np.concatenate([[False], facing[1:] == facing[:-1]])
    moved = np.concatenate([[0], np.hypot(np.diff(t["x"]), np.diff(t["y"]))]) / t.size
    teleport = moved > 12
    walking = (t["gait"] > 0.02)
    upright = np.isin(t.pose, list(UPRIGHT))
    for side, bone in (("f", "foot_front"), ("b", "foot_back")):
        low = t[f"sole_{side}"]
        width = 1.0
        toe = x + facing * t[f"toe_{side}"] * width
        heel = x + facing * t[f"heel_{side}"] * width
        ankle = t[f"{bone}.x"] / t.size
        down = np.isfinite(low) & (low > -0.35) & upright & ~teleport & (t["width"] > 0.999) & (np.abs(t["y"] - t["ground"]) / t.size < 0.6)
        step = np.zeros(n)
        cand = np.stack([np.diff(toe), np.diff(heel), np.diff(ankle)], 1)
        step[1:] = cand[np.arange(n - 1), np.argmin(np.abs(cand), 1)]
        step[~same] = 0
        for a, b in runs(down & np.concatenate([[False], down[:-1]])):
            if b - a < 3:
                continue
            total = np.cumsum(step[a:b])
            slid = total.max() - total.min()
            if slid > SLIP:
                worst = a + int(np.argmax(np.abs(step[a:b])))
                note("slip", worst, slid, f"{'前' if side == 'f' else '後'}腳踩著滑 {slid:.1f}，{b - a} 格")
    # 走到一半頓一下：平滑後的速度，兩段快的中間夾一段短的慢
    v = smooth(np.concatenate([[0], np.diff(x)]) * 60 * ~teleport, 5)
    fast = np.abs(v) > 12
    parts = runs(fast)
    for (a0, b0), (a1, b1) in zip(parts, parts[1:]):
        if a1 - b0 < 40 and np.sign(v[b0 - 1]) == np.sign(v[a1]) and min(b0 - a0, b1 - a1) > 6 and set(t.pose[a0:b1]) <= STAND:
            note("jolt", b0, (a1 - b0) / 60, f"走到一半停 {(a1 - b0) / 60:.2f} 秒再走")
    jump = np.abs(np.diff(v, prepend=v[0]))
    # 單格跳動
    for bone in t.head["bones"]:
        a = t.angle(bone)
        if not np.any(a):
            continue
        acc = np.zeros(n)
        acc[1:-1] = np.abs(a[2:] - 2 * a[1:-1] + a[:-2])
        quiet = np.ones(n, bool)
        for i in np.flatnonzero(~same | teleport):
            quiet[max(0, i - 2):i + 3] = False
        quiet[:3] = False
        if bone == "head":
            quiet &= t["width"] > 0.999
        level = np.median(np.stack([np.roll(acc, k) for k in (-4, -3, -2, 2, 3, 4)]), 0)
        for a0, b0 in runs((acc > SPIKE) & (acc > 4 * level + 2) & quiet):
            i = a0 + int(np.argmax(acc[a0:b0]))
            note("pop", i, acc[i], f"{bone} 一格變向 {acc[i]:.0f} 度")
    hip = np.stack([t["hip.x"] - t["x"], t["hip.y"] - t["y"]], 1) / t.size[:, None]  # 世界座標：翻面那一格只是換邊，不是跳
    acc = np.zeros(n)
    acc[1:-1] = np.linalg.norm(hip[2:] - 2 * hip[1:-1] + hip[:-2], axis=1)
    for a0, b0 in runs((acc > 0.7) & same & ~teleport):
        note("pop", a0, acc[a0:b0].max() * 10, f"骨盆一格跳 {acc[a0:b0].max():.1f}")
    for i in np.flatnonzero(~same[1:]) + 1:
        if t["width"][i] > 0.98 and t["width"][i - 1] > 0.98 and i > 3:
            note("flip", i, 1, "沒有轉身動作就翻面")
    # 停著的時候
    busy = (t["reach_front"] > 0) | (t["reach_back"] > 0) | (t["talking"] > 0)
    calm = ~walking & (moved < 0.01) & (t["posture"] >= 1) & (t["width"] > 0.999)
    for a, b in runs(calm):
        if b - a < 50:
            continue
        s = slice(a + 40, b)
        p = str(t.pose[b - 1])
        if t.visible[s].mean() < 0.5:
            continue
        mid = (a + 40 + b) // 2
        head = np.median(t.angle("head")[s])
        gap = np.median((t.local("arm_front_upper") - t.local("arm_back_upper"))[s, 0])
        normal[(t.skin, p)].append((head, gap, bool(busy[s].any()), t, mid))
        if p in STAND:
            lows = np.stack([t["sole_f"][s], t["sole_b"][s]], 1) + ((t["y"] - t["ground"]) / t.size)[s, None]
            lows = np.median(lows, 0)
            if np.nanmax(lows) < -0.7 or np.nanmin(lows) < -1.5:
                note("float", mid, -np.nanmin(lows), f"鞋底離地 前 {-lows[0]:.1f} 後 {-lows[1]:.1f}")
            if np.nanmax(lows) > 1.2:
                note("sunk", mid, np.nanmax(lows), f"鞋底陷地 前 {lows[0]:.1f} 後 {lows[1]:.1f}")
        chest = t.local("neck")[s]
        if b - a > 300 and p != "dead":
            wave = np.ptp(chest[:, 1])
            if np.ptp(t["breath"][s]) < 0.05:
                note("still", mid, 1, f"{(b - a) / 60:.0f} 秒胸口沒有起伏")
            if not busy[s].any() and wave > 1.6:
                note("heavy", mid, wave, f"安靜時脖子上下 {wave:.1f}")
    return found


def main():
    folder = Path(sys.argv[1])
    opt = dict(a[2:].split("=", 1) for a in sys.argv[2:] if "=" in a)
    scenes = [opt["scene"]] if "scene" in opt else sorted(p.stem for p in folder.glob("*.json"))
    normal, found, people, frames = defaultdict(list), [], 0, 0
    for scene in scenes:
        frames += json.loads((folder / f"{scene}.json").read_text(encoding="utf8"))["frames"]
        for t in tracks(folder, scene):
            people += 1
            found += check(t, normal)
    for (skin, pose), values in normal.items():
        heads = np.array([v[0] for v in values])
        gaps = np.array([v[1] for v in values])
        for head, gap, busy, t, i in values:
            if abs(head - np.median(heads)) > 14 or abs(head) > 32 and pose in STAND:
                found.append(dict(kind="head", scene=t.scene, actor=t.actor, skin=skin, frame=int(t["frame"][i]), step=int(t["step"][i]), pose=pose, amount=abs(head - np.median(heads)), text=f"頭 {head:.0f} 度（平常 {np.median(heads):.0f}）"))
            if abs(gap - np.median(gaps)) > 0.9:
                found.append(dict(kind="shoulders", scene=t.scene, actor=t.actor, skin=skin, frame=int(t["frame"][i]), step=int(t["step"][i]), pose=pose, amount=abs(gap - np.median(gaps)), text=f"兩肩前後 {gap:.1f}（平常 {np.median(gaps):.1f}）"))
    if "kind" in opt:
        found = [f for f in found if f["kind"] == opt["kind"]]
    count = defaultdict(int)
    for f in found:
        count[f["kind"]] += 1
    top = 10 ** 6 if "--all" in sys.argv else 25
    for kind in sorted(count):
        for f in sorted((f for f in found if f["kind"] == kind), key=lambda f: -f["amount"])[:top]:
            print(f"{kind:9} {f['scene']}#{f['step']} 格{f['frame']} {f['actor']}({f['skin']}) {f['pose']}：{f['text']}")
    print(f"\n{len(scenes)} 場、{frames / 60:.0f} 秒、{people} 段人物；", dict(count))


if __name__ == "__main__":
    main()
