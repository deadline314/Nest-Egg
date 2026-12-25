"""Lay the drawn kneeling pieces on Bian's skeleton (NE-559): the bent hip and thigh for both outfits, the skirt of the coat for the coated one.

    python art_src/characters/bian_poses/register.py        writes poses/low_kneel/ of bian and bian_uncoated; the recipes call it (source_rebuilds)

A piece is moved, turned and scaled so that its own joints fall on the joints of the standing picture; nothing is stretched.
"""
import json
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
CHARACTERS = ROOT / "art_src/characters"
JOINTS = {name: np.array(p, float) for name, p in json.loads((ROOT / "tools/comfyui/specs/bian_side.json").read_text(encoding="utf-8"))["joints"].items()}

# --- the near thigh with the seat, from the picture without the coat
THIGH_FROM, HIP, KNEE = "kneel_bare_s55941.png", np.array([470.0, 850.0]), np.array([880.0, 862.0])
THIGH = [(352, 764), (610, 760), (700, 770), (905, 784), (960, 830), (956, 900), (930, 940), (880, 952), (830, 950), (600, 976), (440, 972), (384, 962), (348, 880)]
# --- the skirt of the coat, from the picture with it
SKIRT_FROM, SKIRT_HIP, SKIRT_SCALE = "kneel_coat_s55931.png", np.array([290.0, 654.0]), 1.17
SKIRT = [(205, 535), (300, 540), (404, 564), (430, 576), (372, 600), (369, 650), (363, 720), (354, 780), (341, 838), (325, 886), (331, 930), (331, 970), (360, 976), (356, 992),
         (270, 993), (50, 988), (50, 962), (100, 953), (138, 945), (149, 912), (134, 812), (126, 790), (136, 680), (160, 590)]
COAT, SOAKED = np.array([84.0, 89.0, 97.0]), np.array([27.0, 32.0, 40.0])  # dry and wet cloth of the graded standing picture


def picture(name: str) -> np.ndarray:
    return np.array(Image.open(HERE / name).convert("RGBA")).astype(np.float32)


def cut(image: np.ndarray, outline: list) -> np.ndarray:
    mask = np.zeros(image.shape[:2], np.uint8)
    cv2.fillPoly(mask, [np.array(outline, np.int32)], 255)
    r, b = image[..., 0], image[..., 2]
    floor = (r - b > 26) & (image[..., :3].mean(-1) > 95)  # the strip of ground painted under him
    keep = (mask > 0) & (image[..., 3] > 200) & ~(cv2.dilate(floor.astype(np.uint8), np.ones((3, 3))) > 0)
    count, label, stats, _ = cv2.connectedComponentsWithStats(keep.astype(np.uint8), connectivity=4)
    keep = label == 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
    out = image.copy()
    out[..., 3] = cv2.GaussianBlur(cv2.erode(keep.astype(np.float32), np.ones((3, 3))), (0, 0), 0.8) * 255.0
    return out


def lay(image: np.ndarray, matrix: np.ndarray, start: np.ndarray, target: np.ndarray) -> Image.Image:
    warp = np.column_stack([matrix, target - matrix @ start]).astype(np.float32)
    flat = image.copy()
    flat[..., :3] *= flat[..., 3:] / 255.0
    out = cv2.warpAffine(flat, warp, (1024, 1536), flags=cv2.INTER_AREA if np.linalg.det(matrix) < 1 else cv2.INTER_CUBIC).clip(0, 255)
    out[..., :3] = np.where(out[..., 3:] > 0, out[..., :3] / np.maximum(out[..., 3:], 1e-3) * 255.0, 0)
    return Image.fromarray(out.clip(0, 255).round().astype(np.uint8))


def turn(source: np.ndarray, target: np.ndarray) -> np.ndarray:
    """The similarity that takes the direction and length of `source` to `target`."""
    c, s = np.dot(source, target) / np.dot(source, source), (source[0] * target[1] - source[1] * target[0]) / np.dot(source, source)
    return np.array([[c, -s], [s, c]])


def save(image: Image.Image, skin: str, part: str) -> None:
    folder = CHARACTERS / skin / "poses/low_kneel"
    folder.mkdir(parents=True, exist_ok=True)
    image.save(folder / f"{part}.png")
    print(f"{skin}/low_kneel/{part}: {image.getbbox()}")


if __name__ == "__main__":
    thigh = lay(cut(picture(THIGH_FROM), THIGH), turn(KNEE - HIP, JOINTS["knee"] - JOINTS["hip"]), HIP, JOINTS["hip"])
    for skin in ("bian", "bian_uncoated"):
        save(thigh, skin, "leg_upper")
    coat = picture(SKIRT_FROM)
    dry = cut(coat, [(160, 590), (370, 610), (366, 700), (140, 700)])
    pixels = dry[(dry[..., 3] > 0) & (dry[..., :3].mean(-1) > 90)][:, :3]
    skirt = cut(coat, SKIRT)
    cloth = skirt[..., 2] >= skirt[..., 0]  # not the wine-red lining
    cloth |= skirt[..., :3].max(-1) - skirt[..., :3].min(-1) < 12
    light = skirt[..., :3].mean(-1) * COAT.mean() / np.median(pixels.mean(-1))
    share = np.clip((light - SOAKED.mean()) / (COAT.mean() - SOAKED.mean()), 0, 1)[..., None]
    hue = (COAT / COAT.mean()) * share + (SOAKED / SOAKED.mean()) * (1 - share)
    skirt[cloth, :3] = (light[..., None] * hue)[cloth]
    dirt = (skirt[..., 0] - skirt[..., 2] > 6) & (skirt[..., 1] - skirt[..., 2] > 2) & (skirt[..., 3] > 0)  # ground seen under the fold of the hem
    body = (skirt[..., 3] > 127).astype(np.uint8)
    rim = (body > 0) & (cv2.erode(body, np.ones((5, 5))) == 0)  # the cut runs just inside the drawn outline: draw it again
    skirt[dirt | rim, :3] = (15, 17, 21)
    save(lay(skirt, np.eye(2) * SKIRT_SCALE, SKIRT_HIP, JOINTS["hip"]), "bian", "pelvis")
    # the hanging skirt has nothing to show while he kneels: a scrap of its own cloth that stays behind the drawn one
    base = np.array(Image.open(CHARACTERS / "bian/base_rgba.png").convert("RGBA"))
    scrap = np.zeros_like(base)
    x, y = (int(v) for v in JOINTS["coat_root"])
    scrap[y + 20:y + 44, x - 60:x - 36] = base[y + 20:y + 44, x + 50:x + 74]
    for part in ("coat_tail", "coat_far"):
        save(Image.fromarray(scrap), "bian", part)
