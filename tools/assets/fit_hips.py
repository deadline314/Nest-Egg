#!/usr/bin/env python3
"""Lets the thighs and the pelvis run into each other (NE-626).

Both are cut round at the hip so that the leg can turn. The round end of the thigh in front lay on the clothes with a hard edge, and the round end of the
pelvis lay as a light half disc on the far leg, which is darker. Now the thigh fades out above the hip, over the pelvis that is drawn there anyway, and the
pelvis darkens below the hip to the tone of the far leg and ends a little earlier: it came out under the thigh of a seated person as a round without an
outline. Where the pelvis has a hole behind the thigh, the thigh stays, so nothing becomes see-through.

    D:/ComfyUI/.venv/Scripts/python.exe tools/assets/fit_hips.py <character> ... | --all | --test

character.json notes "hip_fitted" on both textures, so running it again changes nothing; build_character.py runs it after every cut.
"hip_garment": true in the recipe: the pelvis carries a short skirt or coat tail that hangs over the legs, so its lower end stays as it is."""
import json
import re
import sys
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit_joints import ease, edges, read, remap, write  # noqa: E402

FADE = (0.1, 0.8)    # the thigh fades out between these heights above the hip, in halves of its width there
DARKEN = (0.0, 0.7)  # the pelvis takes the tone of the far leg between these depths below the hip
DEEP = 0.86          # the round end of the pelvis reaches this far below the hip; deeper it came out under the thigh of a seated person, without an outline
LONG = 1.35          # a pelvis that reaches further below the hip than this (in halves of its own width there) carries a long garment


def ramp(at: np.ndarray, between: tuple) -> np.ndarray:
    return ease(np.clip((at - between[0]) / (between[1] - between[0]), 0, 1))


def marked(text: str, name: str, note: str = "hip_fitted") -> str:
    block = re.search(r'"%s"\s*:\s*\{[^{}]*\}' % re.escape(name), text)
    new = re.sub(r'(\n?[ \t]*)("pivot"\s*:\s*\[[^\]]*\])', lambda m: m.group(0) + "," + (m.group(1) or " ") + f'"{note}": true', block.group(0), count=1)
    return text[:block.start()] + new + text[block.end():]


def fit_character(folder: Path, rig_path: Path | None = None, garment: bool = False) -> list[str]:
    path = folder / "character.json"
    text = path.read_text(encoding="utf-8")
    character = json.loads(text)
    rig = json.loads((rig_path or ROOT / character["rig"].removeprefix("res://")).read_text(encoding="utf-8"))
    bones = {b["name"]: b for b in rig["bones"]}
    parts = {p.get("name", p["texture"]): p for p in character["parts"]}
    names = ("pelvis", "leg_front_upper", "leg_back_upper")
    if any(n not in parts for n in names) or any(bones[n]["parent"] != parts["pelvis"]["bone"] for n in names[1:]):
        return []
    pelvis, front, back = (parts[n] for n in names)
    entries = [character["textures"][p["texture"]] for p in (pelvis, front)]
    if any(e.get("hip_fitted") or e["file"].startswith("..") for e in entries) or front["texture"] != back["texture"]:
        return []
    scale = float(character["texture_scale"])
    body, thigh = (read(folder / e["file"]) for e in entries)
    pivot = np.array(entries[1]["pivot"], float)
    left, right = edges(thigh[..., 3] / 255.0)
    row = int(round(pivot[1]))
    half = (right[row] - left[row]) / 2

    def place(part: dict) -> np.ndarray:   # where the thigh's pivot lies on the picture of the pelvis, at rest
        return np.array(entries[0]["pivot"], float) + (np.array(bones[part["bone"]]["pos"], float) + part.get("offset", [0, 0]) - np.array(pelvis.get("offset", [0, 0]), float)) / scale

    tone = float(back.get("tint", 1.0)) / float(pelvis.get("tint", 1.0))
    rows = np.arange(body.shape[0]) + 0.5
    dark = 1 - (1 - tone) * ramp((rows - place(back)[1]) / half, DARKEN)
    old = body[..., 3].copy()

    up = ramp((pivot[1] - np.arange(thigh.shape[0]) - 0.5) / half, FADE)[:, None]
    yy, xx = np.mgrid[0:thigh.shape[0], 0:thigh.shape[1]].astype(np.float32)
    behind = np.full(thigh.shape[:2], 255, np.uint8)
    ys, xs = np.mgrid[0:body.shape[0], 0:body.shape[1]].astype(np.float32)
    hidden = np.zeros(old.shape, np.float32)   # only what the legs cover at rest gets darker: not a pouch, a tail of cloth or a coat that hangs over them
    for part in (front, back):
        shift = place(part) - pivot
        behind = np.minimum(behind, cv2.remap(old, xx + np.float32(shift[0]), yy + np.float32(shift[1]), cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT))
        hidden = np.maximum(hidden, cv2.remap(thigh[..., 3], xs - np.float32(shift[0]), ys - np.float32(shift[1]), cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT) / 255)
    hip = place(front)
    if garment or np.nonzero(old[:, int(round(hip[0]))] > 128)[0][-1] - hip[1] > LONG * (np.ptp(np.nonzero(old[int(hip[1])] > 128)[0]) / 2):
        hidden[:] = 0
    else:
        x_left, x_right = np.nonzero(old[int(hip[1])] > 128)[0][[0, -1]]
        across = (np.arange(body.shape[1]) + 0.5 - (x_left + x_right) / 2) / ((x_right - x_left) / 2 + 2)
        bottom = hip[1] + DEEP * half * np.sqrt(np.clip(1 - across ** 2, 0, 1))
        body[..., 3] = np.round(old * np.maximum(np.clip(bottom[None, :] - rows[:, None] + 0.5, 0, 1), 1 - cv2.dilate(hidden, np.ones((9, 9), np.uint8))))
    body[..., :3] = np.round(np.clip(body[..., :3] * (1 - (1 - dark[:, None]) * cv2.GaussianBlur(hidden, (0, 0), 3))[..., None], 0, 255))
    held = cv2.GaussianBlur(cv2.erode((behind > 250).astype(np.float32), np.ones((5, 5), np.uint8)), (0, 0), 2)
    thigh[..., 3] = np.round(thigh[..., 3] * (1 - up * held))
    write(folder / entries[0]["file"], body)
    write(folder / entries[1]["file"], thigh)
    for name in (pelvis["texture"], front["texture"]):
        text = marked(text, name)
    path.write_text(text, encoding="utf-8", newline="\n")
    return [f"{folder.name}: hip, half as wide as {half:.0f} px, far leg {tone:.2f}, the pelvis is behind {float(held[up[:, 0] > 0.5][thigh[up[:, 0] > 0.5][:, :, 3] >= 0].mean()):.2f} of the end of the thigh"]


def test() -> None:
    import tempfile
    with tempfile.TemporaryDirectory() as made:
        folder = Path(made)
        body, leg = np.zeros((120, 80, 4), np.uint8), np.zeros((160, 80, 4), np.uint8)
        body[:, 10:70] = leg[:, 10:70] = (200, 200, 200, 255)
        write(folder / "pelvis.png", body)
        write(folder / "leg.png", leg)
        part = {"tint": 1.0, "offset": [0, 0]}
        character = {"texture_scale": 1.0, "textures": {"pelvis": {"file": "pelvis.png", "pivot": [40, 80]}, "leg": {"file": "leg.png", "pivot": [40, 40]}},
            "parts": [part | {"name": "pelvis", "texture": "pelvis", "bone": "hip"}] + [part | {"name": f"leg_{side}_upper", "texture": "leg", "bone": f"leg_{side}_upper", "tint": tint} for side, tint in (("front", 1.0), ("back", 0.6))]}
        (folder / "character.json").write_text(json.dumps(character), encoding="utf-8")
        (folder / "rig.json").write_text(json.dumps({"bones": [{"name": "hip", "pos": [0, 0]}] + [{"name": f"leg_{side}_upper", "parent": "hip", "pos": [0, 0]} for side in ("front", "back")]}), encoding="utf-8")
        assert fit_character(folder, folder / "rig.json") and not fit_character(folder, folder / "rig.json")
        body, leg = read(folder / "pelvis.png"), read(folder / "leg.png")
        assert leg[12, 40, 3] < 40 and leg[60, 40, 3] == 255, "the thigh fades out above the hip only"
        assert body[20, 40, 0] == 200 and body[101, 40, 0] < 170 and body[115, 40, 3] == 0, "the pelvis darkens below the hip and ends in a round"


if __name__ == "__main__":
    if "--test" in sys.argv:
        sys.exit(test())
    base = Path(next((a[7:] for a in sys.argv if a.startswith("--root=")), ROOT / "art/characters"))
    names = [p.parent.name for p in sorted(base.glob("*/character.json"))] if "--all" in sys.argv else [a for a in sys.argv[1:] if not a.startswith("-")]
    if not names:
        sys.exit(__doc__)
    for name in names:
        recipe = ROOT / f"tools/comfyui/recipes/{name}.json"
        garment = recipe.exists() and bool(json.loads(recipe.read_text(encoding="utf-8")).get("hip_garment"))
        print("\n".join(fit_character(base / name, garment=garment)) or f"{name}: nothing to do")
