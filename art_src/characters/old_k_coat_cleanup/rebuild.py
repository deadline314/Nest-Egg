"""Rebuild Old K's local coat repairs from his sleeve-free garment stage."""
from hashlib import sha256
from pathlib import Path
from tempfile import NamedTemporaryFile
import json
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SHADOW_EDGE = [
    (289, 399), (314, 393), (365, 390), (390, 403), (412, 451), (428, 473),
    (435, 502), (446, 557), (445, 614), (446, 652), (438, 714), (415, 735),
    (374, 737), (345, 724), (331, 708), (320, 640), (310, 593), (300, 561),
    (291, 508), (285, 467), (282, 423),
]
ARMHOLE_EDGE = [
    (300, 237), (321, 221), (352, 228), (375, 254), (395, 285),
    (407, 323), (406, 359), (395, 394), (378, 408), (341, 416),
    (313, 408), (294, 384), (283, 347), (286, 302), (292, 263),
]


def checked_image(path, expected):
    if sha256(path.read_bytes()).hexdigest() != expected:
        raise ValueError(f"Review the coat repair registration after the source changes: {path}")
    with Image.open(path) as image:
        return image.convert("RGBA")


def feather(shape, outline, pixels):
    mask = np.zeros(shape, np.uint8)
    cv2.fillPoly(mask, [np.asarray(outline, dtype=np.int32)], 255)
    return np.minimum(cv2.distanceTransform(mask, cv2.DIST_L2, cv2.DIST_MASK_PRECISE) / pixels, 1.0)


def replace_cloth(original, sample, blend, where):
    if original.shape != sample.shape or original.shape[:2] != blend.shape:
        raise ValueError(f"Coat registration dimensions differ: {where}")
    affected = (original[:, :, 3] != 0) & (blend > 0)
    if not affected.any() or sample[:, :, 3][affected].min() < 240:
        raise ValueError(f"Coat repair samples transparent or missing fabric: {where}")
    rgb = original[:, :, :3]
    amount = blend[affected, None]
    result = original.copy()
    result[:, :, :3][affected] = np.rint(
        rgb[affected] * (1.0 - amount) + sample[:, :, :3][affected] * amount
    ).astype(np.uint8)
    return Image.fromarray(result)


def prepare(root):
    sys.path.insert(0, str(root / "tools/comfyui"))
    from cut_layers import part_transform, render_part

    manifest = json.loads((HERE / "sources.json").read_bytes())
    hashes = manifest["source_sha256"]
    stage_path = manifest["source"]
    fabric = np.asarray(checked_image(root / stage_path, hashes[stage_path]))
    spec = json.loads((root / "tools/comfyui/specs/old_k_side.json").read_bytes())
    scale = spec["tex_px_per_wp"] / spec["illustration_px_per_wp"]
    joints = {name: np.asarray(point, dtype=float) * scale for name, point in spec["joints"].items()}
    base = root / "art_src/characters/old_k/overrides"
    shadow = feather(fabric.shape[:2], SHADOW_EDGE, 8.0)
    armhole = feather(fabric.shape[:2], ARMHOLE_EDGE, 17.0)
    # The original stage still has a drawn armhole. Gather brown cloth from a
    # nearby solid section of the same coat for that area.
    y, x = np.indices(fabric.shape[:2], dtype=np.float32)
    plain = cv2.remap(fabric, 327 + (x - 283) * 0.79, 635 + (y - 222) * 0.77, cv2.INTER_LINEAR)
    output = {}
    for part, name in manifest["parts"].items():
        original = checked_image(root / name, hashes[name])
        blend = shadow.copy()
        if part == "pelvis":
            # Below this seam the same piece contains a trouser hip cap.
            blend[spec["parts"]["pelvis"]["y"][1]:, :] = 0.0
        repaired = replace_cloth(
            np.asarray(original), plain if part == "torso" else fabric,
            armhole if part == "torso" else blend, name,
        )
        if part != "torso":
            output[base / "refined" / f"{part}.png"] = repaired
            continue
        transform = part_transform(original, spec["parts"][part], joints, scale)
        if transform is None:
            raise ValueError(f"Could not register {name} to its game texture")
        previous = render_part(original, transform, scale)
        updated = render_part(repaired, transform, scale)
        reference = np.array(checked_image(HERE / "torso-reference.png", manifest["reference_sha256"]))
        if previous.shape != reference.shape or not np.allclose(transform[3], [122.79, 306.17], atol=0.005):
            raise ValueError("The torso has a revised texture size or pivot. Review the coat repair registration.")
        changed = np.any(previous[:, :, :3] != updated[:, :, :3], axis=2)
        reference[changed, :3] = updated[changed, :3]
        output[base / "torso.png"] = Image.fromarray(settle_folds(settle_neck(reference)))
    return output


# The torso part is brightened in the game (character.json "tint") because the coat is dark. The neck skin is painted in the
# same picture, so it is stored that much darker and ends up at the same tone as the head, which has no tint (NE-585).
TORSO_TINT = 1.8
NECK = [(94, 0), (94, 9.5), (104, 16), (118, 26), (128, 35), (138, 46), (147, 55), (154, 63), (157, 62), (160, 55), (168, 47),
        (169, 41.5), (197, 42), (202, 30), (180, 0)]


def settle_neck(torso):
    region = Image.new("L", (torso.shape[1] * 8, torso.shape[0] * 8), 0)
    ImageDraw.Draw(region).polygon([(x * 8, y * 8) for x, y in NECK], fill=255)
    share = np.asarray(region.resize((torso.shape[1], torso.shape[0]), Image.BOX), np.float32)[:, :, None] / 255.0
    result = torso.copy()
    result[:, :, :3] = np.rint(torso[:, :, :3] * (1.0 - share + share / TORSO_TINT))
    return result


# Where the painted-over sleeve meets the old shading the edge is ragged, and it shows as soon as the arm swings forward.
# Two plain fold lines replace it (NE-585). Points are texture pixels, the edge has the shade on its left.
BACK_FOLD = [(24, 205), (30, 235), (33, 265), (34, 300), (38, 334)]
FRONT_FOLD = [(128, 222), (126, 262), (122, 284), (117, 304), (121, 334)]

ARM_SHADOW = [(112, 206), (150, 206), (150, 300), (146, 340), (110, 340)]


def settle_folds(torso):
    height, width = torso.shape[:2]
    y, x = np.mgrid[0:height, 0:width].astype(float)

    def edge(points):
        line = np.interp(np.arange(height), [p[1] for p in points], [p[0] for p in points])
        return np.convolve(np.pad(line, 8, "edge"), np.ones(17) / 17, "valid")[:, None]

    brown = np.median(torso[262:290, 60:66, :3].reshape(-1, 3), 0)
    shade = np.median(torso[270:320, 12:24, :3].reshape(-1, 3), 0)
    rgb = torso[:, :, :3].astype(float)
    back = edge(BACK_FOLD)
    dark = np.clip((back - x) / 1.6 + 0.5, 0, 1)[:, :, None]
    share = (np.clip((y - 218) / 22, 0, 1) * np.clip((56 - x) / 8, 0, 1) * np.clip((x - back + 9) / 4, 0, 1))[:, :, None]
    rgb = rgb * (1 - share) + (brown * (1 - dark) + shade * dark) * share
    share = (np.clip((edge(FRONT_FOLD) - x) / 1.6 + 0.5, 0, 1) * np.clip((y - 224) / 14, 0, 1) * np.clip((x - 90) / 6, 0, 1))[:, :, None]
    rgb = rgb * (1 - share) + brown * share
    # The shadow the hanging arm cast on the coat: it stops dead at the lower edge of this piece, so with the arm raised it reads as a hole.
    region = Image.new("L", (width, height), 0)
    ImageDraw.Draw(region).polygon(ARM_SHADOW, fill=255)
    share = cv2.GaussianBlur(np.asarray(region, np.float32) / 255.0, (9, 9), 0)[:, :, None]
    share = share * np.clip((brown.sum() * 0.93 - rgb.sum(2, keepdims=True)) / (brown.sum() * 0.12), 0, 1)
    result = torso.copy()
    result[:, :, :3] = np.rint(rgb * (1 - share) + brown * share)
    return result


def publish(images):
    for path, image in images.items():
        if path.exists():
            with Image.open(path) as existing:
                if np.array_equal(np.asarray(existing), np.asarray(image)):
                    continue
        path.parent.mkdir(parents=True, exist_ok=True)
        with NamedTemporaryFile(dir=path.parent, suffix=".png", delete=False) as handle:
            temporary = Path(handle.name)
        try:
            image.save(temporary)
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


if __name__ == "__main__":
    publish(prepare(ROOT))