"""Make one held facial expression of a character's head and register it in its spec (spec.eye_states.expressions).

    D:/ComfyUI/.venv/Scripts/python.exe tools/comfyui/make_expression.py --recipe tools/comfyui/recipes/egret.json --name hurt

The blink pictures (make_eye_states.py) only move the eyelid; a scene sometimes needs a different face held for a while
(Egret hurt: eyes shut, mouth a flat closed line instead of her grin). Same method as the blink pictures:
  1. Qwen redraws the head crop (<work>/eyes/raw/head_reference.png, made by make_eye_states.py) with the expression's
     prompt; a finished job is reused, so only the first run needs the GPU.
  2. every changed blob larger than a few pixels (eye, mouth) becomes part of the mask, as boxes grown by 3 px,
     unless the spec already has a reviewed mask for this expression. With "local": true next to that mask Qwen redraws only
     inside it, for a head whose whole face moved when it was free to change everything.
  3. <work>/eyes/<name>.png = 07_refined/head.png with only the pixels inside the mask replaced (not the 2 px next to
     transparency, so the outline stays the original), alpha untouched;
     its hash goes into the spec. cut_layers renders it like the blink pictures (texture eye_states.expressions.<name>.texture).
Look at <work>/eyes/<name>_review.png (open | expression, mask outlined) before building the textures.
"""
import argparse
import hashlib
import json
import os
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
EXPRESSIONS = {
    "hurt": (431, "head_hurt",
             "Close the eye completely: the eyelid is shut, a single dark downward-curved lash line where the eye was. "
             "Close the mouth: the lips are pressed together in a flat, tired line, no teeth showing, no smile, the corner of the mouth "
             "level, the jaw relaxed. Same skin tone, same line weight and shading. Keep the hair, ear, scar, neck and outline exactly unchanged."),
    "gentle": (441, "head_gentle",
               "Make the expression gentle and tender: the upper eyelid lowered halfway, a soft look downward, the eye still open. "
               "Close the mouth into a small, soft, closed-lip smile, one corner raised slightly, no teeth showing. "
               "Same skin tone, same line weight and shading. Keep the hair, ear, scar, neck and outline exactly unchanged."),
    "somber": (451, "head_somber",
               "Close the mouth: the lips are pressed together in a flat, tired line, no teeth showing, no smile, the corner of the mouth "
               "level or slightly down, the cheek relaxed without a smile line. The eye stays open, looking straight ahead, worried and tired. "
               "Same skin tone, same line weight and shading. Keep the hair, hair stick, ear, neck and outline exactly unchanged."),
    "faded": (461, "head_faded",
              "Make the face absent, like someone who has forgotten why she is here: the upper eyelid sinks halfway over the eye, the pupil is "
              "a little paler and looks slightly down at nothing, the lips have come apart a finger's width of shadow with no teeth showing, "
              "the cheek slack. The eye stays open. Same skin tone, same line weight and shading. "
              "Keep the hair, ear, contact pad, neck and outline exactly unchanged."),
}
RGBA = ("This is an RGBA image with transparency. ", " The image has alpha channel and the background is transparent.")
OUTLINE = (38, 24, 20)
MIN_BLOB = 80   # eye and mouth are hundreds of pixels; stray hair-tip changes are a few dozen and stay untouched


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def changed_boxes(open_rgb: np.ndarray, edit_rgb: np.ndarray, solid: np.ndarray, box: tuple[int, int, int, int]) -> list[list[list[int]]]:
    """One grown box per changed blob (eye, mouth), as polygons in picture coordinates."""
    diff = (np.abs(open_rgb.astype(int) - edit_rgb.astype(int)).max(2) > 40) & solid
    diff = cv2.morphologyEx(diff.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
    n, _, stats, _ = cv2.connectedComponentsWithStats(diff, connectivity=8)
    polygons = []
    for x, y, w, h, area in (tuple(int(v) for v in row) for row in stats[1:n]):
        if area < MIN_BLOB:
            continue
        x0, y0, x1, y1 = box[0] + x - 3, box[1] + y - 3, box[0] + x + w + 3, box[1] + y + h + 3
        polygons.append([[x0, y0], [x1, y0], [x1, y1], [x0, y1]])
    if not polygons:
        raise SystemExit("[make_expression] the edit does not differ from the open head: nothing to register")
    return polygons


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--recipe", required=True)
    ap.add_argument("--name", required=True, choices=sorted(EXPRESSIONS))
    args = ap.parse_args()
    seed, texture, prompt = EXPRESSIONS[args.name]
    recipe = json.loads(Path(args.recipe).read_text(encoding="utf8"))
    spec_path = ROOT / recipe["spec"]
    spec = json.loads(spec_path.read_text(encoding="utf8"))
    work = ROOT / recipe["work"]
    state = spec.get("eye_states")
    if not isinstance(state, dict) or not state.get("head_box"):
        raise SystemExit(f"[make_expression] {spec_path.name} has no eye_states.head_box: run make_eye_states.py first")
    head_path = work / "07_refined" / "head.png"
    head = np.asarray(Image.open(head_path).convert("RGBA"))
    eyes = work / "eyes"
    reference = eyes / "raw" / "head_reference.png"
    if not reference.exists():
        raise SystemExit(f"[make_expression] {reference} is missing: run make_eye_states.py first")

    os.environ["OUT_DIR"] = str(eyes / "raw")
    sys.path.insert(0, str(Path(__file__).parent))
    from comfy_api import qwen  # after OUT_DIR: the module reads it on import
    box = tuple(state["head_box"])
    side = box[2] - box[0]
    registered = state.get("expressions", {}).get(args.name, {})
    options = {"resolution": 1024}
    if registered.get("local"):
        size = Image.open(reference).size
        area = Image.new("L", size, 0)
        for polygon in registered["mask"]:
            ImageDraw.Draw(area).polygon([((x - box[0]) * size[0] / side, (y - box[1]) * size[1] / side) for x, y in polygon], fill=255)
        area.convert("RGB").save(eyes / "raw" / f"{args.name}_mask.png")
        options = {"resolution": 0, "mask": str(eyes / "raw" / f"{args.name}_mask.png")}
    made = qwen(RGBA[0] + prompt + RGBA[1], images=[str(reference)], seed=seed, prefix=f"{spec['id']}_{args.name}_s{seed}", **options)[0]
    edit = np.asarray(Image.open(made).convert("RGB").resize((side, side), Image.LANCZOS))

    x0, y0, x1, y1 = box
    expressions = state.setdefault("expressions", {})
    entry = expressions.get(args.name, {})
    polygons = entry.get("mask") or changed_boxes(head[y0:y1, x0:x1, :3], edit, head[y0:y1, x0:x1, 3] > 127, box)
    canvas = Image.new("L", (head.shape[1], head.shape[0]), 0)
    for polygon in polygons:
        ImageDraw.Draw(canvas).polygon([(round(x), round(y)) for x, y in polygon], fill=255)
    # the silhouette outline is the original's: the 2 px band next to transparency keeps its pixels (Qwen paints its
    # backdrop there and drops the dark line where the grin used to reach the profile)
    interior = cv2.erode((head[:, :, 3] > 127).astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    mask = (np.asarray(canvas) > 0) & interior
    out = head.copy()
    out[y0:y1, x0:x1, :3] = np.where(mask[y0:y1, x0:x1, None], edit, head[y0:y1, x0:x1, :3])
    # teeth that reached the profile leave white dots in that band: continue the dark outline over them
    teeth = (np.asarray(canvas) > 0) & ~interior & (head[:, :, 3] > 0) & (head[:, :, :3].min(2) > 150)
    out[teeth, :3] = OUTLINE
    target = eyes / f"{args.name}.png"
    Image.fromarray(out).save(target)
    print(f"  eyes/{args.name}.png: {int((out != head).any(2).sum())} px differ from the open head")

    sheet = Image.new("RGBA", (side * 2, side), (120, 125, 135, 255))
    sheet.alpha_composite(Image.fromarray(head[y0:y1, x0:x1]), (0, 0))
    sheet.alpha_composite(Image.fromarray(out[y0:y1, x0:x1]), (side, 0))
    for polygon in polygons:
        ImageDraw.Draw(sheet).polygon([(x - x0 + side, y - y0) for x, y in polygon], outline=(255, 255, 0, 255))
    sheet.convert("RGB").save(eyes / f"{args.name}_review.png")
    expressions[args.name] = {"texture": texture, "path": target.relative_to(ROOT).as_posix(), "sha256": sha256(target),
                              "mask": polygons, "seed": seed, **({"local": True} if entry.get("local") else {})}
    with open(spec_path, "w", encoding="utf8", newline="\n") as handle:   # LF like the rest of the repo, also on Windows
        handle.write(json.dumps(spec, ensure_ascii=False, indent=2) + "\n")
    print(f"  expression {args.name} registered in {spec_path.relative_to(ROOT)}; check {(eyes / f'{args.name}_review.png').relative_to(ROOT)}")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
