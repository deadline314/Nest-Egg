"""The reclaimer's leg torn off in the middle of the thigh (NE-604): masked Qwen edits of his own leg, enlarged three times.

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/reclaimer/09_broken/draw.py [stump|dropped]

stump.png: the thigh that stays on the body. dropped.png: knee, shin and foot that fall off. Both on the canvas of the character.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[3] / "tools/comfyui"))
from comfy_api import paste_masked, qwen  # noqa: E402
from whole_limbs import draw, take, wipe  # noqa: E402

ZOOM = 3
STYLE = (" Same drawing style as the rest of the leg: flat cel shading, dark blue-grey painted armour steel, clean black outlines, muted colours. "
         "Nothing else in the picture, no text. The image has alpha channel and the background is transparent.")
JOBS = {  # window on the canvas (x, y, w, h); rows kept from the old picture; rows the model draws
    "stump": {"window": (256, 480, 320, 320), "keep": (0, 690), "draw": (650, 752), "seed": 2,
              "prompt": "This is an RGBA image with transparency. <image1> is the upper half of a robot's thigh seen from the side; it was torn off in the "
                        "middle by a gunshot. Draw the broken lower end: the painted steel shell is an open tube that ends in an uneven, bent, ragged edge; the "
                        "opening is almost black. In the middle of the opening one thick round steel rod is snapped off short, right below the edge. Beside it "
                        "four thin, soft, black and dull orange wires hang down in loose curves, each as thin as a pencil line, with frayed copper ends."},
    "dropped": {"window": (256, 640, 320, 576), "keep": (708, 1216), "draw": (655, 726), "seed": 3,
                "prompt": "This is an RGBA image with transparency. <image1> is the lower part of a robot's leg seen from the side, with knee, shin and foot; it was "
                          "torn off above the knee by a gunshot. Draw the broken upper end above the knee: a short rest of the painted steel shell of the thigh that "
                          "is an open tube and ends in an uneven, bent, ragged edge; the opening is almost black. In the middle of the opening one thick round steel rod is "
                          "snapped off short, right above the edge. Beside it three thin, soft, black and dull orange wires fall over the edge in loose curves, each as "
                          "thin as a pencil line, with frayed copper ends."},
}


def main() -> None:
    spec = json.loads((HERE.parents[3] / "tools/comfyui/specs/reclaimer_side.json").read_text(encoding="utf8"))
    cfg, work = spec["whole_limbs"], HERE.parent
    body = wipe(draw("body", cfg["body"], work, "reclaimer", False), cfg)
    whole = Image.fromarray(take("leg", cfg["leg"], body, work, spec.get("near_leg", {}), cfg.get("line", 5)))  # before it is cut in parts
    for name in sys.argv[1:] or JOBS:
        job = JOBS[name]
        x, y, w, h = job["window"]
        kept = np.array(whole)
        rows = np.arange(kept.shape[0])
        kept[(rows < job["keep"][0]) | (rows >= job["keep"][1])] = 0
        view = Image.fromarray(kept).crop((x, y, x + w, y + h)).resize((w * ZOOM, h * ZOOM), Image.Resampling.LANCZOS)
        view.save(HERE / f"{name}_source.png")
        mask = Image.new("L", view.size)
        ImageDraw.Draw(mask).rectangle((0, (job["draw"][0] - y) * ZOOM, view.width, (job["draw"][1] - y) * ZOOM), fill=255)
        mask.save(HERE / f"{name}_mask.png")
        made = qwen(job["prompt"] + STYLE, images=[str(HERE / f"{name}_source.png")], mask=str(HERE / f"{name}_mask.png"), seed=job["seed"],
                    prefix=f"reclaimer_{name}", resolution=0)[0]
        edited = np.array(Image.open(made).convert("RGBA"))
        Image.fromarray(paste_masked(np.array(view), edited, np.array(mask) > 127)).save(HERE / f"{name}.png")
        print(name, "done")


if __name__ == "__main__":
    main()
