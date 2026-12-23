"""Make the apron that whole_limbs.py left on the pelvis picture a part of its own (NE-603).

    D:/ComfyUI/.venv/Scripts/python.exe tools/comfyui/split_apron.py --character ch2_hawker

Why: an apron that is one piece with the pelvis hangs straight through the floor when its wearer sits or squats. As a part on two bones it
lies on the thigh and hangs down past the knee, like Ali's. Run it after whole_limbs.py; running it twice changes nothing.
spec["apron"] = {"left": x, "top": y,       texture pixels of parts/pelvis.png: the back edge of the apron and the waist band
                 "trousers": [r, g, b],     what the pelvis shows where the apron used to be
                 "spring": {...}}           the two springs' numbers; see "drape" in humanoid_animator.gd
"""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
BONES = ("coat_1", "coat_2")


def dump(path: Path, data: dict) -> None:
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--character", required=True)
    name = parser.parse_args().character
    spec = json.loads((ROOT / f"tools/comfyui/specs/{name}_side.json").read_text(encoding="utf-8"))
    cfg = spec["apron"]
    folder = ROOT / "art/characters" / name
    look = json.loads((folder / "character.json").read_text(encoding="utf-8"))
    if "apron" in look["textures"]:
        print(f"[split_apron] {name}: the apron is already a part of its own")
        return
    rig_path = ROOT / f"art/rigs/{name}.json"
    rig = json.loads(rig_path.read_text(encoding="utf-8"))
    pivot = np.array(look["textures"]["pelvis"]["pivot"])
    per_px = float(spec["tex_px_per_wp"])
    source = Image.open(folder / "parts/pelvis.png").convert("RGBA")
    left, top = cfg["left"], cfg["top"]
    # the pelvis keeps the waist and a round hip; the trousers' colour is what shows when the apron lifts
    thigh = next(b for b in rig["bones"] if b["name"] == "leg_front_lower")["pos"][1] * per_px
    radius = float(cfg["hip"])
    keep = Image.new("L", source.size, 0)
    draw = ImageDraw.Draw(keep)
    draw.rectangle((0, 0, source.width, int(pivot[1])), fill=255)
    draw.ellipse((pivot[0] - radius, pivot[1] - radius, pivot[0] + radius, pivot[1] + radius), fill=255)
    for suffix in ("", "_n"):
        path = folder / f"parts/pelvis{suffix}.png"
        picture = np.array(Image.open(path).convert("RGBA"))
        apron = picture[top:, left:].copy()
        flat = (128, 128, 255) if suffix else tuple(cfg["trousers"])
        cloth = picture[top + int(cfg["band"]):, left:]
        cloth[..., :3][cloth[..., 3] > 0] = flat
        cloth[:, int(pivot[0] + radius - 12) - left:] = 0  # must not look out in front of the apron
        picture[..., 3] = np.minimum(picture[..., 3], np.asarray(keep))
        picture[picture[..., 3] == 0] = 0
        height = int(np.nonzero(picture[..., 3].any(1))[0][-1]) + 2
        Image.fromarray(picture[:height]).save(path, optimize=True)
        Image.fromarray(apron).save(folder / f"parts/apron{suffix}.png", optimize=True)
        look["textures"]["pelvis"]["size"] = [source.width, height]
        look["textures"]["apron"] = {"file": "parts/apron.png", "size": [apron.shape[1], apron.shape[0]]}
    root = np.array([pivot[0], top + cfg["band"] / 2.0])
    look["textures"]["apron"]["pivot"] = [round(float(v), 2) for v in root - (left, top)]
    order = [part["name"] for part in look["parts"]]
    look["parts"].insert(order.index("pelvis") + 1, {"name": "apron", "texture": "apron", "bone": BONES[0], "z": 2,
                                                    "root_attach": True, "bend_partner": BONES[1]})
    offset = (root - pivot) / per_px
    knee = (thigh - (root - pivot)[1]) / per_px
    bones = [{"name": BONES[0], "parent": "hip", "pos": [round(float(v), 2) for v in offset]},
             {"name": BONES[1], "parent": BONES[0], "pos": [0.0, round(float(knee), 2)]}]
    rig["bones"] += bones
    shared = cfg["spring"]
    rig["springs"] = [{"bone": BONES[0], "rest": 0.0, **shared, "drape": "leg_front_upper", "drape_tip": BONES[1]},
                      {"bone": BONES[1], "rest": 0.0, **shared}]
    dump(folder / "character.json", look)
    dump(rig_path, rig)
    print(f"[split_apron] {name}: apron {look['textures']['apron']}, bones {bones}")


if __name__ == "__main__":
    main()
