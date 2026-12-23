"""Rebuild the limbs of a character from one clean picture per limb (NE-603).

    D:/ComfyUI/.venv/Scripts/python.exe tools/comfyui/whole_limbs.py --character trooper [--redraw leg] [--out DIR]

Why: make_parts.py cut the older enemies from one side view in which the far leg shows behind the near one and armour covers the joints, and
filled the holes from other pictures. A thigh and a shin then come from different pictures: steps, straight cuts, bits of the other leg.
What: the near limb is cut in one piece out of a stage picture in which nothing covers it ("cut"); only where there is no such picture does
Qwen Image 2.1 redraw it alone in the very same place ({"from", "seed"}): faithful for a leg, but an arm came out as a different arm.
Both halves of a limb are cut from that one picture and overlap by exactly the length the engine bends (limb_zone), so in the overlap they
show the same pixels at every angle. The hidden hip end of the thigh takes the pixels of the pelvis it lies on.
spec["whole_limbs"] = {"body": "Q",                          the stage picture with the arm (and armour) gone: torso, pelvis, hip end of the
                                                             thigh; {"from": "P", "seed": 1} draws it when there is none
                       "leg": {"cut": "body",                body, base, design or a stage name; outline in 08_whole/leg_mask.png
                               "patch": [[x, y], ...]},      area taken from base_rgba.png (a knee pad that never comes off);
                                                             "add" / "drop": lists of polygons to correct the outline by hand
                       "arm": {"cut": "P"},                  or {"from": "base", "seed": 1, "erase": [[[x, y], ...]]} to draw it
                                                             "over": "sleeve" or "glove" for an arm whose cuff ends at the hand: what lies
                                                             on top there; outline of the hand (glove with its cuff) in 08_whole/hand_mask.png
                                                             "dim": {"area": [[x, y], ...], "by": 1.7} for skin on a part whose "tint"
                                                             brightens the cloth
                       "hem": 662,                           y of the hem of a coat that covers the hip: it stays on the pelvis
                       "skirt": [[x, y], ...],               outline below the hip of a long coat or an apron: with "hem", only this stays
                                                             on the pelvis and the near leg is drawn behind it
                       "neck": [[x, y], ...],                outline of the neck on the body picture, when the old torso has none
                       "rim": 9,                             px of pale rim to take off the stage picture (less for cloth without an outline)
                       "plates": {"from": "base", "seed": 1, "parts": {"armor_knee": {}}},
                                                             armour of the leg, cut from the armoured picture without the near arm;
                                                             outline in 08_whole/<part>_mask.png, "add" / "drop" as above
                       "mend": {"torso": {"from": "P",       parts that are good but for one area: take it from this picture (holes where the
                                "area": [[x, y], ...],       arm was are closed with the shade of the cloth around them) ...
                                "drop": [[x, y], ...]}},     ... and wipe off what belongs to another part (a cap drawn on the torso)
                       "scrap": [[[x, y], ...]],             coloured bits beside the body to wipe off the stage pictures
                       "keep": ["torso"]}                    parts that stay as they are
Outputs: <work>/08_whole/<part>.png (full canvas), <char>/parts/<part>.png (+ _n, _glow), size and pivot in character.json.
Nothing else in character.json or the rig changes. Rerunning without --redraw only cuts again.
"""
import argparse
import json
import shutil
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from cut_layers import make_normal_map, part_transform, render_part  # noqa: E402
from cut_rig_parts import glow_layer  # noqa: E402
from refine_parts import defringe  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
HEAD, TAIL = "This is an RGBA image with transparency. ", " The image has alpha channel and the background is transparent."
SAME = ("all at exactly the same position, size, drawing style, colours and outlines. {drop} It is complete: one clean continuous black outline "
        "on the front and on the back, the upper end closes in a smooth round shape, nothing else in the picture.")
PROMPTS = {
    "leg": "Keep only the near leg of <image1>, the leg closest to the viewer: the hip, the thigh, the knee, the shin and the boot, "
           + SAME.format(drop="Remove the head, the torso, the arm, the hand, the belt and the whole far leg with its boot."),
    "arm": "Keep only the near arm of <image1>: the shoulder, the upper arm, the elbow, the forearm and the hand, "
           + SAME.format(drop="Remove the head, the torso, the belt, the legs and the boots."),
    "body": "Remove the near arm of <image1> completely, from the shoulder to the fingertips, and paint the side of the torso, the waist and the "
            "hip that were behind it: the clothes simply continue there, plain and closed, with no hole, no sleeve opening and no stump. Keep the "
            "head, the torso, the belt, the legs and the boots at exactly the same position, size, drawing style, colours and outlines.",
}
PROMPTS["plates"] = PROMPTS["body"].replace("the clothes simply continue there", "the clothes and the armour plate of the thigh simply continue there").replace(
    "the belt, the legs", "the belt, the armour plates of the hip, the thigh, the knee and the shin, the legs")
FIRST = {"base": "base_rgba.png", "design": "01_design/cel_rgba.png"}  # the first drawing of a character, before any stage
SPILL = 3  # px a half reaches past the bending zone, so rounding never opens a line


def load(path: Path) -> np.ndarray:
    with Image.open(path) as image:
        return np.array(image.convert("RGBA"))


def peel(rgba: np.ndarray, reach: int = 9) -> np.ndarray:
    """Take the pale rim off a stage picture: from the outside inwards up to the black outline, never deeper than `reach` px, and only where
    there is an outline to stop at."""
    solid = (rgba[:, :, 3] > 127).astype(np.uint8)
    solid = cv2.morphologyEx(solid, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    depth = cv2.distanceTransform(cv2.copyMakeBorder(solid, 1, 1, 1, 1, cv2.BORDER_CONSTANT), cv2.DIST_L2, 5)[1:-1, 1:-1]
    dark = ((rgba[:, :, :3].max(axis=2) < 72) & (solid > 0)).astype(np.uint8)
    pale = ((solid == 0) | ((dark == 0) & (depth <= reach))).astype(np.uint8)
    canvas = cv2.copyMakeBorder(pale, 1, 1, 1, 1, cv2.BORDER_CONSTANT, value=1)
    cv2.floodFill(canvas, np.zeros((canvas.shape[0] + 2, canvas.shape[1] + 2), np.uint8), (0, 0), 2)
    rim = (canvas[1:-1, 1:-1] == 2) & (solid > 0)
    stop = cv2.dilate((dark & (depth <= reach + 3)).astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * reach + 1,) * 2)) > 0
    keep = ((solid > 0) & ~(rim & stop)).astype(np.uint8)
    keep = cv2.morphologyEx(keep, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    out = rgba.copy()
    out[:, :, 3] = np.minimum(rgba[:, :, 3], np.rint(cv2.GaussianBlur(keep.astype(np.float32), (0, 0), 0.8) * 255)).astype(np.uint8)
    return out


def stage(work: Path, name: str, cfg: dict) -> np.ndarray:
    """A stage picture without its pale rim and without the coloured scraps listed in "scrap"."""
    if name in FIRST:  # no pale rim there, only its own thin line
        return wipe(load(work / FIRST[name]), cfg)
    return peel(wipe(load(work / f"04_stages/{name}.png"), cfg), cfg.get("rim", 9))


def wipe(picture: np.ndarray, cfg: dict) -> np.ndarray:
    for shape in cfg.get("scrap", []):
        picture[cv2.fillPoly(np.zeros(picture.shape[:2], np.uint8), [np.int32(shape)], 1) > 0] = 0
    return picture


def main_piece(mask: np.ndarray) -> np.ndarray:
    """The largest connected area of a mask."""
    _, labels, stats, _ = cv2.connectedComponentsWithStats(mask.astype(np.uint8))
    return labels == 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA])) if len(stats) > 1 else mask


def register(limb: np.ndarray, source: np.ndarray, where: str) -> np.ndarray:
    """Put the drawn limb back where it was: the model keeps the drawing but likes to enlarge it to fill the picture. Matching details give
    one scale and one shift (a rotation or a mirror image is a drawing we do not want)."""
    def grey(rgba: np.ndarray) -> np.ndarray:
        alpha = rgba[:, :, 3:4] / 255.0
        return cv2.cvtColor(np.rint(rgba[:, :, :3] * alpha + 128 * (1 - alpha)).astype(np.uint8), cv2.COLOR_RGB2GRAY)

    sift = cv2.SIFT_create(contrastThreshold=0.01)
    points, marks = sift.detectAndCompute(grey(limb), (limb[:, :, 3] > 127).astype(np.uint8))
    points_to, marks_to = sift.detectAndCompute(grey(source), (source[:, :, 3] > 127).astype(np.uint8))
    pairs = [m for m, n in cv2.BFMatcher().knnMatch(marks, marks_to, k=2) if m.distance < 0.75 * n.distance]
    if len(pairs) < 12:
        raise ValueError(f"{where}: only {len(pairs)} details match the source picture; draw it again with another seed")
    a = np.float32([points[m.queryIdx].pt for m in pairs])
    b = np.float32([points_to[m.trainIdx].pt for m in pairs])
    matrix, good = cv2.estimateAffinePartial2D(a, b, method=cv2.RANSAC, ransacReprojThreshold=4.0, maxIters=5000)
    scale, turn = float(np.hypot(matrix[0, 0], matrix[1, 0])), float(np.degrees(np.arctan2(matrix[1, 0], matrix[0, 0])))
    print(f"  {where}: scale {scale:.3f}, turn {turn:.2f} deg, shift {matrix[0, 2]:.1f},{matrix[1, 2]:.1f}, {int(good.sum())}/{len(pairs)} details agree")
    if good.sum() < 10 or abs(turn) > 3.0 or not 0.3 < scale < 2.0:
        raise ValueError(f"{where}: does not line up with the source picture; draw it again with another seed")
    premultiplied = limb.astype(np.float32)
    premultiplied[:, :, :3] *= premultiplied[:, :, 3:4] / 255.0
    fine = 4  # warpAffine cannot average, so shrink from a finer canvas: thin outlines break up otherwise
    size = (limb.shape[1], limb.shape[0])
    moved = cv2.resize(cv2.warpAffine(premultiplied, np.vstack([matrix * fine + [[0, 0, (fine - 1) / 2]] * 2]), (size[0] * fine, size[1] * fine)),
                       size, interpolation=cv2.INTER_AREA)
    moved[:, :, :3] /= np.maximum(moved[:, :, 3:4] / 255.0, 1e-3)
    return np.clip(np.rint(moved), 0, 255).astype(np.uint8)


def draw(kind: str, cfg: dict, work: Path, character: str, again: bool) -> np.ndarray:
    """The limb alone, on the canvas of the source picture."""
    target = work / "08_whole" / f"{kind}.png"
    source = work / ("base_rgba.png" if cfg.get("from", "base") == "base" else f"04_stages/{cfg['from']}.png")
    if again or not target.is_file():
        from comfy_api import qwen
        target.parent.mkdir(exist_ok=True)
        asked = source
        if cfg.get("erase"):  # what the model must not take for the near limb is simply not in the picture it gets
            shown = load(source)
            for shape in cfg["erase"]:  # one at a time: fillPoly leaves the overlap of two outlines in one call untouched
                shown[cv2.fillPoly(np.zeros(shown.shape[:2], np.uint8), [np.int32(shape)], 1) > 0] = 0
            asked = target.with_name(f"{kind}_source.png")
            Image.fromarray(shown).save(asked)
        made = qwen(HEAD + cfg.get("prompt", PROMPTS[kind]) + TAIL, images=[str(asked)], seed=cfg.get("seed", 602),
                    prefix=f"{character}_whole_{kind}", resolution=0)[0]
        if load(made).shape != load(source).shape:
            raise ValueError(f"{made}: the edit changed the canvas of {source}")
        shutil.copy(made, target)
    limb = load(target)
    solid = (limb[:, :, 3] > 127).astype(np.uint8)
    count, labels, stats, _ = cv2.connectedComponentsWithStats(solid, connectivity=8)
    if count < 2:
        raise ValueError(f"{target}: the picture is empty")
    main = labels == 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
    limb[cv2.dilate(main.astype(np.uint8), np.ones((5, 5), np.uint8)) == 0] = 0
    return register(defringe(limb, 2), load(source), f"{character}/{kind}")


def take(kind: str, cfg: dict, picture: np.ndarray, work: Path, near: dict, reach: int, open_end: tuple | None = None) -> np.ndarray:
    """The limb cut out of a picture in which it lies free, nothing redrawn. The outline is 08_whole/<limb>_mask.png (sam_masks.segment_points);
    SAM leaves specks and stops short of the black line, so close it, fill it and let it grow into the line."""
    path = work / "08_whole" / f"{kind}_mask.png"
    if cfg.get("add") and not path.is_file():  # a plate with straight edges is quicker traced by hand
        found = np.zeros(picture.shape[:2], bool)
    else:
        with Image.open(path) as image:
            found = np.array(image.convert("L")) > 127
    if found.shape != picture.shape[:2]:
        raise ValueError(f"{path}: size {found.shape} differs from the picture {picture.shape[:2]}")
    limb = picture.copy()
    if cfg.get("patch"):  # something that never comes off (a knee pad) is only on the base picture
        area = cv2.fillPoly(np.zeros(found.shape, np.uint8), [np.int32(cfg["patch"])], 1) > 0
        base = load(work / "base_rgba.png")
        area &= base[:, :, 3] > 127
        limb[area] = base[area]
        found |= area
    for shape in cfg.get("add", []):  # corners SAM missed, traced by hand
        found |= cv2.fillPoly(np.zeros(found.shape, np.uint8), [np.int32(shape)], 1) > 0
    if kind == "leg" and "lower_outline" in near:
        found |= cv2.fillPoly(np.zeros(found.shape, np.uint8), [np.int32(near["lower_outline"])], 1) > 0
    solid = limb[:, :, 3] > 127
    if cfg.get("drop"):  # and what it took of the neighbour
        for shape in cfg["drop"]:
            solid &= cv2.fillPoly(np.zeros(found.shape, np.uint8), [np.int32(shape)], 1) == 0
    ring = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (15, 15))
    mask = main_piece(cv2.morphologyEx((found & solid).astype(np.uint8), cv2.MORPH_CLOSE, ring) > 0) & solid
    outlines, _ = cv2.findContours(mask.astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    mask = cv2.drawContours(np.zeros(found.shape, np.uint8), outlines, -1, 1, cv2.FILLED) > 0
    grown = cv2.dilate(mask.astype(np.uint8), np.ones((2 * reach + 1,) * 2, np.uint8)) > 0
    mask |= grown & (limb[:, :, :3].max(axis=2) < 48) & solid
    soft = np.clip((cv2.GaussianBlur(mask.astype(np.float32), (0, 0), 2.5) - 0.5) * 4 + 0.5, 0.0, 1.0)
    # where the limb was cut from what lay behind it there may be no line: every other edge of the drawing has one
    depth = cv2.distanceTransform((soft > 0.5).astype(np.uint8), cv2.DIST_L2, 5)
    inside = cv2.erode(solid.astype(np.uint8), np.ones((9, 9), np.uint8)) > 0
    line = (np.clip(4.0 - depth, 0.0, 1.0) * inside)[:, :, None] * 0.85
    if open_end is not None:  # a sleeve runs into the shoulder of the jacket without a line
        a, b = open_end
        length = float(np.linalg.norm(b - a))
        line *= sum(beyond(found.shape, a, b, a, length * step) for step in np.linspace(0.3, 0.6, 16))[:, :, None] / 16.0
    limb[:, :, :3] = np.rint(limb[:, :, :3] * (1 - line) + np.array([8, 10, 16]) * line)
    limb[:, :, 3] = np.rint(limb[:, :, 3] * soft).astype(np.uint8)
    limb[limb[:, :, 3] == 0] = 0
    return limb


def beyond(shape: tuple, a: np.ndarray, b: np.ndarray, at: np.ndarray, distance: float) -> np.ndarray:
    """Pixels further than `distance` past the point `at` in the direction a -> b (feathered over one pixel)."""
    axis = (b - a) / np.linalg.norm(b - a)
    ys, xs = np.mgrid[0:shape[0], 0:shape[1]]
    return np.clip((xs - at[0]) * axis[0] + (ys - at[1]) * axis[1] - distance + 0.5, 0.0, 1.0)


def disc(shape: tuple, centre: np.ndarray, radius: float) -> np.ndarray:
    ys, xs = np.mgrid[0:shape[0], 0:shape[1]]
    return np.clip(radius - np.hypot(xs - centre[0], ys - centre[1]) + 0.5, 0.0, 1.0)


def across(alpha: np.ndarray, a: np.ndarray, b: np.ndarray, at: np.ndarray) -> tuple[np.ndarray, float]:
    """Middle and half width of the limb where the joint `at` crosses it, measured at right angles to a -> b."""
    axis = (b - a) / np.linalg.norm(b - a)
    side = np.array([axis[1], -axis[0]])
    reach = {}
    for sign in (-1, 1):
        step = 0
        while step < 400:
            x, y = np.rint(at + side * sign * (step + 1)).astype(int)
            if not (0 <= y < alpha.shape[0] and 0 <= x < alpha.shape[1]) or alpha[y, x] < 128:
                break
            step += 1
        reach[sign] = step
    if reach[-1] + reach[1] < 6:
        raise ValueError(f"the joint {at.tolist()} does not lie on the limb: check spec.joints or the drawn picture")
    return at + side * (reach[1] - reach[-1]) / 2.0, (reach[1] + reach[-1]) / 2.0


def cover(picture: np.ndarray, mask: np.ndarray) -> np.ndarray:
    result = picture.copy()
    result[:, :, 3] = np.rint(picture[:, :, 3] * np.clip(mask, 0.0, 1.0)).astype(np.uint8)
    result[result[:, :, 3] == 0] = 0
    return result


def straighten(limb: np.ndarray, start: np.ndarray, joint: np.ndarray, end: np.ndarray, zone: float) -> tuple[np.ndarray, np.ndarray]:
    """The rig's rest pose is a straight limb, the drawing is a little bent: turn everything past the joint in line with the upper half, smoothly
    over the bending zone. Otherwise the two halves show the overlap at different angles and their corners stick out. Also returns the new end."""
    a, b = joint - start, end - joint
    angle = float(np.arctan2(b[1], b[0]) - np.arctan2(a[1], a[0]))
    angle = (angle + np.pi) % (2 * np.pi) - np.pi
    axis = a / np.linalg.norm(a)
    ys, xs = np.mgrid[0:limb.shape[0], 0:limb.shape[1]].astype(np.float32)
    dx, dy = xs - joint[0], ys - joint[1]
    t = np.clip((dx * axis[0] + dy * axis[1]) / zone * 0.5 + 0.5, 0.0, 1.0)
    turn = angle * t * t * (3.0 - 2.0 * t)
    cos, sin = np.cos(turn), np.sin(turn)
    premultiplied = limb.astype(np.float32)
    premultiplied[:, :, :3] *= premultiplied[:, :, 3:4] / 255.0
    out = cv2.remap(premultiplied, np.float32(joint[0] + dx * cos - dy * sin), np.float32(joint[1] + dx * sin + dy * cos), cv2.INTER_CUBIC)
    out[:, :, :3] /= np.maximum(out[:, :, 3:4] / 255.0, 1e-3)
    out = np.clip(np.rint(out), 0, 255).astype(np.uint8)
    out[out[:, :, 3] == 0] = 0
    return out, joint + axis * np.linalg.norm(b)


def tip(limb: np.ndarray, a: np.ndarray, b: np.ndarray) -> tuple[np.ndarray, float]:
    """Round end of a shin or forearm at the joint `b`: as wide as the limb a little above it, not as the boot or fist that starts there."""
    middle, half = across(limb[:, :, 3], a, b, b)
    above = across(limb[:, :, 3], a, b, b + (a - b) * 0.18)[1]
    return (middle, half) if half <= above * 1.15 else (b, min(half, above * 1.1))


def end_split(limb: np.ndarray, a: np.ndarray, b: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Masks at the joint `b`: what turns with the foot or hand, and what stays on the shin or forearm. They share the round tip; an instep or
    thumb that starts above the joint line belongs to the foot or hand alone, or it stays behind as a spike when that turns."""
    shape = limb.shape[:2]
    middle, half = tip(limb, a, b)
    length = float(np.linalg.norm(b - a))
    axis = (b - a) / length
    ys, xs = np.mgrid[0:shape[0], 0:shape[1]]
    up = np.clip(-((xs - b[0]) * axis[0] + (ys - b[1]) * axis[1]) / (0.18 * length), 0.0, 1.0)
    centre, above = across(limb[:, :, 3], a, b, b + (a - b) * 0.18)
    # from the round tip the limb may widen to what it measures at the top of this band: a forearm that tapers keeps its sides
    drift = middle + up[:, :, None] * (centre - (b + (a - b) * 0.18) + b - middle)
    side = np.abs((xs - drift[:, :, 0]) * axis[1] - (ys - drift[:, :, 1]) * axis[0])
    room = half + up * max(above - half, 0.0) + 5.0 * (up > 0.0)
    outside = np.clip(side - room + 0.5, 0.0, 1.0) * ((up > 0.0) & (up < 1.0))
    shared = np.clip(side - room + 14.5, 0.0, 1.0) * (cv2.dilate((outside * limb[:, :, 3] > 40).astype(np.uint8), np.ones((31, 31), np.uint8)) > 0) * (up < 1.0)
    past, round_end = beyond(shape, a, b, b, 0.0), disc(shape, middle, half)
    return np.maximum.reduce([past, round_end, outside, shared]), np.maximum((1.0 - past) * (1.0 - outside), round_end)


def cuff_split(limb: np.ndarray, hand: np.ndarray, a: np.ndarray, b: np.ndarray, over: str) -> tuple[np.ndarray, np.ndarray]:
    """Hand and forearm apart at the edge of the cuff. The one below goes on under the cuff in its own colours, so nothing opens when the hand
    turns, and no strip of sleeve turns along with the hand."""
    solid = limb[:, :, 3] > 127
    hand = main_piece(cv2.morphologyEx((hand & solid).astype(np.uint8), cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8)) > 0)
    axis = (b - a) / np.linalg.norm(b - a)
    side = np.array([axis[1], -axis[0]])
    ys, xs = np.mgrid[0:limb.shape[0], 0:limb.shape[1]].astype(np.float32)
    along = (xs - b[0]) * axis[0] + (ys - b[1]) * axis[1]
    # whatever lies past the middle of the hand is hand, whatever SAM thought of it: the outline, a nail, a gap between two fingers
    middle = float(np.median(along[hand]))
    near = cv2.dilate(hand.astype(np.uint8), np.ones((13, 13), np.uint8)) > 0
    hand = main_piece((hand | (near & (limb[:, :, :3].max(axis=2) < 60)) | (along > middle)) & solid)
    hand = (cv2.GaussianBlur(hand.astype(np.float32), (0, 0), 3.0) > 0.5) & solid
    fore = cv2.morphologyEx((solid & ~hand).astype(np.uint8), cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (13, 13))) > 0
    below, sign = (hand, 1.0) if over == "sleeve" else (fore, -1.0)
    # its last straight cross-section goes on as far as a circle around the joint: a round end stays where it is, however far the hand turns
    across_it = (xs - b[0]) * side[0] + (ys - b[1]) * side[1]
    edge = float(np.percentile(along[below] * sign, 3 if over == "sleeve" else 0.5)) * sign + 6.0 * sign
    rim = across_it[below & (abs(along - edge) < 5.0)]
    low, high = float(np.percentile(rim, 1)), float(np.percentile(rim, 99))
    ball = disc(solid.shape, b + side * (low + high) * 0.5, (high - low) * 0.5)
    past = np.clip((edge - along) * sign, 0.0, None)
    own = limb.astype(np.float32) * below[:, :, None]
    own[:, :, :3] *= own[:, :, 3:4] / 255.0
    grown = cv2.remap(own, xs + np.float32(past * sign * axis[0]), ys + np.float32(past * sign * axis[1]), cv2.INTER_LINEAR)
    grown[:, :, :3] /= np.maximum(grown[:, :, 3:4] / 255.0, 1e-3)
    reach = np.maximum(ball, along * sign > 0.0)
    line = np.clip(4.0 - cv2.distanceTransform((reach > 0.5).astype(np.uint8), cv2.DIST_L2, 5), 0.0, 1.0)[:, :, None] * 0.85
    grown[:, :, :3] = grown[:, :, :3] * (1 - line) + np.array([8, 10, 16]) * line
    grown[:, :, 3] *= reach
    grown = np.clip(np.rint(grown), 0, 255).astype(np.uint8)
    lower = np.where((past <= 0.0)[:, :, None], limb * below[:, :, None], grown)
    soft = cv2.GaussianBlur((fore if over == "sleeve" else hand).astype(np.float32), (0, 0), 0.8)
    upper = cover(limb, np.clip(soft * 2.0, 0.0, 1.0) * solid)
    return (lower, upper) if over == "sleeve" else (upper, lower)


def under_skirt(leg: np.ndarray, hem: float, top: float) -> np.ndarray:
    """A coat hangs over the hip: the thigh below it is cloth, so mirror the strip under the hem upwards instead of taking the coat along."""
    first, span = int(hem) + 8, 48
    rows = np.arange(leg.shape[0])
    ramp = np.abs((first - rows) % (2 * span))
    source = np.where(rows < first, first + np.minimum(ramp, 2 * span - ramp), rows)
    out = leg[source].copy()
    out[: max(int(top), 0)] = 0
    return out


def halves(limb: np.ndarray, start: np.ndarray, joint: np.ndarray, end: np.ndarray, zone: float) -> tuple[np.ndarray, np.ndarray]:
    """Upper and lower half of one limb (masks); they share everything the engine bends around the joint."""
    shape = limb.shape[:2]
    upper = 1.0 - beyond(shape, start, joint, joint, zone + SPILL)
    lower = beyond(shape, start, joint, joint, -zone - SPILL)
    return upper, lower


def refined(work: Path, name: str) -> np.ndarray:
    """The newest full-canvas picture of a part."""
    return load(next(path for path in (work / f"{folder}/{name}.png" for folder in ("overrides/refined", "07_refined", "06_parts")) if path.is_file()))


def mend(part: np.ndarray, fix: dict, source: np.ndarray | None) -> np.ndarray:
    shape, out = part.shape[:2], part.copy()
    if fix.get("area"):
        area = cv2.fillPoly(np.zeros(shape, np.uint8), [np.int32(fix["area"])], 1) > 0
        solid = (source[:, :, 3] > 127).astype(np.uint8)
        outlines, _ = cv2.findContours(solid, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
        hole = (cv2.drawContours(np.zeros(shape, np.uint8), outlines, -1, 1, cv2.FILLED) > 0) & (solid == 0) & area
        new = source.copy()
        if hole.any():
            wide = cv2.dilate(hole.astype(np.uint8), np.ones((31, 31), np.uint8)) > 0
            cloth = wide & (solid > 0) & (source[:, :, :3].max(axis=2) > 60)
            patch = cv2.dilate(hole.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
            new[patch] = [*np.rint(np.median(source[cloth][:, :3], axis=0) * 0.5), 255]
        if fix.get("inside", True):  # never past the outline and the waist cut the part has now
            old = cv2.morphologyEx((part[:, :, 3] > 40).astype(np.uint8), cv2.MORPH_CLOSE, np.ones((41, 41), np.uint8))
            new[cv2.dilate(old, np.ones((5, 5), np.uint8)) == 0] = 0
        out[area] = new[area]
    if fix.get("drop"):
        out[cv2.fillPoly(np.zeros(shape, np.uint8), [np.int32(fix["drop"])], 1) > 0] = 0
    out[~main_piece(out[:, :, 3] > 0)] = 0
    return out


def cut(spec: dict, cfg: dict, limbs: dict[str, np.ndarray], body: np.ndarray | None, collar: np.ndarray | None, head: np.ndarray | None,
        fraction: float, hand: np.ndarray | None = None) -> tuple[dict[str, np.ndarray], dict]:
    J = {name: np.array(point, float) for name, point in spec["joints"].items()}
    parts: dict[str, np.ndarray] = {}
    moved: dict[str, dict[str, np.ndarray]] = {}  # where the end of a straightened limb went
    if "leg" in limbs:
        leg, hip, knee, ankle = limbs["leg"], J["hip"], J["knee"], J["ankle"]
        shape, hem = leg.shape[:2], cfg.get("hem")
        if hem and "from" not in cfg["leg"]:  # a leg that was drawn has its thigh
            leg = under_skirt(leg, hem, hip[1] - 120)
        zone = fraction * float(np.linalg.norm(knee - hip))
        parts["foot"] = cover(leg, end_split(leg, knee, ankle)[0])
        leg, ankle = straighten(leg, hip, knee, ankle, zone)
        moved["leg_lower"] = {"ankle": ankle}
        upper, lower = halves(leg, hip, knee, ankle, zone)
        parts["leg_lower"] = cover(leg, lower * end_split(leg, knee, ankle)[1])
        thigh = leg
        round_top = disc(shape, *across(leg[:, :, 3], hip, knee, hip + (knee - hip) * 0.02))
        above = 1.0 - beyond(shape, hip, knee, hip, 0.0)
        if body is not None and not hem:  # above the hip joint the thigh is pinned to the pelvis: show the very same pixels there
            blend = np.clip(1.0 - beyond(shape, hip, knee, hip, 0.0) - 0.0, 0.0, 1.0)
            fade = np.clip(0.5 - ((np.mgrid[0:shape[0], 0:shape[1]][0] - hip[1]) / max(zone * 0.6, 1.0)), 0.0, 1.0)
            share = (np.maximum(blend, fade) * (body[:, :, 3] / 255.0))[:, :, None]
            thigh = leg.copy()
            thigh[:, :, :3] = np.rint(leg[:, :, :3] * (1 - share) + body[:, :, :3] * share)
            thigh[:, :, 3] = np.where(above > 0.5, body[:, :, 3], leg[:, :, 3])
        parts["leg_upper"] = cover(thigh, upper * np.maximum(1.0 - above, round_top))
        if body is not None:
            waist = J["waist"]
            bend = fraction * float(np.linalg.norm(waist - hip)) * 0.5 + spec["seam"]
            belly = 1.0 - beyond(shape, waist, hip, waist, bend)
            rows = np.mgrid[0:shape[0], 0:shape[1]][0]
            # the body picture has a head: above the neck joint only the slope of the shoulder is body, the neck is the collar of the old part
            face = cv2.dilate((head[:, :, 3] > 40).astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
            if cfg.get("neck"):  # traced on the body picture: the old part has bits of the helmet where its neck should be
                face = cv2.fillPoly(np.zeros(shape, np.uint8), [np.int32(cfg["neck"])], 1) == 0
                collar = np.zeros_like(collar)
            trunk = main_piece((body[:, :, 3] > 40) & ((rows >= J["neck"][1]) | ~face))
            if not cfg.get("neck"):
                trunk &= rows >= J["neck"][1] - zone * 0.6
            trunk = cv2.dilate(trunk.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
            torso = np.where((trunk & (body[:, :, 3] > collar[:, :, 3] * (rows < J["neck"][1])))[:, :, None], body, collar * (rows < J["neck"][1])[:, :, None])
            parts["torso"] = cover(torso, belly)
            centre, half = across(body[:, :, 3], waist, hip, hip)
            below = np.where(rows > hem, 1.0, 0.0) if hem else beyond(shape, waist, hip, hip, 0.0)
            if cfg.get("skirt"):
                below = ((rows > hip[1]) & (cv2.fillPoly(np.zeros(shape, np.uint8), [np.int32(cfg["skirt"])], 1) == 0)).astype(float)
            parts["pelvis"] = cover(body, beyond(shape, waist, hip, waist, -bend) * np.maximum(1.0 - below, disc(shape, centre, half * 0.96)))
    if "arm" in limbs:
        arm, shoulder, elbow, palm = limbs["arm"], J["shoulder"], J["elbow"], J["palm"]
        shape = arm.shape[:2]
        above = palm + (elbow - palm) * 0.12  # the wrist was marked by hand, often on the edge of the arm: a hand that turns there swings out
        palm = palm + across(arm[:, :, 3], elbow, palm, above)[0] - above
        moved["hand"] = {"palm": palm}
        zone = fraction * float(np.linalg.norm(elbow - shoulder))
        if hand is not None:
            parts["hand"], arm = cuff_split(arm, hand, elbow, palm, cfg["arm"]["over"])
        else:
            parts["hand"] = cover(arm, end_split(arm, elbow, palm)[0])
        arm, palm = straighten(arm, shoulder, elbow, palm, zone)
        moved["arm_lower"] = {"palm": palm}
        upper, lower = halves(arm, shoulder, elbow, palm, zone)
        # past the shoulder joint only its round end: SAM runs on along the seam of the collar
        middle, half = across(arm[:, :, 3], shoulder, elbow, shoulder)
        parts["arm_upper"] = cover(arm, upper * np.maximum(beyond(shape, shoulder, elbow, shoulder, 0.0), disc(shape, middle, half * 1.08)))
        parts["arm_lower"] = cover(arm, lower if hand is not None else lower * end_split(arm, elbow, palm)[1])
    for picture in parts.values():
        picture[cv2.dilate(main_piece(picture[:, :, 3] > 40).astype(np.uint8), np.ones((3, 3), np.uint8)) == 0] = 0
    return {name: picture for name, picture in parts.items() if name in spec["parts"] and name not in cfg.get("keep", [])}, moved


def write(spec: dict, parts: dict[str, np.ndarray], moved: dict, work: Path, char_dir: Path, out: Path) -> None:
    k = spec["tex_px_per_wp"] / spec["illustration_px_per_wp"]
    joints = {name: np.array(point, float) * k for name, point in spec["joints"].items()}
    text = (char_dir / "character.json").read_text(encoding="utf8")
    skin = json.loads(text)
    (out / "parts").mkdir(parents=True, exist_ok=True)
    for name, picture in parts.items():
        source = Image.fromarray(picture)
        source.save(work / "08_whole" / f"{name}.png")
        part = {key: value for key, value in spec["parts"][name].items() if key not in ("y", "crop_phase")}
        transform = part_transform(source, part, joints | {point: at * k for point, at in moved.get(name, {}).items()}, k)
        rgba = render_part(source, transform, k)
        entry = skin["textures"][name]
        entry["size"] = [transform[1], transform[2]]
        entry["pivot"] = [round(float(v), 2) for v in transform[3]]
        entry["note"] = "由 tools/comfyui/whole_limbs.py 從完整的單一肢體圖切出"
        Image.fromarray(rgba).save(out / entry["file"])
        Image.fromarray(make_normal_map(rgba)).save(out / entry["file"].replace(".png", "_n.png"))
        if "glow" in entry:
            threshold = spec.get("glow_threshold", {})
            glow = glow_layer(rgba[:, :, :3], rgba[:, :, 3], spec["glow"][name], threshold.get("sat", 140), threshold.get("val", 190))
            if glow is None:
                del entry["glow"]
            else:
                Image.fromarray(glow).save(out / entry["glow"])
        print(f"  {name}: {transform[1]}x{transform[2]} pivot={entry['pivot']}")
    if spec["whole_limbs"].get("arm", {}).get("over") == "sleeve":  # the hand goes into the sleeve, so the sleeve is drawn over it
        order = {"hand_front": 9, "arm_front_lower": 10, "hand_back": -7, "arm_back_lower": -6}
        for part in skin["parts"]:
            part["z"] = order.get(part["name"], part["z"])
    if "skirt" in spec["whole_limbs"]:  # it hangs over both legs down to the knee
        for part in skin["parts"]:
            if part["name"] in ("leg_front_upper", "leg_front_lower", "foot_front"):
                part["z"] = -1
    (out / "character.json").write_text(json.dumps(skin, ensure_ascii=False, indent=2) + "\n", encoding="utf8", newline="\n")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--character", required=True)
    ap.add_argument("--redraw", default="", help="limbs to ask the model for again")
    ap.add_argument("--out", help="write here instead of art/characters/<id>")
    args = ap.parse_args()
    spec = json.loads((ROOT / f"tools/comfyui/specs/{args.character}_side.json").read_text(encoding="utf8"))
    cfg = spec["whole_limbs"]
    work, char_dir = ROOT / "art_src/characters" / args.character, ROOT / "art/characters" / args.character
    again = args.redraw.split(",")
    body = None
    if isinstance(cfg.get("body"), dict):
        body = wipe(draw("body", cfg["body"], work, args.character, "body" in again), cfg)
    elif "body" in cfg:
        body = stage(work, cfg["body"], cfg)
    limbs = {}
    for kind in ("leg", "arm"):
        if kind in cfg and "cut" in cfg[kind]:
            name = cfg[kind]["cut"]
            picture = body if name == "body" else stage(work, name, cfg)
            open_end = tuple(np.array(spec["joints"][joint], float) for joint in ("shoulder", "elbow")) if name in FIRST and kind == "arm" else None
            limbs[kind] = take(kind, cfg[kind], picture, work, spec.get("near_leg", {}), cfg.get("line", 5), open_end)
            if "dim" in cfg[kind]:
                bare = cv2.fillPoly(np.zeros(picture.shape[:2], np.uint8), [np.int32(cfg[kind]["dim"]["area"])], 1) > 0
                limbs[kind][bare, :3] = np.rint(limbs[kind][bare, :3] / cfg[kind]["dim"]["by"])
        elif kind in cfg:
            limbs[kind] = draw(kind, cfg[kind], work, args.character, kind in again)
    hand = load(work / "08_whole/hand_mask.png")[:, :, 0] > 127 if cfg.get("arm", {}).get("over") else None
    collar = head = None
    if body is not None:
        collar, head = refined(work, "torso"), refined(work, "head")
    parts, moved = cut(spec, cfg, limbs, body, collar, head, spec.get("limb_zone", 0.3), hand)
    if "plates" in cfg:
        armoured = draw("plates", cfg["plates"], work, args.character, "plates" in again)
        for name, outline in cfg["plates"]["parts"].items():
            parts[name] = take(name, outline, armoured, work, {}, outline.get("line", 1))
    for name, fix in cfg.get("mend", {}).items():
        parts[name] = mend(refined(work, name), fix, stage(work, fix["from"], cfg) if "from" in fix else None)
    write(spec, parts, moved, work, char_dir, Path(args.out) if args.out else char_dir)


if __name__ == "__main__":
    main()
