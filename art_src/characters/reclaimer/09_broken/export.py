"""Cut stump.png and dropped.png into the game's pictures: parts/leg_stump.png (same pivot and place as leg_upper) and parts/leg_dropped.png
(pivot at the knee, shin straight down). Run after draw.py: D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/reclaimer/09_broken/export.py"""
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
sys.path.insert(0, str(ROOT / "tools/comfyui"))
sys.path.insert(0, str(HERE))
from cut_layers import make_normal_map  # noqa: E402
from draw import JOBS, ZOOM  # noqa: E402

BLEND = 640  # canvas row: above it the stump is the very picture of the whole thigh


def clean(name: str) -> np.ndarray:
    """Without the faint haze and the loose bits the model leaves beside the leg."""
    picture = np.array(Image.open(HERE / f"{name}.png"))
    count, label, stats, _ = cv2.connectedComponentsWithStats((picture[..., 3] > 60).astype(np.uint8), connectivity=8)
    largest = 1 + int(np.argmax(stats[1:count, cv2.CC_STAT_AREA]))
    picture[label != largest] = 0
    return picture


def cut(name: str, axis: tuple, pivot: np.ndarray, size: tuple, at: tuple, k: float) -> tuple[np.ndarray, np.ndarray]:
    """The picture in the frame of a bone from axis[0] to axis[1]; also the canvas row of every pixel."""
    down = (axis[1] - axis[0]) / np.linalg.norm(axis[1] - axis[0])
    right = np.array([down[1], -down[0]])
    corner = pivot - right * at[0] / k - down * at[1] / k
    x, y = JOBS[name]["window"][:2]
    matrix = np.column_stack([right / k, down / k, corner])
    to_file = matrix * ZOOM
    to_file[:, 2] = (corner - (x, y)) * ZOOM
    source = clean(name).astype(np.float32)
    source[..., :3] *= source[..., 3:] / 255
    step = ZOOM / k  # file pixels per game pixel: blur first, so that thin lines do not break up
    source = cv2.GaussianBlur(source, (0, 0), step * 0.4)
    out = cv2.warpAffine(source, to_file, size, flags=cv2.INTER_LINEAR | cv2.WARP_INVERSE_MAP)
    out[..., :3] = np.where(out[..., 3:] > 0, out[..., :3] * 255 / np.maximum(out[..., 3:], 1), 0)
    grid = np.arange(size[1])[:, None] * matrix[1, 1] + np.arange(size[0])[None] * matrix[1, 0] + matrix[1, 2]
    return np.clip(out, 0, 255).astype(np.uint8), grid


def main() -> None:
    spec = json.loads((ROOT / "tools/comfyui/specs/reclaimer_side.json").read_text(encoding="utf-8"))
    joints = {name: np.array(spec["joints"][name], float) for name in ("hip", "knee", "ankle")}
    k = spec["tex_px_per_wp"] / spec["illustration_px_per_wp"]
    folder = ROOT / "art/characters/reclaimer"
    look_path = folder / "character.json"
    look = json.loads(look_path.read_text(encoding="utf-8"))
    whole = np.array(Image.open(folder / "parts/leg_upper.png").convert("RGBA"))
    pivot = look["textures"]["leg_upper"]["pivot"]
    stump, rows = cut("stump", (joints["hip"], joints["knee"]), joints["hip"], whole.shape[1::-1], pivot, k)
    stump = np.where((rows < BLEND)[..., None], whole, stump)
    dropped, _ = cut("dropped", (joints["knee"], joints["ankle"]), joints["knee"], (400, 700), (200, 200), k)
    for name, picture, at in (("leg_stump", stump, pivot), ("leg_dropped", dropped, (200, 200))):
        ys, xs = np.nonzero(picture[..., 3] > 8)
        x0, y0, x1, y1 = max(xs.min() - 2, 0), max(ys.min() - 2, 0), xs.max() + 3, ys.max() + 3
        picture = picture[y0:y1, x0:x1]
        Image.fromarray(picture).save(folder / f"parts/{name}.png", optimize=True)
        Image.fromarray(make_normal_map(picture)).save(folder / f"parts/{name}_n.png", optimize=True)
        look["textures"][name] = {"file": f"parts/{name}.png", "size": [picture.shape[1], picture.shape[0]],
                                  "pivot": [round(float(at[0] - x0), 2), round(float(at[1] - y0), 2)]}
        print(name, look["textures"][name])
    look_path.write_text(json.dumps(look, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
