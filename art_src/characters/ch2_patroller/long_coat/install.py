"""Puts the separate coat skirt and hip pouch (NE-530) on the patroller: textures, parts, bones and springs from coat_parts.json.
Run again after tools/comfyui/build_character.py --steps textures, which cuts pelvis and skirt as one picture.
The thigh and the trouser seat are trimmed where the coat always covers them, so neither shows below the hem when he sits on the floor.
Every part then loses the pale halo of the old background on its edge pixels, which showed up as white dots against a dark wall."""
import json
import re
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).parent
ROOT = HERE.parents[3]
CHARACTER = ROOT / "art/characters/ch2_patroller"
RIG = ROOT / "art/rigs/ch2_patroller.json"
sys.path.insert(0, str(ROOT / "tools/comfyui"))
from cut_layers import make_normal_map  # noqa: E402
from refine_parts import defringe  # noqa: E402


def save(path: Path, data: dict) -> None:
    text = json.dumps(data, ensure_ascii=False, indent=2)
    text = re.sub(r'("joint_edges": )\[([^]]*)\]', lambda m: m[1] + "[" + ", ".join(m[2].split()).replace(",,", ",") + "]", text)
    path.write_text(text + "\n", encoding="utf8", newline="\n")


coat = json.loads((HERE / "coat_parts.json").read_text(encoding="utf8"))
character = json.loads((CHARACTER / "character.json").read_text(encoding="utf8"))
for name, texture in coat["textures"].items():
    shutil.copy(HERE / f"{name}.png", CHARACTER / "parts" / f"{name}.png")
    character["textures"][name] = {**texture, "note": "由 art_src/characters/ch2_patroller/long_coat/install.py 裝上"}
for path in sorted((CHARACTER / "parts").glob("*.png")):
    if path.stem.endswith("_n"):
        continue
    before = np.array(Image.open(path).convert("RGBA"))
    after = defringe(before, 1)
    if path.stem in coat["textures"] or (before != after).any():
        Image.fromarray(after).save(path)
        Image.fromarray(make_normal_map(after)).save(path.with_name(path.stem + "_n.png"))
added = {part["name"] for part in coat["parts_to_add"]}
character["parts"] = [part for part in character["parts"] if part["name"] not in added] + coat["parts_to_add"]
save(CHARACTER / "character.json", character)

rig = json.loads(RIG.read_text(encoding="utf8"))
bones = {bone["name"] for bone in coat["rig_bones_to_add"]}
rig["bones"] = [bone for bone in rig["bones"] if bone["name"] not in bones] + coat["rig_bones_to_add"]
rig["springs"] = [spring for spring in rig["springs"] if spring.get("bone") not in bones and spring.get("id") != coat["rig_spring_to_remove"]] + coat["rig_springs_to_add"]
save(RIG, rig)
