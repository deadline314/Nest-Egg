"""看護的上衣：把底層圖上畫死的袖子和那塊深色拿掉（NE-567）。只重畫遮罩裡的衣服，其餘照底層圖。

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/station_carer/plain_shirt/generate.py <seed>
"""
import os
import sys
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
sys.path.insert(0, str(ROOT / "tools/comfyui"))
os.environ.setdefault("OUT_DIR", str(ROOT / "tools/comfyui/out"))
from comfy_api import paste_masked, qwen  # noqa: E402

BASE = HERE.parent / "04_stages/P.png"
AREA = [(330, 205), (400, 225), (440, 262), (470, 330), (480, 420), (470, 505), (440, 548), (280, 550), (262, 520), (258, 300), (285, 240)]
PROMPT = (
    "Edit this character drawing and keep it the same drawing. Repaint only the side of the plum purple t-shirt on the back half of the torso. "
    "There is no arm, no sleeve, no sleeve hem, no cuff, no armhole and no seam: just one plain unbroken piece of plum purple cloth from the shoulder down to the hem, "
    "in the same flat plum purple as the front of the shirt. The dark shadow patch is gone; only two or three thin ink creases remain near the hem. "
    "His back is one clean continuous ink outline, gently curved. Same art style, same flat colours. Transparent background, no text.")

seed = int(sys.argv[1])
mask = Image.new("L", Image.open(BASE).size, 0)
ImageDraw.Draw(mask).polygon(AREA, fill=255)
mask.save(HERE / "mask.png")
made = qwen(PROMPT, images=[str(BASE)], resolution=0, mask=str(HERE / "mask.png"), seed=seed, prefix=f"station_carer_shirt_s{seed}")[0]
Image.open(made).save(HERE / f"shirt_s{seed}.png")
print("saved", made)
