"""地面突然變高的那一面：一張碼頭擋土牆，貼在地面剖面的直邊上（BG-156；地圖 ground_section 的 "face"）。
用法（生圖環境的 python，鎖由 comfy_api 自己拿）：python tools/assets/quay_wall.py [--seed 7]
圖的左緣是露出來的那條直邊、上緣是上面那條路；往右漸漸透明，牆往另一邊露出來時由遊戲左右翻轉。"""
import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/comfyui"))
OUT = ROOT / "art/environment/walls/quay_face.webp"
SIZE = (1152, 1280)  # 4 倍於遊戲裡的大小：288×320
FADE = 0.45          # 從寬度的這裡開始往右淡掉
PROMPT = (
    "Flat straight-on front view of one tall old harbour retaining wall that fills the whole picture edge to edge, no perspective, no sky, no ground. "
    "Big weathered grey stone blocks in uneven courses with dark joints, a thick worn concrete coping along the very top edge. "
    "Near the left side one thick rusty iron drain pipe runs straight down from the top to the bottom with wall brackets, and one square drain hole with a long dark wet streak below it. "
    "In the middle a few old iron ladder rungs are set into the stone near the top, the lower ones broken off with only rusty stubs and rust streaks left. "
    "Long dark water stains run down from the coping, green-black damp in the lowest part, chipped corners, one patch of newer cement. "
    "Hand-painted dark inked cel-shaded anime game background, clean ink outlines, muted cold grey and dark olive colours, low brightness, even shadowless light, no lamps. "
    "Blank stone, no text, no letters, no numbers, no signs, no people, no animals, no plants.")


def main() -> None:
    from comfy_api import qwen
    args = argparse.ArgumentParser()
    args.add_argument("--seed", type=int, default=7)
    seed = args.parse_args().seed
    made = qwen(PROMPT, w=SIZE[0], h=SIZE[1], seed=seed, prefix=f"quay_face_s{seed}")
    art = np.asarray(Image.open(made if not isinstance(made, (list, tuple)) else made[0]).convert("RGB").resize(SIZE, Image.LANCZOS)).astype(np.float32)
    down = np.linspace(0, 1, SIZE[1], dtype=np.float32)[:, None, None]
    art = np.clip(art * (1 + 1.3 * np.clip((down - 0.35) / 0.65, 0, 1)), 0, 255).astype(np.uint8)  # 模型把牆腳畫得快全黑，提回看得出石塊
    across = np.linspace(0, 1, SIZE[0], dtype=np.float32)
    solid = np.clip((1 - across) / (1 - FADE), 0, 1)
    alpha = (solid * solid * (3 - 2 * solid) * 255).round().astype(np.uint8)
    Image.fromarray(np.dstack([art, np.broadcast_to(alpha, art.shape[:2])])).save(OUT, quality=90)
    print(OUT, Image.open(OUT).size)


if __name__ == "__main__":
    main()
