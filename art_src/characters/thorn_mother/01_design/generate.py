"""Draw a candidate of Nan, the mother of Thorn, from its own full prompt (Qwen Image 2.1, native RGBA).

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/thorn_mother/01_design/generate.py <seed> [<reference seed>]

Like Thorn she does not use field_design.py: its shared closing text scatters even scratches and creases over the figure.
With a reference seed the prompt edits design_s<reference seed>.png at its native size instead of drawing a new picture.
Reads prompt_s<seed>.txt, writes design_s<seed>.png. A finished job (same prompt, seed, size) is reused. Never touches base_rgba.png.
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
prompt = (HERE / f"prompt_s{seed}.txt").read_text(encoding="utf-8").strip()
size = {"images": [str(HERE / f"design_s{sys.argv[2]}.png")], "resolution": 0} if len(sys.argv) > 2 else {"w": 832, "h": 1216}
made = qwen("This is an RGBA image with transparency. " + prompt + " The image has alpha channel and the background is transparent.",
            **size, seed=seed, prefix=f"thorn_mother_design_s{seed}")[0]
shutil.copy(made, HERE / f"design_s{seed}.png")
print(f"design_s{seed}.png <- {made}")
