#!/usr/bin/env python3
"""Gives the two halves of a knee or an elbow the same outline where they overlap (NE-626).

In the game the half on top fades in over the other one (RigPartMesh.blend_over). Where one of them is cut off slanted or round, nothing is behind the
fade and the edge turns into a see-through rim, or the cut end sticks out as a corner. Both halves were cut out of the same drawing, so what is missing
from one is on the other: it is copied over, pixel for pixel, inside the overlap. Where the halves were redrawn and one is really wider at the other's
cut end, the edges are moved sideways until the outline runs on without a step. Nothing outside the overlap changes; running it again changes nothing.

    D:/ComfyUI/.venv/Scripts/python.exe tools/assets/fit_joints.py <character> ... [--dry]
    D:/ComfyUI/.venv/Scripts/python.exe tools/assets/fit_joints.py --all
    D:/ComfyUI/.venv/Scripts/python.exe tools/assets/fit_joints.py --test

build_character.py runs it after every cut. Reads which halves belong together the way CharacterRig._blend_joints does: the texture names differ only
in upper / lower; thighs drawn for one pose follow the thigh they stand in for."""
import json
import re
import sys
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
SMALLEST = 0.6    # world pixels of overlap below which the game does not fade (RigPartMesh.MIN_OVERLAP)
ENOUGH = 1.25     # texture pixels; smaller differences are left alone
FEATHER = 14.0   # texture pixels over which a half fades into what it got from the other one
EDGE_ROWS = (-1.0, -0.4735, -0.2261, 0.0, 0.2261, 0.4735, 1.0)   # heights (in bending zones) of the outline noted for the game, as RigPartMesh.EDGE_ROWS
KNEE_ABOVE = (2.1, 0.95)   # a pose thigh turns into the normal one between these heights above the knee (in bending zones, RigPartMesh)


def read(path: Path) -> np.ndarray:
    return cv2.imdecode(np.fromfile(path, np.uint8), cv2.IMREAD_UNCHANGED)


def write(path: Path, picture: np.ndarray) -> None:
    cv2.imencode(".png", picture, [cv2.IMWRITE_PNG_COMPRESSION, 9])[1].tofile(path)


class Part:
    """One texture and the maps that lie on it, its rows measured from the joint (world pixels, down is positive)."""

    def __init__(self, folder: Path, entry: dict, scale: float, offset, joint, normals=True):
        self.entry, self.scale, self.pad, self.below = entry, scale, 0, 0
        self.path = folder / entry["file"]
        self.picture = read(self.path)
        self.origin = np.array(offset, float) - np.array(joint, float) - np.array(entry["pivot"], float) * scale
        self.rows = self.origin[1] + (np.arange(self.picture.shape[0]) + 0.5) * scale
        self.files = {"glow": entry.get("glow"), "normal": entry["file"][:-4] + "_n.png" if normals else None}
        self.maps = {}
        for kind, file in self.files.items():
            if file and (folder / file).exists():
                self.maps[kind] = read(folder / file)
                if self.maps[kind].shape[:2] != self.picture.shape[:2]:
                    raise SystemExit(f"{folder / file}: its size {self.maps[kind].shape[:2]} differs from {self.path.name} {self.picture.shape[:2]}")

    def layer(self, kind: str) -> np.ndarray:
        """The colours (kind ""), or a map; one that does not exist reads as flat normals or no glow."""
        if not kind:
            return self.picture
        return self.maps[kind] if kind in self.maps else np.full((*self.picture.shape[:2], 4), (255, 128, 128, 255) if kind == "normal" else 0, np.uint8)


def edges(alpha: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Where each row starts and ends, between pixels; NaN where the row is empty."""
    height, width = alpha.shape
    left, right = np.full(height, np.nan), np.full(height, np.nan)
    for y in range(height):
        solid = np.nonzero(alpha[y] >= 0.5)[0]
        if len(solid):
            a, b = solid[0], solid[-1]
            left[y] = a - (alpha[y, a - 1] if a else 0)
            right[y] = b + 1 + (alpha[y, b + 1] if b + 1 < width else 0)
    return left, right


def moved(picture: np.ndarray, was: np.ndarray, now: np.ndarray, first: int) -> np.ndarray:
    """The picture with the left and right edge of the rows from `first` on moved from `was` to `now` (columns)."""
    height, width = picture.shape[:2]
    x = np.tile(np.arange(width, dtype=np.float32), (height, 1))
    y = np.tile(np.arange(height, dtype=np.float32)[:, None], (1, width))
    for k in range(was.shape[1]):
        (l, r), (a, b) = was[:, k], now[:, k]
        at = x[first + k] + 0.5
        x[first + k] = np.where(at < a, at - a + l, np.where(at > b, at - b + r, l + (at - a) * (r - l) / max(b - a, 1e-3))) - 0.5
    return remap(picture, x, y)


def remap(picture: np.ndarray, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    data = picture.astype(np.float32)
    if data.ndim == 3 and data.shape[2] == 4:
        alpha = data[..., 3:]
        weighted = np.dstack([data[..., :3] * np.maximum(alpha, 0.5), np.maximum(alpha, 0.5), alpha])
        out = cv2.remap(weighted[..., :3], x, y, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)
        rest = cv2.remap(weighted[..., 3:], x, y, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)
        data = np.dstack([out / np.maximum(rest[..., :1], 1e-3), rest[..., 1]])
    else:
        data = cv2.remap(data, x, y, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
    return np.clip(np.round(data), 0, 255).astype(np.uint8)


def pairs(character: dict, rig: dict) -> list[dict]:
    """[{upper, lower: texture names, poses: textures drawn for one pose, joint, offsets}]"""
    bones = {b["name"]: b for b in rig["bones"]}
    found = {}
    for part in character["parts"]:
        name, bone = part["texture"], part["bone"]
        other = name.replace("_upper", "_lower")
        if other == name or not bone.endswith("_upper") or part.get("rotation") or name in found:
            continue
        child = bone[:-6] + "_lower"
        mate = next((p for p in character["parts"] if p["texture"] == other and p["bone"] == child and not p.get("rotation")), None)
        if mate is None or bones.get(child, {}).get("parent") != bone:
            continue
        slots = {p.get("name", p["texture"]) for p in character["parts"] if p["texture"] == name}
        poses = {}
        for group in character.get("pose_parts", {}).values():
            for item in group.get("parts", []):
                if item.get("slot") in slots and item.get("bone") == bone and item["texture"] in character["textures"] \
                        and item["texture"] != name and not item.get("rotation") and not item.get("rigid"):   # rigid: drawn bent, with its own knee
                    poses[item["texture"]] = (item.get("offset", [0, 0]), group.get("texture_scale", character["texture_scale"]))
        found[name] = {"upper": name, "lower": other, "poses": poses, "bone": bone, "joint": bones[child]["pos"], "offsets": (part.get("offset", [0, 0]), mate.get("offset", [0, 0]))}
    return list(found.values())


def filled(part: Part, other: Part, picture: np.ndarray, source: np.ndarray, top: float, bottom: float) -> np.ndarray:
    """The picture, with what the other half has and this one lacks between these heights. `picture` and `source` are the colours or the normals."""
    grid = placed(part, other)
    theirs = remap(source, *grid)[..., :picture.shape[2]]
    alpha = cv2.remap(other.picture[..., 3], *grid, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)
    inside = (part.rows > top) & (part.rows < bottom)
    take = (alpha > part.picture[..., 3]) & (part.picture[..., 3] < 250) & inside[:, None]
    out = picture.copy()
    out[take] = theirs[take]
    # next to what came over, this half fades into the other one, so its own cut line does not stay behind
    whole = (take & (alpha > 250)).astype(np.uint8)
    if whole.any():
        away = cv2.distanceTransform(1 - whole, cv2.DIST_L2, 5)
        share = np.where(inside[:, None] & (alpha > 250) & (part.picture[..., 3] > 250), np.clip(1 - away / FEATHER, 0, 1), 0)[..., None]
        out = np.where(share > 0, np.round(out * (1 - share) + theirs * share), out).astype(np.uint8)
    return out


def extended(part: Part, sides: int) -> None:
    """Room for what comes over from the other half."""
    part.picture = cv2.copyMakeBorder(part.picture, 0, 0, sides, sides, cv2.BORDER_CONSTANT)
    part.maps = {k: cv2.copyMakeBorder(v, 0, 0, sides, sides, cv2.BORDER_REPLICATE) for k, v in part.maps.items()}
    part.origin[0] -= sides * part.scale
    part.pad += sides


def each(part: Part, change) -> None:
    """Applies the same change to the colours and to everything that lies on them (normals, glow)."""
    maps = {name: change(picture, name) for name, picture in part.maps.items()}
    part.picture = change(part.picture, "")
    part.maps = maps


def side(part: Part, rows: np.ndarray) -> np.ndarray:
    """Left and right edge (world pixels from the joint) at these heights."""
    left, right = edges(part.picture[..., 3].astype(np.float32) / 255)
    ok = np.isfinite(left)
    return np.stack([np.interp(rows, part.rows[ok], line[ok] * part.scale + part.origin[0]) for line in (left, right)])


def move_edges(part: Part, change: np.ndarray, first: int) -> None:
    left, right = edges(part.picture[..., 3].astype(np.float32) / 255)
    rows = slice(first, first + change.shape[1])
    was = np.stack([left[rows], right[rows]])
    change = np.where(np.isfinite(was), change / part.scale, 0)
    was = np.where(np.isfinite(was), was, [[0], [1]])
    each(part, lambda picture, _: moved(picture, was, was + change, first))


def fit(upper: Part, lower: Part) -> float:
    """Makes the halves agree; returns how far apart their edges were (texture pixels), -1 when they hardly overlap."""
    solid = [np.nonzero(np.isfinite(edges(p.picture[..., 3] / 255.0)[0]))[0] for p in (upper, lower)]
    top, bottom = lower.rows[solid[1][0]] - lower.scale / 2, upper.rows[solid[0][-1]] + upper.scale / 2
    if bottom - top < SMALLEST:
        return -1.0
    grid = np.arange(top + lower.scale, bottom - lower.scale, lower.scale)
    a, b = side(upper, grid), side(lower, grid)
    union = np.stack([np.minimum(a[0], b[0]), np.maximum(a[1], b[1])])
    # where one half goes on alone, the outline has to be its own: the step there, spread over the half of the overlap next to it
    above, below = side(upper, np.array([top - upper.scale / 2]))[:, 0], side(lower, np.array([bottom + lower.scale / 2]))[:, 0]
    steps = np.stack([above - union[:, 0], below - union[:, -1]])
    steps[np.abs(steps) < ENOUGH * lower.scale] = 0
    apart = [np.sort(np.maximum(np.abs(x - union)[0], np.abs(x - union)[1]))[-4] / lower.scale for x in (a, b)]
    worst = max(*apart, np.abs(steps).max() / lower.scale)
    if worst < ENOUGH:
        return worst

    room = int(np.ceil(np.abs(a - b).max() / lower.scale)) + 2
    for part in (upper, lower):
        extended(part, room)
    halves = [Copy(upper), Copy(lower)]
    for part, other in ((upper, halves[1]), (lower, halves[0])):
        each(part, lambda picture, name: filled(part, other, picture, other.layer(name), top, bottom))
    for part in (upper, lower):
        first, last = np.searchsorted(part.rows, [top, bottom])
        share = (part.rows[first:last] - top) / (bottom - top)
        near = [np.clip(1 - share * 2, 0, 1), np.clip(share * 2 - 1, 0, 1)]
        move_edges(part, sum(steps[k][:, None] * ease(near[k]) for k in (0, 1)), int(first))
    return worst


def take_knee(part: Part, normal: Part, zone: float) -> bool:
    """A thigh drawn for one pose gets the knee of the normal thigh: its own drawing has a knee bent in one fixed angle, which cannot bend in the game.
    Above the bend the edges and the colours run over from one drawing to the other. False when it already has it."""
    start, end = -KNEE_ABOVE[0] * zone, -KNEE_ABOVE[1] * zone      # heights above the joint
    probe = part.rows[(part.rows > end) & (part.rows < normal.rows[-1])]
    if len(probe) and np.percentile(np.abs(side(part, probe) - side(normal, probe)), 90) < ENOUGH * part.scale:
        return False
    below = int(np.ceil((normal.rows[-1] - part.rows[-1]) / part.scale))
    if below > 0:
        each(part, lambda picture, _: cv2.copyMakeBorder(picture, 0, below, 0, 0, cv2.BORDER_CONSTANT))
        part.rows = part.origin[1] + (np.arange(part.picture.shape[0]) + 0.5) * part.scale
        part.below += below
    extended(part, int(np.ceil(np.abs(side(part, probe) - side(normal, probe)).max() / part.scale)) + 4)
    first, last = np.searchsorted(part.rows, [start, end])
    heights = part.rows[first:last]
    share = ease((heights - start) / (end - start))
    own, theirs = side(part, heights), side(normal, heights)
    goal = own * (1 - share) + theirs * share
    move_edges(part, goal - own, int(first))
    other = Copy(normal)
    shape(other, heights, goal)
    grid = placed(part, other)
    alpha = cv2.remap(other.picture[..., 3], *grid, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT).astype(np.float32)[..., None]
    mix = np.interp(part.rows, heights, np.clip(share * 1.5 - 0.25, 0, 1))[:, None, None]
    mix[part.rows <= start], mix[part.rows >= end] = 0, 1

    def change(picture: np.ndarray, kind: str) -> np.ndarray:
        got = remap(other.layer(kind), *grid)[..., :picture.shape[2]].astype(np.float32)
        weight = np.where(alpha > 8, mix, 0) if kind != "" else mix
        if kind == "":   # colours only mix where both have some
            colour = np.where((alpha > 8) & (picture[..., 3:] > 8), weight, np.where(alpha > 8, 1, 0) * (mix > 0))
            mixed = picture[..., :3] * (1 - colour) + got[..., :3] * colour
            return np.round(np.dstack([mixed, picture[..., 3:] * (1 - mix) + alpha * mix])).astype(np.uint8)
        return np.round(picture * (1 - weight) + got * weight).astype(np.uint8)
    each(part, change)
    return True


def shape(part: Part, heights: np.ndarray, goal: np.ndarray) -> None:
    """Moves the edges of these rows (world heights) to the goal."""
    first, last = np.searchsorted(part.rows, [heights[0], heights[-1]])
    rows = part.rows[first:last]
    move_edges(part, np.stack([np.interp(rows, heights, line) for line in goal]) - side(part, rows), int(first))


def placed(part: Part, other: Part) -> tuple[np.ndarray, np.ndarray]:
    """Where every pixel of this part lies on the other one."""
    height, width = part.picture.shape[:2]
    shift, step = (part.origin - other.origin) / part.scale, part.scale / other.scale
    x = (np.arange(width, dtype=np.float32) + 0.5 + shift[0]) * step - 0.5
    y = (np.arange(height, dtype=np.float32) + 0.5 + shift[1]) * step - 0.5
    return tuple(np.meshgrid(x.astype(np.float32), y.astype(np.float32)))


def ease(share: np.ndarray) -> np.ndarray:
    return share * share * (3 - 2 * share)


class Copy(Part):
    """What a part looked like before it was changed."""

    def __init__(self, part: Part):
        self.picture, self.maps, self.rows, self.scale, self.origin = part.picture, dict(part.maps), part.rows, part.scale, part.origin.copy()


def trimmed(part: Part) -> None:
    """Takes back the room on the sides that was not needed (the same on both, so that the pivot stays between pixels)."""
    used = np.nonzero((part.picture[..., 3] > 0).any(axis=0))[0]
    spare = int(max(0, min(used[0], part.picture.shape[1] - 1 - used[-1], part.pad)))
    if spare:
        part.picture = part.picture[:, spare:-spare]
        part.maps = {k: v[:, spare:-spare] for k, v in part.maps.items()}
        part.pad -= spare


def fit_character(folder: Path, dry=False, normals=True, rig_path: Path | None = None) -> list[str]:
    """What was changed, one line each. normals=False: the normal maps are painted afterwards (build_character.py)."""
    path = folder / "character.json"
    text = path.read_text(encoding="utf-8")
    character = json.loads(text)
    rig = json.loads((rig_path or ROOT / character["rig"].removeprefix("res://")).read_text(encoding="utf-8"))
    said = []
    for pair in pairs(character, rig):
        names = [pair["upper"], pair["lower"], *pair["poses"]]
        entries = [character["textures"][name] for name in names]
        if any(entry["file"].startswith("..") for entry in entries):   # another character's drawing; it is fitted there
            continue
        scale = float(character["texture_scale"])
        upper = Part(folder, entries[0], scale, pair["offsets"][0], pair["joint"], normals)
        lower = Part(folder, entries[1], scale, pair["offsets"][1], (0, 0), normals)
        poses = [Part(folder, entry, float(s), offset, pair["joint"], normals) for entry, (offset, s) in zip(entries[2:], pair["poses"].values())]
        worst = fit(upper, lower)
        if not dry and worst >= ENOUGH:   # ragged edges need another round or two to settle
            for _ in range(3):
                if fit(upper, lower) < ENOUGH:
                    break
        zone = float(np.hypot(*pair["joint"])) * float(rig.get("limb_zone", character.get("limb_zone", 0.3)))
        for name, part in zip(pair["poses"], poses):
            if worst >= 0 and take_knee(part, upper, zone):
                said.append(f"{folder.name}/{name}: now has the knee of {pair['upper']}")
                if not dry:
                    text = stored(folder, part, name, text)
        if not dry:
            for name, part in zip(names, (upper, lower, *poses)):
                text = noted(text, name, inner_outline(upper if part is lower else part, lower, zone, "leg" in pair["bone"]))
        label = f"{folder.name}/{pair['upper']} + {pair['lower']}"
        if worst < 0:
            said.append(f"{label}: they overlap too little to fade")
            continue
        if worst < ENOUGH:
            continue
        said.append(f"{label}: edges up to {worst:.1f} px apart, now the same")
        if dry:
            continue
        for name, part in zip(names, (upper, lower)):
            text = stored(folder, part, name, text)
    if not dry and text != path.read_text(encoding="utf-8"):
        path.write_text(text, encoding="utf-8", newline="\n")
    return said


def stored(folder: Path, part: Part, name: str, text: str) -> str:
    """Writes the part and its maps; returns character.json with its size and pivot."""
    trimmed(part)
    write(part.path, part.picture)
    for kind, picture in part.maps.items():
        write(folder / part.files[kind], picture)
    return resized(text, name, part.entry, part.pad, part.below) if part.pad or part.below else text


def resized(text: str, name: str, entry: dict, pad: int, below: int) -> str:
    """Writes the wider size and the moved pivot into character.json without touching anything else in it."""
    size, pivot = [entry["size"][0] + 2 * pad, entry["size"][1] + below], [round(entry["pivot"][0] + pad, 2), entry["pivot"][1]]
    block = re.search(r'"%s"\s*:\s*\{[^{}]*\}' % re.escape(name), text)
    new = block.group(0)
    for key, value in (("size", size), ("pivot", pivot)):
        new = re.sub(r'("%s"\s*:\s*)\[[^\]]*\]' % key, lambda m: m.group(1) + json.dumps(value), new, count=1)
    entry["size"], entry["pivot"] = size, pivot
    return text[:block.start()] + new + text[block.end():]


def inner_outline(upper: Part, lower: Part, zone: float, back: bool) -> np.ndarray:
    """The outline of the whole limb on the side that folds when the joint bends (the back of a knee, the front of an elbow), world pixels from the bone.
    The mesh follows it inside the bending zone, so nothing of the drawing may lie outside the line through these points."""
    knots, sign = np.array(EDGE_ROWS) * zone, -1 if back else 1
    rows = [upper.rows[(upper.rows > -zone) & (upper.rows < 0)], lower.rows[(lower.rows >= 0) & (lower.rows < zone)]]
    inside = np.concatenate(rows)
    at = [side(part, heights)[0 if back else 1] * sign for part, heights in ((upper, knots[knots < 0]), (lower, knots[knots >= 0]), (upper, rows[0]), (lower, rows[1]))]
    line = np.concatenate(at)
    found, outline = line[:len(knots)], line[len(knots):]
    borders = [(part.origin[0] + (0 if back else part.picture.shape[1] * part.scale)) * sign for part in (upper, lower)]   # at the ends of the zone the mesh is as wide as the texture
    for _ in range(40):
        over = outline - np.interp(inside, knots, [borders[0], *found[1:-1], borders[1]])
        worst = int(np.argmax(over))
        if over[worst] < 0.01:
            break
        near = np.argsort(np.abs(knots[1:-1] - inside[worst]))[0] + 1
        found[near] += over[worst] + 0.005
    return found * sign


def noted(text: str, name: str, found: np.ndarray) -> str:
    """Writes the outline into character.json (RigPartMesh.joint_edges)."""
    block = re.search(r'"%s"\s*:\s*\{[^{}]*\}' % re.escape(name), text)
    old = re.search(r'("joint_edges"\s*:\s*)\[([^\]]*)\]', block.group(0))
    if old and np.abs(np.array(json.loads(f"[{old.group(2)}]")) - found).max() < 0.02:
        return text
    value = json.dumps([round(float(x), 2) + 0.0 for x in found])
    new = block.group(0).replace(old.group(0), old.group(1) + value) if old else re.sub(r'(\n?[ \t]*)("pivot"\s*:\s*\[[^\]]*\])', lambda m: m.group(0) + "," + (m.group(1) or " ") + f'"joint_edges": {value}', block.group(0), count=1)
    return text[:block.start()] + new + text[block.end():]


def test() -> None:
    import tempfile
    with tempfile.TemporaryDirectory() as temporary:
        folder = Path(temporary) / "someone"
        (folder / "parts").mkdir(parents=True)
        for name, left, right in (("leg_upper", 10, 50), ("leg_lower", 16, 40)):
            picture = np.zeros((100, 60, 4), np.uint8)
            picture[:, left:right] = (90, 80, 70, 255)
            if name == "leg_upper":   # cut off slanted
                for y in range(70, 100):
                    picture[y, 50 - (y - 70):] = 0
            write(folder / "parts" / f"{name}.png", picture)
        entry = {"size": [60, 100]}
        rig = Path(temporary) / "rig.json"
        rig.write_text(json.dumps({"bones": [{"name": "leg_front_upper", "parent": "hip", "pos": [0, 0]}, {"name": "leg_front_lower", "parent": "leg_front_upper", "pos": [0, 8]}]}))
        (folder / "character.json").write_text(json.dumps({"rig": str(rig), "texture_scale": 0.1, "textures": {
            "leg_upper": {**entry, "file": "parts/leg_upper.png", "pivot": [30, 0]}, "leg_lower": {**entry, "file": "parts/leg_lower.png", "pivot": [30, 20]}},
            "parts": [{"texture": "leg_upper", "bone": "leg_front_upper"}, {"texture": "leg_lower", "bone": "leg_front_lower"}]}))
        assert len(fit_character(folder)) == 1
        entries = json.loads((folder / "character.json").read_text())["textures"]
        assert entries["leg_upper"]["joint_edges"] == entries["leg_lower"]["joint_edges"] and np.abs(np.array(entries["leg_upper"]["joint_edges"])[[0, 3, 6]] + [2.0, 2.0, 1.4]).max() < 0.1, entries["leg_upper"]["joint_edges"]
        upper, lower = (np.stack(edges(read(folder / entries[n]["file"])[..., 3] / 255)) - entries[n]["pivot"][0] for n in ("leg_upper", "leg_lower"))
        # the upper half ends 2 world pixels below the joint, the lower one starts 2 above it: rows 60 to 100 of one are rows 0 to 40 of the other
        assert np.abs(upper[:, 60:100] - lower[:, 0:40]).max() < 1.0, np.abs(upper[:, 60:100] - lower[:, 0:40]).max()
        assert np.abs(upper[:, 59] - [-20, 20]).max() < 0.1 and np.abs(lower[:, 40] - [-14, 10]).max() < 0.1, "outside the overlap nothing changes"
        assert np.abs(np.diff(upper[:, 55:100])).max() < 3 and np.abs(np.diff(lower[:, 0:50])).max() < 3, "no step at either cut end"
        assert fit_character(folder) == [], "a second run finds nothing"
    print("OK fit_joints")


if __name__ == "__main__":
    if "--test" in sys.argv:
        test()
        sys.exit()
    names = [p.parent.name for p in sorted((ROOT / "art/characters").glob("*/character.json"))] if "--all" in sys.argv else [a for a in sys.argv[1:] if not a.startswith("-")]
    if not names:
        sys.exit(__doc__)
    for name in names:
        if not (ROOT / "art/characters" / name / "character.json").exists():
            sys.exit(f"art/characters/{name}/character.json does not exist")
        print("\n".join(fit_character(ROOT / "art/characters" / name, "--dry" in sys.argv)) or f"{name}: nothing to do")
