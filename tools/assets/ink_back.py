#!/usr/bin/env python3
"""Draws the outline of the back behind the arm (NE-626).

The body behind the arm was painted in after the arm had been cut off, without an outline and with a ragged edge that stuck out behind the arm. It shows as
soon as the arm swings forward. Here that stretch of the back is made even and inked like the arm itself.

    D:/ComfyUI/.venv/Scripts/python.exe tools/assets/ink_back.py <character> ... | --all [--root=<folder of characters>] | --test

character.json notes "back_inked" on the texture, so running it again changes nothing; build_character.py runs it after every cut."""
import json
import sys
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit_joints import Part, edges, move_edges, read, write  # noqa: E402
from fit_hips import marked  # noqa: E402

NEAR = 26          # texture pixels: an edge further behind the arm than this was visible in the drawing and is right as it is
LOOK = 8           # how deep inside the edge the drawn outline is looked for
SHORT = 10         # rows; a shorter gap in the outline is how it was drawn
JOIN = 26          # rows; shorter stretches with an outline between two without one belong to them
LUMP = 61          # rows; bulges and dents shorter than this are leftovers of the arm and go
SMOOTH = 9.0       # rows over which the edge is evened out
SOFT_DARK = 22     # clothes not lighter than their outline by this much (0-255) need none


def level(colour: np.ndarray) -> np.ndarray:
    return colour[..., :3].astype(np.float32).mean(axis=-1)


def strip(picture: np.ndarray, left: np.ndarray, start: int, depth: int) -> np.ndarray:
    """The colours between `start` and `start + depth` pixels inside the left edge, row by row."""
    x = np.clip(np.nan_to_num(left)[:, None].astype(int) + np.arange(start, start + depth)[None, :], 0, picture.shape[1] - 1)
    return picture[np.arange(picture.shape[0])[:, None], x]


def pen(arm: np.ndarray) -> tuple[np.ndarray, float]:
    """Colour and width of the outline down the back of the arm."""
    left, _ = edges(arm[..., 3] / 255.0)
    rows = np.isfinite(left)
    lines = strip(arm, left, 0, 12)[rows]
    dark = level(lines)
    colour = np.median(lines[np.arange(len(lines)), dark.argmin(axis=1), :3], axis=0)
    middle = (dark.min(axis=1) + np.median(dark, axis=1)) / 2
    return colour, float(np.clip(np.median((dark < middle[:, None]).sum(axis=1)), 1.5, 5))


def runs(mask: np.ndarray):
    change = np.flatnonzero(np.diff(np.r_[0, mask.astype(np.int8), 0]))
    return zip(change[::2], change[1::2])


def ink_character(folder: Path, rig_path: Path | None = None) -> list[str]:
    path = folder / "character.json"
    text = path.read_text(encoding="utf-8")
    character = json.loads(text)
    rig = json.loads((rig_path or ROOT / character["rig"].removeprefix("res://")).read_text(encoding="utf-8"))
    bones = {b["name"]: b for b in rig["bones"]}
    parts = {p.get("name", p["texture"]): p for p in character["parts"]}
    if any(n not in parts for n in ("torso", "arm_front_upper")):
        return []
    entry = character["textures"][parts["torso"]["texture"]]
    if entry.get("back_inked") or entry["file"].startswith(".."):
        return []
    scale = float(character["texture_scale"])

    def origin(name: str) -> np.ndarray:   # where the bone of a part starts, at rest
        at, spot = parts[name]["bone"], np.array(parts[name].get("offset", [0, 0]), float)
        while at:
            spot = spot + bones[at]["pos"]
            at = bones[at].get("parent", "")
        return spot

    torso = Part(folder, entry, scale, [0, 0], [0, 0])
    left, _ = edges(torso.picture[..., 3] / 255.0)
    behind = np.full(len(left), np.inf)
    for name in ("arm_front_upper", "arm_front_lower", "armor_shoulder"):
        if name in parts:
            other = character["textures"][parts[name]["texture"]]
            arm_left, _ = edges(read(folder / other["file"])[..., 3] / 255.0)
            shift = np.array(entry["pivot"], float) + (origin(name) - origin("torso")) / scale - np.array(other["pivot"], float)
            behind = np.fmin(behind, np.interp(np.arange(len(left)), np.arange(len(arm_left)) + shift[1], arm_left + shift[0], np.inf, np.inf))
    colour, width = pen(read(folder / character["textures"][parts["arm_front_upper"]["texture"]]["file"]))
    ink, drawn = float(colour.mean()), level(strip(torso.picture, left, 0, LOOK)).min(axis=1)
    cloth = np.median(level(strip(torso.picture, left, LOOK, 10)), axis=1)
    hidden = np.isfinite(left) & np.isfinite(behind) & (left > behind - NEAR)
    bare = hidden & (cloth - ink > SOFT_DARK) & (drawn > ink + 0.45 * (cloth - ink))
    for a, b in list(runs(~bare)):
        if b - a < JOIN and a and b < len(bare):
            bare[a:b] = np.isfinite(left[a:b])
    share, tucked = np.zeros(len(left), np.float32), np.where(np.isfinite(left), left, 0)
    for a, b in runs(bare):
        if b - a >= SHORT:
            share[a:b] = np.clip(np.minimum(np.arange(b - a) + 1, np.arange(b - a, 0, -1)) / 12.0, 0, 1)
    if not share.any():
        return []
    solid = np.flatnonzero(np.isfinite(left))
    tucked = np.interp(np.arange(len(left)), solid, left[solid])
    bar = np.ones((LUMP, 1), np.uint8)
    goal = np.pad(tucked, LUMP, mode="edge")[:, None].astype(np.float32)
    goal = cv2.morphologyEx(cv2.morphologyEx(goal, cv2.MORPH_CLOSE, bar), cv2.MORPH_OPEN, bar)
    goal = cv2.GaussianBlur(goal, (1, 0), sigmaX=0.1, sigmaY=SMOOTH)[LUMP:-LUMP, 0]
    goal = tucked + share * (goal - tucked)
    move_edges(torso, np.stack([(goal - tucked) * scale, np.zeros(len(goal))]), 0)
    slant = np.sqrt(1 + np.gradient(goal) ** 2)
    depth = (np.arange(torso.picture.shape[1])[None, :] + 0.5 - goal[:, None]) / slant[:, None]
    line = (np.clip(width - depth + 0.5, 0, 1) * share[:, None])[..., None]
    torso.picture[..., :3] = np.round(torso.picture[..., :3] * (1 - line) + colour * line)
    write(folder / entry["file"], torso.picture)
    path.write_text(marked(text, parts["torso"]["texture"], "back_inked"), encoding="utf-8", newline="\n")
    return [f"{folder.name}: {int((share > 0).sum())} rows of the back inked, line {width:.1f} px, moved by up to {float(np.abs(goal - tucked).max()):.0f} px"]


def test() -> None:
    import tempfile
    with tempfile.TemporaryDirectory() as made:
        folder = Path(made)
        body, arm = np.zeros((200, 80, 4), np.uint8), np.zeros((120, 40, 4), np.uint8)
        body[:, 10:70] = (200, 200, 200, 255)
        body[90:100, 4:10] = (200, 200, 200, 255)   # a leftover of the arm that sticks out behind
        arm[:, 5:35] = (200, 200, 200, 255)
        arm[:, 5:8] = (20, 16, 16, 255)
        write(folder / "torso.png", body)
        write(folder / "arm.png", arm)
        character = {"texture_scale": 1.0, "textures": {"torso": {"file": "torso.png", "pivot": [40, 100]}, "arm": {"file": "arm.png", "pivot": [20, 60]}},
            "parts": [{"name": "torso", "texture": "torso", "bone": "chest"}, {"name": "arm_front_upper", "texture": "arm", "bone": "arm"}]}
        (folder / "character.json").write_text(json.dumps(character), encoding="utf-8")
        (folder / "rig.json").write_text(json.dumps({"bones": [{"name": "chest", "pos": [0, 0]}, {"name": "arm", "parent": "chest", "pos": [-15, 0]}]}), encoding="utf-8")
        assert ink_character(folder, folder / "rig.json") and not ink_character(folder, folder / "rig.json")
        body = read(folder / "torso.png")
        assert body[95, 6, 3] < 40 and body[95, 11, 0] < 60 and body[95, 30, 0] == 200, "the leftover is gone, the edge is inked, the cloth stays"
        assert body[5, 11, 0] == 200, "no line where the arm does not cover the back"


if __name__ == "__main__":
    if "--test" in sys.argv:
        sys.exit(test())
    base = Path(next((a[7:] for a in sys.argv if a.startswith("--root=")), ROOT / "art/characters"))
    names = [p.parent.name for p in sorted(base.glob("*/character.json"))] if "--all" in sys.argv else [a for a in sys.argv[1:] if not a.startswith("-")]
    if not names:
        sys.exit(__doc__)
    for name in names:
        print("\n".join(ink_character(base / name)) or f"{name}: nothing to do")
