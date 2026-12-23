"""Front and three-quarter sources for rin's turn (NE-590): Qwen Image 2.1 reference edits of the adopted pictures.

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/rin_turn/01_design/generate.py --view front|quarter [--seed N]

image1 is the adopted side source (rin_field), image2 the adopted inventory portrait. Both are only read.
Output: <view>_s<seed>.png next to this file. One picture per run.
"""
import argparse
import hashlib
import os
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
RESOLUTION = 1280
REFERENCES = {
    "art_src/characters/rin_field/base_rgba.png": "49ee8e60b3082c075f30891f54d20260c8234a339568cb795587be75ba8b963f",
    "art_src/characters/rin_inventory/design_s24302.png": None,
}

sys.path.insert(0, str(ROOT / "tools/comfyui"))
os.environ.setdefault("OUT_DIR", str(ROOT / "tools/comfyui/out"))
from comfy_api import qwen  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("--view", choices=["front", "quarter"], required=True)
ap.add_argument("--seed", type=int, default=59001)
args = ap.parse_args()
paths = []
for name, sha in REFERENCES.items():
    path = ROOT / name
    if sha and hashlib.sha256(path.read_bytes()).hexdigest() != sha:
        raise SystemExit(f"[rin_turn] {path} is not the adopted source any more; stop")
    paths.append(str(path))
prompt = " ".join((HERE / f).read_text(encoding="utf-8").strip() for f in (f"{args.view}.txt", "common.txt"))
made = qwen("This is an RGBA image with transparency. " + prompt + " The image has alpha channel and the background is transparent.",
            images=paths, seed=args.seed, resolution=RESOLUTION, prefix=f"rin_turn_{args.view}_s{args.seed}")[0]
shutil.copy(made, HERE / f"{args.view}_s{args.seed}.png")
print(f"{args.view}_s{args.seed}.png <- {made}")
