"""The lantern Bian carries (NE-559): whole, then the same one broken as a masked edit of the first.

    D:/ComfyUI/.venv/Scripts/python.exe assets_src/generated/bian_lantern/generate.py --what whole|broken --seed N [--from whole_sN.png]
"""
import argparse
import os
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "tools/comfyui"))
os.environ.setdefault("OUT_DIR", str(ROOT / "tools/comfyui/out"))
STYLE = (" Anime cel-shaded prop art in the style of Studio Trigger's Cyberpunk Edgerunners: flat muted colours, bold clean black outlines, hard-edged "
         "two-tone shading, uneven hand-inked linework, matte, worn and grimy, no gradients, no glow, no bloom, no halo, no text, no lettering.")
WHOLE = ("One old paper lantern of a night porter, strict front view, hanging upright, alone, centred, filling most of the picture height. An upright "
         "oval body, a little taller than wide, of thin oiled paper stretched over nine horizontal split-bamboo ribs; every rib shows as a thin darker line "
         "and the paper bulges slightly between them, so the body has a round, thick shape. The paper is aged ivory grey-brown, translucent, brighter in "
         "the middle where a small lamp inside shows through it as a flat dull amber patch, darker toward both sides; rain stains run down from the top, "
         "soot at the upper edge, and two square patches of a different paper are glued on with visible edges. A thick turned dark-wood ring closes the "
         "top and another the bottom, both chipped, with visible thickness. From the top ring two short iron wires rise to a plain short round "
         "wooden grip bar that lies horizontally above the lantern, worn smooth in the middle. No tassel, no fringe, no writing on the paper.")
BROKEN = ("The same paper lantern after a bullet went through it: the paper is torn wide open in front, the ragged edges curl outward, three bamboo ribs are "
          "snapped and stick out, and behind them is the empty dark inside of the lantern with a dead burnt wick. No flame, no light, no amber.")

ap = argparse.ArgumentParser()
ap.add_argument("--what", required=True, choices=["whole", "broken"])
ap.add_argument("--seed", type=int, required=True)
ap.add_argument("--from", dest="source")
ap.add_argument("--pane", type=int, nargs=4, help="left top right bottom of the paper in the whole picture")
args = ap.parse_args()
from comfy_api import paste_masked, qwen  # noqa: E402

wrap = lambda text: "This is an RGBA image with transparency. " + text + STYLE + " The image has alpha channel and the background is transparent."  # noqa: E731
out = HERE / f"{args.what}_s{args.seed}.png"
if args.what == "whole":
    shutil.copy(qwen(wrap(WHOLE), w=640, h=960, seed=args.seed, prefix=f"bian_lantern_s{args.seed}")[0], out)
else:
    source = HERE / args.source
    original = np.array(Image.open(source).convert("RGBA"))
    mask = Image.new("L", original.shape[1::-1], 0)
    ImageDraw.Draw(mask).rectangle(args.pane, fill=255)
    mask.save(HERE / "broken_mask.png")
    made = qwen(wrap(BROKEN), images=[str(source)], seed=args.seed, resolution=0, mask=str(HERE / "broken_mask.png"), prefix=f"bian_lantern_broken_s{args.seed}")[0]
    Image.fromarray(paste_masked(original, np.array(Image.open(made).convert("RGBA")), np.array(mask) > 0)).save(out)
print(out.name)
