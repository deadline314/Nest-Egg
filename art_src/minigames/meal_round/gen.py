"""送午飯（NE-588）的部件：用本機 Qwen 一張一張畫，提示詞與種子和原圖一起留在 raw/。
用法：python art_src/minigames/meal_round/gen.py [部件 ...]（不寫就全部；畫過的會直接沿用）"""
from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / "tools/comfyui"))
import comfy_api  # noqa: E402

STYLE = ("Anime cel-shaded illustration in the style of Studio Trigger's Cyberpunk Edgerunners: flat muted colors, bold clean black outlines, "
         "hard-edged two-tone shading.")
END = "A single object on its own, centred, filling about four fifths of the frame, no text, no letters, no numbers, no logo."
# 畫成「低頭看自己捧著碗」的視角（模型畫這個最穩），交付時整張轉半圈，就是窗裡的人把碗遞出來。
HANDS = ("First-person view looking down at one's own two hands holding one empty round white ceramic bowl: a hand on each side of the bowl, the fingers "
         "around the outside, the thumbs resting on the rim, the inside of the bowl visible as a wide empty oval. Exactly two hands with five fingers each, "
         "the forearms come in from the bottom edge inside {cuff}. {who} The hands, the sleeves and the bowl float on an empty transparent background: no table, "
         "no counter, no wall, no body, no shadow, no other hands. ")
PARTS = {
    "pot": (1024, 1024, 8802, "A big round stainless steel kitchen stockpot without a lid, seen from the side and a little from above so the open mouth shows as a "
            "wide oval, two side handles, dented and scrubbed steel, the inside empty and dark grey. "),
    "hatch": (1216, 1024, 8803, "A small rectangular meal pass-through window set in a hospital wall, seen straight from the front: thick rounded brushed steel frame "
              "with four screws, a deep steel ledge sticking out along the bottom, a small round unlit indicator lamp on the top edge of the frame, the opening "
              "is closed by a grey roll-down shutter of narrow horizontal slats, slightly worn. "),
    "bowl": (1024, 768, 8805, "One empty round white ceramic rice bowl, seen from the front and a little from above, so the inside is visible as a wide empty "
             "oval, a thin chipped blue line around the rim. "),
    "lunchbox": (1024, 768, 8804, "A nurse's home lunch box: a small oval aluminium lunch tin wrapped in a faded pink checked cloth, knotted on top with two cloth "
                 "ears, seen from the side. "),
    "hands_old": (1216, 896, 8821, HANDS.format(cuff="loose pale blue hospital gown sleeves", who="Very old thin hands with wrinkled skin, knuckles and a few age spots.")),
    "hands_iv": (1216, 896, 8822, HANDS.format(cuff="loose pale blue hospital gown sleeves", who="Tired hands of a middle-aged man, one of them has a white medical tape patch and a thin clear tube on its back.")),
    "hands_young": (1216, 896, 8823, HANDS.format(cuff="a dark knitted cardigan worn over a pale blue hospital gown", who="Slim hands of a young woman with short plain nails and a braided string bracelet on one wrist.")),
}


def main() -> None:
    raw = HERE / "raw"
    for name in sys.argv[1:] or PARTS:
        w, h, seed, text = PARTS[name]
        end = "Centred, filling about four fifths of the frame, no text, no letters, no numbers, no logo." if name.startswith("hands") else END
        prompt = f"This is an RGBA image with transparency. {STYLE} {text}{end} The image has alpha channel and the background is transparent."
        out = raw / f"{name}_{seed}.png"
        note = raw / f"{name}_{seed}.json"
        spec = {"prompt": prompt, "w": w, "h": h, "steps": 30, "seed": seed}
        if out.exists() and note.exists() and json.loads(note.read_text(encoding="utf-8")) == spec:
            continue
        paths = comfy_api.qwen(prompt, w, h, steps=30, seed=seed, prefix=f"meal_{name}")
        shutil.copyfile(paths[0], out)
        note.write_text(json.dumps(spec, ensure_ascii=False, indent=1), encoding="utf-8", newline="\n")
        print("made", name, flush=True)


if __name__ == "__main__":
    main()
