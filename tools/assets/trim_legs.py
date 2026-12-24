#!/usr/bin/env python3
"""Leaves one leg on the leg and one shoe on the foot (NE-626).

Trousers: both legs were drawn side by side in the same cloth, so the front of the near one kept a strip of the far one, with the drawn outline in
the middle of the trousers. The recipe says roughly where that outline runs, `"leg_front": {"leg_upper": [[x, y], ...], "leg_lower": [...]}` in
texture pixels from top to bottom; it is followed exactly and everything in front of it goes.

Shoes: the foot was cut off straight above the ankle, and that corner stuck out behind the shin whenever the foot bent. Above the ankle only a round
end is kept, as wide as the ankle and running into the instep; the shin shows the same boot there.

    D:/ComfyUI/.venv/Scripts/python.exe tools/assets/trim_legs.py <character> ... | --all [--root=<folder of characters>]
    D:/ComfyUI/.venv/Scripts/python.exe tools/assets/trim_legs.py --test

character.json notes "leg_trimmed" on the textures, so running it again changes nothing; build_character.py runs it after every cut, before fit_joints.py."""
import json
import sys
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit_joints import edges, read, write  # noqa: E402
from fit_hips import marked  # noqa: E402

REACH = 5       # texture pixels: how far the drawn outline is looked for beside the line in the recipe
COVERED = 0.8   # share of the corner that the shin has to show as well; otherwise the corner is all there is of the boot
PEN = 1.8       # from the middle of the outline to its outer side


def follow(picture: np.ndarray, line: list) -> np.ndarray:
    """The column of the drawn outline in every row between the ends of the line; infinite elsewhere."""
    points = np.array(sorted(line, key=lambda p: p[1]), float)
    rows = np.arange(max(int(points[0, 1]), 0), min(int(points[-1, 1]) + 1, picture.shape[0]))
    rough = np.interp(rows, points[:, 1], points[:, 0])
    tone = cv2.GaussianBlur(picture[..., :3].astype(np.float32).mean(axis=-1), (0, 0), 0.8) + (picture[..., 3] < 200) * 255.0
    step = np.arange(-REACH, REACH + 1)
    near = tone[rows[:, None], np.clip(np.round(rough[:, None] + step).astype(int), 0, picture.shape[1] - 1)] + np.abs(step) * 1.5
    shift = step[near.argmin(axis=1)].astype(np.float32)
    shift = cv2.medianBlur(np.pad(shift, 4, mode="edge")[:, None], 5)[4:-4] if len(shift) > 9 else shift[:, None]
    front = np.full(picture.shape[0], np.inf)
    front[rows] = rough + cv2.GaussianBlur(shift, (1, 0), sigmaX=0.1, sigmaY=2.0)[:, 0] + PEN
    return front


def one_leg(picture: np.ndarray, line: list) -> np.ndarray:
    keep = np.clip(follow(picture, line)[:, None] - np.arange(picture.shape[1])[None, :], 0, 1)
    out = picture.copy()
    out[..., 3] = np.round(out[..., 3] * keep)
    return out


def round_top(foot: np.ndarray, pivot, shin: np.ndarray, shift) -> np.ndarray | None:
    """The foot with a round end above the ankle, where the shin (its pixels `shift` away) shows the same at rest; None when it does not."""
    left, right = edges(foot[..., 3] / 255.0)
    row = int(np.clip(round(pivot[1]), 0, len(left) - 1))
    if not np.isfinite(left[row]) or row < 8:
        return None
    y, x = np.mgrid[0:foot.shape[0], 0:foot.shape[1]].astype(np.float32)
    back, front = pivot[0] - left[row], right[row] - pivot[0]
    ahead = x + 0.5 - pivot[0]
    away = np.hypot(np.where(ahead > 0, ahead * back / max(front, back, 1.0), ahead), y + 0.5 - pivot[1])   # stretched forward to the instep
    behind = cv2.remap(shin[..., 3], x + float(shift[0]), y + float(shift[1]), cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)
    behind = cv2.erode(behind, np.ones((3, 3), np.uint8))
    keep = np.where(y + 0.5 < pivot[1], np.clip(back - away + 0.5, 0, 1), 1)
    gone = foot[..., 3] * (1 - keep) > 128
    if not gone.any() or (behind[gone] > 200).mean() < COVERED:
        return None
    out = foot.copy()
    out[..., 3] = np.round(foot[..., 3] * keep)
    return out


def trim_character(folder: Path, recipe: dict, rig_path: Path | None = None) -> list[str]:
    path = folder / "character.json"
    text = path.read_text(encoding="utf-8")
    character = json.loads(text)
    textures, done = character["textures"], []
    parts = {p.get("name", p["texture"]): p for p in character["parts"]}
    names = [n for n in ("foot_front", "leg_front_lower") if n in parts]
    if len(names) == 2 and recipe.get("round_foot", True):
        foot, shin = (textures[parts[n]["texture"]] for n in names)
        if not foot.get("leg_trimmed") and not any(e["file"].startswith("..") for e in (foot, shin)):
            rig = json.loads((rig_path or ROOT / character["rig"].removeprefix("res://")).read_text(encoding="utf-8"))
            ankle = np.array(next(b["pos"] for b in rig["bones"] if b["name"] == "foot_front"), float)
            offsets = [np.array(parts[n].get("offset", [0, 0]), float) for n in names]
            shift = np.array(shin["pivot"], float) - np.array(foot["pivot"], float) + (ankle + offsets[0] - offsets[1]) / float(character["texture_scale"])
            pivot = np.array(foot["pivot"], float) - offsets[0] / float(character["texture_scale"])
            result = round_top(read(folder / foot["file"]), pivot, read(folder / shin["file"]), shift)
            if result is not None:
                write(folder / foot["file"], result)
                text = marked(text, parts["foot_front"]["texture"], "leg_trimmed")
                done.append(f"{folder.name}: round end on the foot")
    for name, line in recipe.get("leg_front", {}).items():
        if name in textures and not textures[name].get("leg_trimmed"):
            file = folder / textures[name]["file"]
            write(file, one_leg(read(file), line))
            text = marked(text, name, "leg_trimmed")
            done.append(f"{folder.name}: {name} keeps one leg")
    if done:
        path.write_text(text, encoding="utf-8", newline="\n")
    return done


def test() -> None:
    leg = np.full((60, 80, 4), 150, np.uint8)
    leg[..., 3] = 255
    leg[:, 49:52, :3] = 10
    cut = one_leg(leg, [[47, 0], [53, 59]])
    assert (cut[10:50, 50, 3] > 200).all() and (cut[10:50, 54:, 3] == 0).all(), "the leg must end on the outside of its outline"
    foot = np.full((60, 60, 4), 255, np.uint8)
    cut = round_top(foot, (20, 30), np.full((200, 200, 4), 255, np.uint8), (50, 50))
    assert cut[2, 2, 3] == 0 and cut[12, 20, 3] == 255 and (cut[31:, :, 3] == 255).all()
    assert round_top(foot, (20, 30), np.zeros((200, 200, 4), np.uint8), (50, 50)) is None, "nothing behind: the foot must stay whole"


if __name__ == "__main__":
    if "--test" in sys.argv:
        sys.exit(test())
    base = Path(next((a[7:] for a in sys.argv if a.startswith("--root=")), ROOT / "art/characters"))
    names = [p.parent.name for p in sorted(base.glob("*/character.json"))] if "--all" in sys.argv else [a for a in sys.argv[1:] if not a.startswith("-")]
    if not names:
        sys.exit(__doc__)
    for name in names:
        file = ROOT / f"tools/comfyui/recipes/{name}.json"
        recipe = json.loads(file.read_text(encoding="utf-8")) if file.exists() else {}
        print("\n".join(trim_character(base / name, recipe)) or f"{name}: nothing to do")
