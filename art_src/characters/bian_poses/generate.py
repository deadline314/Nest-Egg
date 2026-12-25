"""Bian kneeling (NE-559): reference edits of his two approved standing pictures, for the pose's own thigh and coat skirt.

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/bian_poses/generate.py --what kneel_coat|kneel_bare --seed N

Writes <what>_s<seed>.png. One picture per run; a finished job is reused.
"""
import argparse
import os
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
REFERENCE = {"kneel_coat": "bian", "kneel_bare": "bian_uncoated"}
sys.path.insert(0, str(ROOT / "tools/comfyui"))
os.environ.setdefault("OUT_DIR", str(ROOT / "tools/comfyui/out"))
from comfy_api import qwen  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("--what", required=True, choices=REFERENCE)
ap.add_argument("--seed", type=int, required=True)
args = ap.parse_args()
prompt = (HERE / f"{args.what}.txt").read_text(encoding="utf-8").strip()
made = qwen("This is an RGBA image with transparency. " + prompt + " The image has alpha channel and the background is transparent.",
            images=[str(ROOT / "art_src/characters" / REFERENCE[args.what] / "base_rgba.png")], seed=args.seed, resolution=0,
            prefix=f"bian_{args.what}_s{args.seed}")[0]
shutil.copy(made, HERE / f"{args.what}_s{args.seed}.png")
print(f"{args.what}_s{args.seed}.png")
