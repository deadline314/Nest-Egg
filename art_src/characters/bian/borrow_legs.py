"""Bian's hips and legs under the coat are the ones drawn without it (NE-559): the long skirt hides them in his own picture.

    python art_src/characters/bian/borrow_legs.py      runs from the recipe (source_rebuilds) before the textures are cut

Both pictures have the same canvas, pose and joints, so the refined parts fit as they are.
"""
import shutil
from pathlib import Path

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / "bian_uncoated/07_refined"

if __name__ == "__main__":
    for part in ("pelvis", "leg_upper", "leg_lower", "foot"):
        shutil.copyfile(SOURCE / f"{part}.png", HERE / "07_refined" / f"{part}.png")
    print("bian: pelvis and legs taken from bian_uncoated")
