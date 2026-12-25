"""Bian's hands (NE-559): the open palm of his far hand and a fist for each hand, drawn beside his approved open hand.

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/bian/hands/generate.py --seed N      writes hands_s<seed>.png

The fists hold a pure green rod, which cut_hands.py removes: the umbrella handle and the lantern ring pass through where it was.
"""
import argparse
import os
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
SCALE = 3.3  # sheet pixels per pixel of the approved picture
sys.path.insert(0, str(ROOT / "tools/comfyui"))
os.environ.setdefault("OUT_DIR", str(ROOT / "tools/comfyui/out"))


def sheet() -> Path:
    body = np.array(Image.open(ROOT / "art_src/characters/bian/base_rgba.png").convert("RGBA"))
    box = (440, 728, 545, 868)
    hand = body[box[1]:box[3], box[0]:box[2]].copy()
    r, g, b = (hand[..., i].astype(int) for i in range(3))
    from scipy import ndimage
    skin = ndimage.binary_closing(ndimage.binary_opening(r - b > 18), iterations=3)
    skin = ndimage.binary_dilation(ndimage.binary_fill_holes(skin), iterations=2)  # with its ink line
    hand[~skin] = 0
    big = Image.fromarray(hand).resize((round(hand.shape[1] * SCALE), round(hand.shape[0] * SCALE)), Image.LANCZOS).rotate(90, expand=True)
    page = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    page.alpha_composite(big, (20, 90))
    out = HERE / "sheet.png"
    page.save(out)
    return out


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, required=True)
    ap.add_argument("--sheet-only", action="store_true")
    args = ap.parse_args()
    reference = sheet()
    if not args.sheet_only:
        from comfy_api import qwen
        prompt = (HERE / "prompt.txt").read_text(encoding="utf-8").strip()
        made = qwen("This is an RGBA image with transparency. " + prompt + " The image has alpha channel and the background is transparent.",
                    images=[str(reference)], seed=args.seed, resolution=0, prefix=f"bian_hands_s{args.seed}")[0]
        shutil.copy(made, HERE / f"hands_s{args.seed}.png")
        print(f"hands_s{args.seed}.png")
