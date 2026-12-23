"""The neon rim painted on the resident is pure magenta and stays that way under every light: it looks like a badly cut-out edge (NE-603).
Turns it into a dim violet of the same drawing. Run after build_character.py: D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/resident/soften_rim.py"""
from pathlib import Path

import numpy as np
from PIL import Image

PARTS = Path(__file__).resolve().parents[3] / "art/characters/resident/parts"
VIOLET = np.array([92, 58, 128], float)  # a rim next to dark blue and grey cloth: visible, not glowing


def main() -> None:
    for path in sorted(PARTS.glob("*.png")):
        if path.stem.endswith("_n"):
            continue
        picture = np.array(Image.open(path).convert("RGBA"))
        r, g, b = (picture[..., i].astype(float) for i in range(3))
        magenta = np.minimum(r, b) - g  # 0 for cloth, skin and hair
        weight = np.clip((magenta - 18) / 30, 0, 1)[..., None]
        if not weight.any():
            continue
        shade = np.clip(np.maximum(r, b) / 215, 0, 1)[..., None]
        picture[..., :3] = np.round(picture[..., :3] * (1 - weight) + VIOLET * shade * weight)
        Image.fromarray(picture).save(path, optimize=True)
        print(path.stem, int((weight[..., 0] > 0).sum()))


if __name__ == "__main__":
    main()
