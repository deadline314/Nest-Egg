"""The far hand's fist (NE-559), redrawn over a sketch: in the first sheet its fingers ran along the rod instead of around it.

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/bian/hands/far_fist.py --seed N [--sketch-only]    writes far_fist_s<seed>.png
"""
import argparse
import os
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
sys.path.insert(0, str(ROOT / "tools/comfyui"))
os.environ.setdefault("OUT_DIR", str(ROOT / "tools/comfyui/out"))
SKIN, SHADE, INK, NAIL = (181, 156, 134, 255), (126, 110, 99, 255), (18, 16, 16, 255), (200, 178, 156, 255)
PROMPT = (
    "Left: a finished drawing of a man's right hand gripping a green rod. Keep it exactly as it is. Right: a rough sketch of his LEFT hand gripping a second green rod, "
    "seen from the palm side. Redraw the right hand properly in exactly the same style, skin colour, size and line weight as the left drawing: a large bony hand of a "
    "sixty-year-old man, thin bold black outlines, flat colour with one hard-edged darker shade, big knuckles. Keep the pose of the sketch: the wrist enters from the left, "
    "the palm lies behind the rod, the four fingers come around the right side of the rod and lie horizontally across the front of it, stacked one above the other, "
    "with their four fingertips and short fingernails pointing left; the thumb comes from the upper left and lies across the front of the rod on top of the index finger. "
    "The rod is a plain flat pure bright green vertical stick that shows only above and below the hand. Exactly four fingers and one thumb. No sleeve, no text, no glow.")


def sketch() -> Path:
    page = Image.new("RGBA", (1024, 640), (0, 0, 0, 0))
    near = Image.open(HERE / "hands_s55921.png").convert("RGBA").crop((10, 460, 450, 910))
    page.alpha_composite(near, (20, 90))
    d = ImageDraw.Draw(page)
    d.rectangle((795, 90, 834, 545), fill=(20, 225, 20, 255))
    d.polygon([(530, 262), (610, 262), (668, 214), (760, 196), (880, 206), (902, 240), (902, 424), (850, 452), (740, 462), (650, 440), (606, 418), (540, 418)], fill=SHADE, outline=INK, width=5)
    d.polygon([(533, 265), (612, 265), (668, 262), (728, 300), (735, 400), (700, 436), (650, 430), (606, 400), (540, 400)], fill=SKIN)
    for left, top, right, bottom in ((742, 390, 884, 442), (726, 344, 906, 396), (722, 294, 914, 350), (734, 246, 908, 300)):  # little finger first
        d.rounded_rectangle((left, top, right, bottom), 25, fill=SKIN, outline=INK, width=5)
        d.rounded_rectangle((left + 6, top + 13, left + 30, bottom - 13), 9, fill=NAIL, outline=INK, width=3)
        d.line((right - 62, top + 8, right - 58, bottom - 10), fill=INK, width=3)
    thumb = [(628, 262), (668, 212), (740, 190), (836, 196), (866, 216), (862, 242), (836, 252), (750, 250), (700, 284), (664, 330)]
    d.polygon(thumb, fill=SKIN)
    d.line([thumb[0], *thumb[1:]], fill=INK, width=5, joint="curve")
    d.rounded_rectangle((826, 202, 858, 230), 9, fill=NAIL, outline=INK, width=3)
    out = HERE / "far_fist_sketch.png"
    page.save(out)
    return out


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, required=True)
    ap.add_argument("--sketch-only", action="store_true")
    args = ap.parse_args()
    reference = sketch()
    if not args.sketch_only:
        from comfy_api import qwen
        made = qwen("This is an RGBA image with transparency. " + PROMPT + " The image has alpha channel and the background is transparent.",
                    images=[str(reference)], seed=args.seed, resolution=0, prefix=f"bian_far_fist_s{args.seed}")[0]
        shutil.copy(made, HERE / f"far_fist_s{args.seed}.png")
        print(f"far_fist_s{args.seed}.png")
