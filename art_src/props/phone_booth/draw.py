"""Redraws the booth of the cutscenes for the maps (NE-621) with the local Qwen Image 2.1: no door, lights off, and a second picture with the handset taken away.
usage: D:/ComfyUI/.venv/Scripts/python.exe draw.py <input picture> <out folder> <seed> open|empty"""
import os
import sys
from pathlib import Path

os.environ["OUT_DIR"] = sys.argv[2]
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tools/comfyui"))
from comfy_api import qwen  # noqa: E402  (reads OUT_DIR on import)

KEEP = " Keep the same drawing style, line work, viewpoint, size, position, roof and frame, and the same plain grey background. No text, no letters, no numbers."
EDITS = {
    "open": ("Remove the door of this old telephone booth: the front is one tall open doorway without any door, glass or bars, and you look straight into the empty narrow booth. "
             "Inside, the dark teal metal back wall runs down to a worn metal floor, and the black rotary payphone with its handset hanging on the left hook and its cable is mounted on the back wall at the same height as before. "
             "All lights are off: the panel under the roof is a blank dark grey glass plate and the inside is dim. Scratches, old sticker remains and rust on the frame." + KEEP),
    "empty": ("Remove only the telephone handset from the hook on the left side of the black payphone: the hook is empty and the cable leaves the phone to the left and hangs in a loop out of the doorway. Everything else stays exactly the same." + KEEP),
}
w, h = 640, 1408
print(qwen(EDITS[sys.argv[4]], w=w, h=h, seed=int(sys.argv[3]), prefix=f"booth_{sys.argv[4]}_s{sys.argv[3]}", images=(sys.argv[1],))[0])
