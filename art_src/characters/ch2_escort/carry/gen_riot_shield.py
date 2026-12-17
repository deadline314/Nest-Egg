"""NE-475：收帳人·盾手的手持擋板，原生 RGBA 一張（Qwen Image 2.1，本機 ComfyUI）。
跑法：PYTHONUTF8=1 COMFYUI_DIR=D:/ComfyUI D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/ch2_escort/carry/gen_riot_shield.py [seed]
輸出原樣複製到 raw/riot_shield_s<seed>.png，並把 prompt、seed、尺寸寫進同名 .json。"""
import json
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT / "tools" / "comfyui"))
from comfy_api import qwen  # noqa: E402
from field_design import RGBA  # noqa: E402

PROMPT = (RGBA[0] + "Anime cel-shaded prop art in the style of Studio Trigger's Cyberpunk Edgerunners: flat muted colors, bold clean black "
          "outlines, hard-edged two-tone shading. A single handheld improvised riot shield seen straight from the front, standing upright, "
          "the whole object inside the frame and filling nine tenths of the picture height. It is a tall narrow rectangle cut from a rusty "
          "corrugated steel shipping-container door, vertical ribs, the top corners cut off at an angle, the edges bent over and riveted, "
          "a strip of dented steel bolted across the middle. A crude orange spray-painted debt collector's mark on the face: one rough "
          "circle with a slash through it. Two short horizontal strips of yellow reflective safety tape near the top and the bottom, worn "
          "and peeling. Dull grey-brown steel with rust streaks and scuffs, matte not glossy. Uneven rough hand-inked linework, gritty grime. "
          "No hands, no person, no handle visible from the front, no text, no glow, no bloom, no ground, no shadow." + RGBA[1])
W, H = 640, 1408


def main() -> None:
    seed = int(sys.argv[1]) if len(sys.argv) > 1 else 47501
    paths = qwen(PROMPT, w=W, h=H, seed=seed, prefix=f"ne475_riot_shield_s{seed}", retries=1)
    raw = Path(__file__).parent / "raw"
    raw.mkdir(exist_ok=True)
    out = raw / f"riot_shield_s{seed}.png"
    shutil.copyfile(paths[0], out)
    (raw / f"riot_shield_s{seed}.json").write_text(json.dumps({"prompt": PROMPT, "seed": seed, "size": [W, H], "steps": 25,
                                                               "model": "Qwen Image 2.1 (tools/comfyui/comfy_api.py)"}, ensure_ascii=False, indent=1), encoding="utf-8")
    print(out)


if __name__ == "__main__":
    main()
