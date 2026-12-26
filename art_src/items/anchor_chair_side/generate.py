"""Draw the side view of Thorn's mother's chair (Qwen Image 2.1, native RGBA). Reads prompt.txt, writes chair_s<seed>.png.

    D:/ComfyUI/.venv/Scripts/python.exe art_src/items/anchor_chair_side/generate.py <seed>
"""
import os
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "tools/comfyui"))
os.environ.setdefault("OUT_DIR", str(ROOT / "tools/comfyui/out"))
from comfy_api import qwen  # noqa: E402

seed = int(sys.argv[1])
prompt = (HERE / "prompt.txt").read_text(encoding="utf-8").strip()
made = qwen("This is an RGBA image with transparency. " + prompt + " The image has alpha channel and the background is transparent.",
            w=832, h=1024, seed=seed, prefix=f"anchor_chair_side_s{seed}")[0]
shutil.copy(made, HERE / f"chair_s{seed}.png")
print(f"chair_s{seed}.png <- {made}")
