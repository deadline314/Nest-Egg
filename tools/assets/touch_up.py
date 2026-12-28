#!/usr/bin/env python3
"""Small repairs drawn on finished character parts (NE-626): what is left of a neighbouring part, a corner cut off straight, a missing sole.

The recipe lists them in order, in texture pixels of the part:

    "touch_up": {"armor_forearm": [{"erase": [[x, y], ...]}, {"ink": [[x, y], ...], "width": 4}, {"paint": [[x, y], ...], "like": [x, y]},
                                   {"add": [[x, y], ...], "like": [x, y]}, {"match": [[x, y], ...], "like": [x, y]}]}

erase: the area goes. ink: a line in the colour of outlines, only where the part is. paint: the area takes the colour found at `like`, the shape
stays; with "around_ink": true the dark lines in it stay too. add: new area behind what is there, in the colour at `like`. match: the area shifts to the colour at `like` and keeps its folds and lines.
close: gaps narrower than "width" inside the area are filled with the colours beside them (a crack between a neck and its collar).
even: the outline inside the area is drawn again as one smooth line; "width" is how many pixels of steps and corners go (a cut that follows single pixels).
tone: {"tone": [dark, light], "to": [dark, light]} moves the whole picture from its own shadow and light colour to another part's (skin that is a
shade off from the face); outlines stay.
like is a place on the part, or a colour as [blue, green, red] when it has to come from another part.
grow: the picture gets this many empty rows on top, as the first step (skin that goes on up under the hair); the places after it count from the new top.
"soft": n lets the edge of any of them run out over about n pixels.

    D:/ComfyUI/.venv/Scripts/python.exe tools/assets/touch_up.py <character> ... [--root=<folder of characters>] | --test

character.json notes "touched_up" on the texture, so running it again changes nothing; build_character.py runs it after every cut."""
import json
import re
import sys
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit_joints import read, write  # noqa: E402
from fit_hips import marked  # noqa: E402

FINE = 8                 # areas and lines are drawn this many times larger, for soft edges
INK = (22, 16, 16)       # blue, green, red


def drawn(shape: tuple, points: list, width: float = 0.0) -> np.ndarray:
    """How much of each pixel the area (or the line of this width) covers, 0..1."""
    big = np.zeros((shape[0] * FINE, shape[1] * FINE), np.uint8)
    spots = np.round(np.array(points, float) * FINE).astype(np.int32)
    if width:
        cv2.polylines(big, [spots], False, 255, max(int(round(width * FINE)), 1), cv2.LINE_AA)
    else:
        cv2.fillPoly(big, [spots], 255)
    return cv2.resize(big, (shape[1], shape[0]), interpolation=cv2.INTER_AREA).astype(np.float32) / 255.0


def like(picture: np.ndarray, spot: list) -> np.ndarray:
    if len(spot) == 3:
        return np.array(spot, np.float32)
    x, y = (int(v) for v in spot)
    around = picture[max(y - 2, 0):y + 3, max(x - 2, 0):x + 3]
    solid = around[around[..., 3] > 200]
    if not len(solid):
        raise SystemExit(f"touch_up: nothing is drawn at {spot}")
    return np.median(solid[:, :3], axis=0)


def close_gaps(out: np.ndarray, area: np.ndarray, width: int) -> None:
    """Pixels in gaps narrower than width take the colour of the nearest solid pixel."""
    solid = (out[..., 3] > 250).astype(np.uint8)
    disc = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (width | 1, width | 1))
    padded = cv2.copyMakeBorder(solid, width, width, width, width, cv2.BORDER_CONSTANT, value=0)
    closed = cv2.morphologyEx(padded, cv2.MORPH_CLOSE, disc)[width:-width, width:-width]
    gap = (closed > 0) & (solid == 0) & area
    if not gap.any():
        raise SystemExit("touch_up: close found no gap to fill")
    _, nearest = cv2.distanceTransformWithLabels(1 - solid, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    colours = np.zeros((nearest.max() + 1, 3), np.float32)
    colours[nearest[solid > 0]] = out[solid > 0, :3]
    out[gap, :3] = colours[nearest[gap]]
    out[gap, 3] = 255


def even_edge(out: np.ndarray, area: np.ndarray, width: float) -> None:
    """The outline inside the area, smoothed over width pixels and inked again; colours reach out to it from inside."""
    edge = cv2.copyMakeBorder((out[..., 3] > 127).astype(np.float32), 40, 40, 40, 40, cv2.BORDER_REPLICATE)
    smooth = cv2.GaussianBlur(edge, (0, 0), width)[40:-40, 40:-40]
    shape = np.clip((smooth - 0.5) * width * 2.5 + 0.5, 0, 1)
    inner = cv2.erode((out[..., 3] > 250).astype(np.uint8), np.ones((3, 3), np.uint8))
    _, nearest = cv2.distanceTransformWithLabels(1 - inner, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    colours = np.zeros((nearest.max() + 1, 3), np.float32)
    colours[nearest[inner > 0]] = out[inner > 0, :3]
    ink = np.clip(2.6 - (smooth - 0.5) * width * 2.5, 0, 1)[..., None]      # about two pixels inside the new line
    drawn_again = colours[nearest] * (1 - ink) + np.array(INK, np.float32) * ink
    near = (area * (cv2.GaussianBlur(edge, (0, 0), 1)[40:-40, 40:-40] < 0.999) + area * (np.abs(smooth - 0.5) < 0.499) > 0.5)
    out[near, :3] = drawn_again[near]
    out[..., 3] = out[..., 3] * (1 - area) + shape * 255 * area


def repair(picture: np.ndarray, steps: list[dict]) -> np.ndarray:
    out = picture.astype(np.float32)
    for step in steps:
        if "grow" in step:
            out = np.pad(out, ((int(step["grow"]), 0), (0, 0), (0, 0)))
            continue
        if "tone" in step:
            for c in range(3):
                own, to = (sorted([INK[c], float(dark[c]), float(light[c]), 255.0]) for dark, light in (step["tone"], step["to"]))
                out[..., c] = np.interp(out[..., c], own, to)
            continue
        kind = next((k for k in ("erase", "ink", "paint", "add", "match", "close", "even") if k in step), None)
        if kind is None:
            raise SystemExit(f"touch_up: a step needs grow, tone, erase, ink, paint, add, match, close or even: {step}")
        cover = drawn(out.shape[:2], step[kind], float(step.get("width", 3)) if kind == "ink" else 0.0)
        if "soft" in step:
            cover = cv2.GaussianBlur(cover, (0, 0), float(step["soft"]))
        if kind == "erase":
            out[..., 3] *= 1 - cover
            continue
        if kind == "close":
            close_gaps(out, cover > 0.5, int(step["width"]))
            continue
        if kind == "even":
            even_edge(out, cover, float(step["width"]))
            continue
        colour = np.array(INK, np.float32) if kind == "ink" else like(out, step["like"])
        if kind == "add":
            alpha = out[..., 3] / 255.0
            total = alpha + cover * (1 - alpha)
            out[..., :3] = (out[..., :3] * alpha[..., None] + colour * (cover * (1 - alpha))[..., None]) / np.maximum(total, 1e-3)[..., None]
            out[..., 3] = total * 255
        elif kind == "match":
            own = out[(cover > 0.9) & (out[..., 3] > 200), :3]
            out[..., :3] *= 1 + (colour / np.maximum(np.median(own, axis=0), 1) - 1) * cover[..., None]
        else:
            if step.get("around_ink"):
                cover = cover * np.clip((out[..., :3].max(axis=2) - 45) / 40, 0, 1)
            out[..., :3] += (colour - out[..., :3]) * cover[..., None]
    return np.clip(np.round(out), 0, 255).astype(np.uint8)


def taller(text: str, name: str, rows: int) -> str:
    """The texture entry with its height and pivot moved down by the rows added on top."""
    start = re.search(rf'"{re.escape(name)}": \{{\s*"file"', text).start()
    for key in ("size", "pivot"):
        found = re.compile(rf'("{key}": \[\s*[-\d.]+,\s*)([-\d.]+)').search(text, start)
        number = json.loads(found[2]) + rows
        text = text[:found.start()] + found[1] + str(round(number, 2)) + text[found.end():]
    return text


def touch_up_character(folder: Path, wanted: dict) -> list[str]:
    path = folder / "character.json"
    text, done = path.read_text(encoding="utf-8"), []
    textures = json.loads(text)["textures"]
    for name, steps in wanted.items():
        if name not in textures:
            raise SystemExit(f"{folder.name}: touch_up names {name}, which it has no texture for")
        if textures[name].get("touched_up"):
            continue
        file = folder / textures[name]["file"]
        write(file, repair(read(file), steps))
        text = marked(text, name, "touched_up")
        grown = sum(int(step.get("grow", 0)) for step in steps)
        if grown:
            text = taller(text, name, grown)
            for beside in (file.with_name(file.stem + "_n.png"), folder / textures[name].get("glow", "none")):  # same size as the picture they belong to
                if beside.is_file():
                    write(beside, np.pad(read(beside), ((grown, 0), (0, 0), (0, 0))))
        done.append(f"{folder.name}/{name}: {len(steps)} small repairs")
    if done:
        path.write_text(text, encoding="utf-8", newline="\n")
    return done


def test() -> None:
    part = np.zeros((40, 40, 4), np.uint8)
    part[10:30, 10:30] = (90, 120, 150, 255)
    out = repair(part, [{"erase": [[10, 10], [20, 10], [20, 20], [10, 20]]}, {"add": [[10, 30], [30, 30], [30, 35], [10, 35]], "like": [25, 25]}, {"ink": [[25, 10], [25, 30]], "width": 4}])
    lined = repair(out, [{"paint": [[10, 10], [30, 10], [30, 30], [10, 30]], "like": [20, 32], "around_ink": True}])
    faded = repair(out, [{"erase": [[10, 0], [40, 0], [40, 15], [10, 15]], "soft": 4}])
    folded = part.copy()
    folded[10:30, 12:14, :3] //= 2
    folded = repair(folded, [{"match": [[10, 10], [30, 10], [30, 30], [10, 30]], "like": [45, 60, 75]}])
    assert tuple(folded[20, 20, :3]) == (45, 60, 75) and abs(int(folded[20, 12, 2]) - 38) < 2
    toned = repair(np.array([[(97, 120, 208, 255), (161, 189, 253, 255), (*INK, 255)]], np.uint8), [{"tone": [[97, 120, 208], [161, 189, 253]], "to": [[103, 113, 176], [160, 178, 236]]}])
    assert [tuple(c) for c in toned[0, :, :3]] == [(103, 113, 176), (160, 178, 236), INK]
    split = part.copy()
    split[10:30, 19:21, 3] = 0
    whole = repair(split, [{"close": [[0, 0], [40, 0], [40, 40], [0, 40]], "width": 5}])
    assert (whole[13:27, 10:30, 3] == 255).all() and not whole[:10, :, 3].any() and tuple(whole[20, 19, :3]) == (90, 120, 150)
    stairs = part.copy()
    stairs[10:30:4, 29] = stairs[11:30:4, 29] = 0
    calm = repair(stairs, [{"even": [[24, 14], [40, 14], [40, 26], [24, 26]], "width": 4}])
    jump = [np.ptp(p[17:23, 20:, 3].astype(float).sum(axis=1)) for p in (stairs, calm)]      # how much the width differs from row to row
    assert jump[1] < 0.4 * jump[0] and (calm[:, :22] == part[:, :22]).all()
    grown = repair(part, [{"grow": 6}, {"add": [[10, 4], [30, 4], [30, 20], [10, 20]], "like": [20, 30]}])
    assert grown.shape == (46, 40, 4) and tuple(grown[8, 20]) == (90, 120, 150, 255) and (grown[16:, 12:28] == part[10:, 12:28]).all()
    entry = json.loads(taller('{"textures": {"a": {"file": "a.png", "size": [4, 5], "pivot": [1, 2]}, "b": {"file": "b.png", "size": [40, 40], "pivot": [3.5, 30.25]}}}', "b", 6))["textures"]
    assert entry["b"]["size"] == [40, 46] and entry["b"]["pivot"] == [3.5, 36.25] and entry["a"]["size"] == [4, 5]
    assert 0 < faded[17, 25, 3] < 255 and faded[29, 25, 3] == 255
    assert lined[20, 25, 0] < 40
    assert out[15, 15, 3] == 0 and tuple(out[32, 20]) == (90, 120, 150, 255) and out[20, 25, 0] < 40 and tuple(out[25, 15]) == (90, 120, 150, 255)


if __name__ == "__main__":
    if "--test" in sys.argv:
        sys.exit(test())
    base = Path(next((a[7:] for a in sys.argv if a.startswith("--root=")), ROOT / "art/characters"))
    names = [a for a in sys.argv[1:] if not a.startswith("-")]
    if not names:
        sys.exit(__doc__)
    for name in names:
        wanted = json.loads((ROOT / f"tools/comfyui/recipes/{name}.json").read_text(encoding="utf-8")).get("touch_up", {})
        print("\n".join(touch_up_character(base / name, wanted)) or f"{name}: nothing to do")
