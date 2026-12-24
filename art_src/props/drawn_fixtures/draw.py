"""Draws the fixtures that used to be plain lines (NE-623) with the local Qwen Image 2.1.
usage: D:/ComfyUI/.venv/Scripts/python.exe draw.py <out folder> <seed> walkway|radio|curtain|cable"""
import os
import sys
from pathlib import Path

os.environ["OUT_DIR"] = sys.argv[1]
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tools/comfyui"))
from comfy_api import qwen  # noqa: E402  (reads OUT_DIR on import)

STYLE = (" Hand-drawn game art with clean dark ink outlines, flat painted cel shading with a few hard-edged shadow shapes, muted cold steel colours with warm rust, light from the upper left. "
         "Strictly orthographic side view, no perspective. Isolated on a plain flat light grey background. No people, no text, no letters, no numbers.")
JOBS = {
    "walkway": (1792, 512, "One long straight horizontal section of an old industrial rooftop catwalk seen exactly from the side, spanning the full width of the picture from the left edge to the right edge. "
                "On top a thin steel grating deck edge with small regular teeth, below it a rusty channel beam with bolts and joint plates, below that a light triangular truss of thin angle bars with a bottom chord. "
                "Peeling dark blue-grey paint, orange rust streaks running down from the bolts, one bent bar, one missing bar. No railing, no supports, no ladder."),
    "radio": (1024, 768, "An old battered portable cassette radio from the front: a wide dark plastic box with rounded corners, a round speaker with a metal mesh on the left and on the right, a narrow blank dial window in the upper middle, a folding carry handle on top and a short bent antenna. "
              "Scratched edges, a strip of tape holding one corner, dust. All lights off."),
    "curtain": (1024, 1408, "A heavy industrial strip curtain in a cold storage doorway from the front: eleven separate vertical strips of thick yellowed semi-transparent plastic hang side by side from a steel rail with clamps at the top. "
                "The strips are scratched, greasy and clouded near the bottom, their lower ends are cut slightly unevenly, one strip is torn off halfway. Behind them it is dark."),
    "cable": (1024, 1024, "One thick black rubber power cable that has been torn off, seen from the front: it hangs straight down from the top edge of the picture, curves to one side near its end, and at the torn end the rubber is split open and a bundle of bare copper wires fans out. Old tape repair on the middle, dirt and scratches on the rubber."),
}
w, h, text = JOBS[sys.argv[3]]
print(qwen(text + STYLE, w=w, h=h, seed=int(sys.argv[2]), prefix=f"{sys.argv[3]}_s{sys.argv[2]}")[0])
