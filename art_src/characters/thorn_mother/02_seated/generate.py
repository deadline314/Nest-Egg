"""Draw Nan sitting (Qwen Image 2.1, an edit of the approved portrait at its native size). She sits in every scene but one, so the seated
figure is cut from a drawing of its own instead of folding the standing parts.

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/thorn_mother/02_seated/generate.py <seed> [<reference seed>]

Reads prompt.txt, writes seated_s<seed>.png. With a reference seed: no_arm.txt takes the near arm off seated_s<reference seed>.png and the
result is no_arm_s<seed>.png, what lies under the arm. A finished job (same prompt, seed, reference) is reused.
"""
import os
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
sys.path.insert(0, str(ROOT / "tools/comfyui"))
os.environ.setdefault("OUT_DIR", str(ROOT / "tools/comfyui/out"))
from comfy_api import qwen  # noqa: E402

seed = int(sys.argv[1])
bare = len(sys.argv) > 2
source = HERE / f"seated_s{sys.argv[2]}.png" if bare else HERE.parent / "01_design/adopted_rgba.png"
name = "no_arm" if bare else "seated"
prompt = (HERE / ("no_arm.txt" if bare else "prompt.txt")).read_text(encoding="utf-8").strip()
made = qwen("This is an RGBA image with transparency. " + prompt + " The image has alpha channel and the background is transparent.",
            images=[str(source)], resolution=0, seed=seed, prefix=f"thorn_mother_{name}_s{seed}")[0]
shutil.copy(made, HERE / f"{name}_s{seed}.png")
print(f"{name}_s{seed}.png <- {made}")
