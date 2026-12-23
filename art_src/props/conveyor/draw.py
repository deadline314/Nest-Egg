"""Draws the source picture of the running conveyor (NE-620) with the local Qwen Image 2.1. usage: D:/ComfyUI/.venv/Scripts/python.exe draw.py <out folder> <seed>"""
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
os.environ["OUT_DIR"] = sys.argv[1]
sys.path.insert(0, str(ROOT / "tools/comfyui"))
from comfy_api import qwen  # noqa: E402  (reads OUT_DIR on import)

STYLE = ("Hand-painted 2D side-scroller game prop, clean dark ink outlines, muted worn colours, cyberpunk factory, soft light from above. "
         "No text, no letters, no numbers, no logos, no glowing neon.")
PROMPT = ("This is an RGBA image with transparency. A long low factory conveyor in perfectly flat straight side view, orthographic, level from the left edge to the right edge. "
          "No legs: a rusty dark orange steel side beam lies flat on the floor, dented, chipped paint, bolts. Above the beam a row of seven identical small steel rollers, evenly spaced. "
          "On the rollers runs one intact, taut, thick black rubber belt with small raised ribs, wrapped around a larger drum at the left end and a larger drum at the right end. "
          "At the far right end, a heavy grey electric motor with cooling fins, a gearbox and one small round lamp, bolted to the beam. Nothing lies on the belt, nothing hangs down, no rubble. "
          + STYLE + " The image has alpha channel and the background is transparent.")
print(qwen(PROMPT, w=1664, h=512, seed=int(sys.argv[2]), prefix=f"conveyor_s{sys.argv[2]}")[0])
