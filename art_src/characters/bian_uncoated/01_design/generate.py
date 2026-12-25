"""Bian without his coat: a reference edit of the approved bian picture (NE-559), so face, build and pose stay his.

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/bian_uncoated/01_design/generate.py --seed N

Reads ../../bian/base_rgba.png and prompt.txt; writes design_s<seed>.png. One picture per run; a finished job is reused.
"""
import argparse
import os
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
sys.path.insert(0, str(ROOT / "tools/comfyui"))
os.environ.setdefault("OUT_DIR", str(ROOT / "tools/comfyui/out"))
from comfy_api import qwen  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("--seed", type=int, required=True)
seed = ap.parse_args().seed
prompt = (HERE / "prompt.txt").read_text(encoding="utf-8").strip()
made = qwen("This is an RGBA image with transparency. " + prompt + " The image has alpha channel and the background is transparent.",
            images=[str(ROOT / "art_src/characters/bian/base_rgba.png")], seed=seed, resolution=0, prefix=f"bian_uncoated_s{seed}")[0]
shutil.copy(made, HERE / f"design_s{seed}.png")
print(f"design_s{seed}.png <- {made}")
