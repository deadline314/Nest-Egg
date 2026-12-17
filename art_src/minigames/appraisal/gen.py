"""Source images for the morning-counter appraisal (NE-562): one portrait and three items, generated one at a time.

    python art_src/minigames/appraisal/gen.py <id> [--seed N]   (takes the GPU lock itself; do not wrap it in gpu_lock.py)

Writes art_src/minigames/appraisal/raw/<id>_<seed>.png (as generated) and <id>_<seed>.json (prompt, size, seed).
Engravings, handwriting and serial numbers are NOT painted by the model: the game draws them as text layers, so each
prompt asks for a clean blank spot where that mark goes. build.py turns an approved raw image into the game texture.
"""
import argparse
import json
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
RAW = HERE / "raw"

STYLE = ("Anime cel-shaded illustration in the style of Studio Trigger's Cyberpunk Edgerunners: flat muted colors, "
         "bold clean black outlines, hard-edged two-tone shading, one small lit accent at most.")
ITEM = ("This is an RGBA image with transparency. " + STYLE + " A single object on its own, centred, filling about four fifths "
        "of the frame, lit from the upper left by a warm desk lamp, no hands, no table, no text, no letters, no numbers, no logo. "
        "The image has alpha channel and the background is transparent.")

ENTRIES = {
    "watch": dict(size=(1024, 1024), seed=6103, prompt=ITEM.replace("A single object", (
        "An old men's mechanical wristwatch just taken off the wrist and set down: the worn brown leather strap is still "
        "buckled closed into a round loop, and the watch lies with its round brushed-steel case back facing up toward the "
        "viewer, seen from above. The case back is a plain smooth disc with a wide empty polished area in the middle "
        "(nothing engraved), a thin ring of fine scratches from years of wear near its rim, and four tiny notches for a case "
        "opener on the edge. The winding crown sticks out on the right side. The strap loop and its dull steel buckle are "
        "fully visible below the case, the whole watch well inside the frame with empty margin all around. A single object"))),
    "camera": dict(size=(1216, 832), seed=6201, prompt=ITEM.replace("A single object", (
        "A vintage 1970s rangefinder film camera with a black leatherette body and a satin chrome top plate, seen from the "
        "front and a little from above, turned slightly to the left, so the top plate, the lens and the front are all visible. "
        "A fixed lens with a knurled focus ring sits in the middle. On the top plate: a rewind knob on the left, a shutter "
        "button and film advance lever on the right, and between them a flat empty chrome strip with nothing written on it. "
        "Light wear: brassing on the chrome edges, a small dent near the lens. A thin black leather strap lug on each side. "
        "A single object"))),
    "ring": dict(size=(1024, 1024), seed=6301, prompt=ITEM.replace("A single object", (
        "A plain wide gold band ring standing upright on its edge, tilted toward the viewer so both the polished outside and "
        "the smooth inside of the band are visible; the inside surface is a broad empty curved band of gold with nothing "
        "engraved on it. Rich yellow gold with soft reflections, a few fine scratches on the outside from daily wear, "
        "one tiny flat rectangular stamped area on the outside of the band left blank. A single object"))),
    "stamp": dict(size=(832, 1216), seed=6501, prompt=ITEM.replace("A single object", (
        "A rubber stamp for office paperwork standing upright on its base: a turned wooden handle like a small mushroom, "
        "dark varnished brown wood worn pale where fingers hold it, on top of a flat square wooden block whose bottom face "
        "is a red rubber pad, smudged with dried red ink at the edges. Seen from the front and a little from above. "
        "A single object"))),
    "inkpad": dict(size=(1216, 832), seed=6601, prompt=ITEM.replace("A single object", (
        "A small round brass tin of red ink paste for a stamp, open, seen from the front and a little from above: "
        "the inside is a flat smooth vermilion red surface with a few shallow dents from use, the tin's brass rim is "
        "dented and tarnished, the round lid leans against its side. A single object"))),
    # NE-562 第二輪：櫃台上的檯燈與銅鈴照實際比例放大成前景，關卡道具切下來的那兩小塊放大會糊，改生高解析度的同一個東西。
    "lamp": dict(size=(1024, 1024), seed=6701, prompt=ITEM.replace("lit from the upper left by a warm desk lamp", "lit from the upper right by soft morning daylight from a window").replace("A single object", (
        "A classic banker's desk lamp seen from the side at eye level: a long half-cylinder shade of dark emerald green "
        "glass, its inside glowing warm white where the bulb is, a slim brass stem rising from a heavy round brass base, "
        "a small brass pull chain hanging under the shade. Brass worn darker at the edges, the green glass with one soft "
        "highlight along its top. A single object"))),
    "bell": dict(size=(1024, 1024), seed=6801, prompt=ITEM.replace("lit from the upper left by a warm desk lamp", "lit from the upper right by soft morning daylight from a window").replace("A single object", (
        "A small brass shop counter service bell seen from the front and a little from above: a polished brass dome with "
        "a small round push button on top, sitting on a dark round wooden base. The brass is a little tarnished, with one "
        "bright highlight on the dome. A single object"))),
    "young_man": dict(size=(1024, 1024), seed=6401, prompt=(
        "This is an RGBA image with transparency. " + STYLE + " Head-and-shoulders portrait, strict side view facing right, "
        "of a lean young East Asian man about 24 years old in a rainy cyberpunk harbour city: short messy black hair damp "
        "from rain, a thin face with tired eyes looking slightly down, lips pressed together, nervous. He wears an olive "
        "work jacket over a grey hoodie, the collar dark with rain. Plain ordinary person, no tattoos, no cybernetics, no "
        "jewellery. The head and shoulders fill the frame, the top of the hair near the top edge, shoulders cut at the "
        "bottom edge. No text. The image has alpha channel and the background is transparent.")),
}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("id", choices=sorted(ENTRIES))
    ap.add_argument("--seed", type=int)
    args = ap.parse_args()
    e = ENTRIES[args.id]
    seed = args.seed if args.seed is not None else e["seed"]
    RAW.mkdir(parents=True, exist_ok=True)
    os.environ["OUT_DIR"] = str(RAW / "_comfy")
    sys.path.insert(0, str(ROOT / "tools" / "comfyui"))
    from comfy_api import qwen
    from PIL import Image
    w, h = e["size"]
    out = qwen(e["prompt"], w=w, h=h, steps=30, seed=seed, prefix=f"{args.id}_{seed}")
    target = RAW / f"{args.id}_{seed}.png"
    Image.open(out[0]).convert("RGBA").save(target)
    (RAW / f"{args.id}_{seed}.json").write_text(json.dumps({"prompt": e["prompt"], "w": w, "h": h, "steps": 30, "seed": seed},
                                                            ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"wrote {target}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
