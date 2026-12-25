"""Redraw the hip and thighs of a character for one pose (sit, crouch, kneel) and cut them back onto the bones (NE-661).

    godot --headless --path . res://tools/comfyui/rig_reference.tscn -- --skin=trooper --pose=kneel --zoom=20 --out=<dump>
    D:/ComfyUI/.venv/Scripts/python.exe tools/comfyui/pose_redraw.py base  --id trooper --pose kneel --dump <dump>
    D:/ComfyUI/.venv/Scripts/python.exe tools/comfyui/pose_redraw.py draw  --id trooper --pose kneel [--seed 1]     (takes the GPU queue itself)
    D:/ComfyUI/.venv/Scripts/python.exe tools/comfyui/pose_redraw.py cut   --id trooper [--pose kneel]
    then paint_normals --only=<id> and an import. build_character runs `cut` again at the end of its textures step.

Why: a thigh drawn standing and turned past about 60 degrees has no buttock and reads as a pipe (design/12-cast-redraw/HIPS_AND_THIGHS.md).
How: `base` lays the character's own parts out exactly where the game shows them in that pose, without arms; `draw` lets Qwen redraw only the
masked area of that picture over a rough sketch; `cut` divides the result by hand-traced outlines and undoes each bone's transform, so the
rig puts every pixel back where it was drawn. The pieces are rigid (the knee is drawn bent) and share the pixels around the knee: outline a
full round knee on both halves, so the joint stays closed while the pose is taken up.

<work>/poses/<pose>/redraw.json
  "window": [x, y, w, h]        part of the dump to draw, sides in multiples of 32
  "hide": ["arm_", ...]         parts left out of the base picture (prefix of the name); arms, hands and their armour by default
  "mask": [[[x, y], ...], ...]  areas to redraw, in window pixels; "keep": areas inside it that stay
  "guide": [marks]              rough sketch of the shape (make_parts.draw_guide), opaque; {"clear": polygon} empties an area first
  "prompt", "seed", "references": more pictures for the model to look at
  "drawing": file               the approved picture (redraw_s<seed>.png)
  "retouch": [marks]            small corrections on it before cutting; {"poly", "factor", "soft"} darkens or lightens an area
                                {"thin": polygon, "keep": 2.6, "below": 24} takes a too heavy outline down to `keep` pixels and removes ink inside
  "again": {"mask", "guide", "prompt", "seed", "drawing"}   second pass over small spots of the retouched drawing (draw --again); once it
                                has a "drawing" (again_s<seed>.png) that one is cut, after a "retouch" of its own
  "cut_tint": 0.86              brightness of the drawn pieces in the game, when the drawing came out lighter than the standing legs
  "tints": {slot: 0.82}         brightness of far parts in this pose (0.62 far legs look like someone else's next to the near one)
  "pieces": {slot: {"outline": [[x, y], ...], "z": 3}}
       "under": outline         hidden area that continues the piece below its neighbour, in the colour of its own nearest pixel
       "erase": outline         no drawing: the standing texture (texture pixels) without this area
       "same": true             the standing texture as it is, only the "tints" or "z" of this pose
  "bones": {...}                written by `base`: transforms of the bones in this pose (window pixels)
"""
import argparse
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, str(Path(__file__).parent))
from cut_parts import mesh_warp  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
HAZE = 32     # alpha below this is not part of the figure
ARMS = ["arm_", "hand_", "armor_shoulder", "armor_forearm"]


def load(path: Path) -> np.ndarray:
    with Image.open(path) as image:
        return np.array(image.convert("RGBA"))


def premultiplied(image: np.ndarray) -> np.ndarray:
    out = image.astype(np.float32)
    out[..., :3] *= out[..., 3:] / 255
    return out


def straight(image: np.ndarray) -> np.ndarray:
    alpha = image[..., 3:]
    out = np.dstack([np.where(alpha > 0.5, image[..., :3] * 255 / np.maximum(alpha, 0.5), 0), alpha])
    return out.clip(0, 255).round().astype(np.uint8)


def filled(outline: list, size: tuple[int, int]) -> np.ndarray:
    """Soft-edged area of an outline, 0..1."""
    big = np.zeros((size[1] * 4, size[0] * 4), np.uint8)
    cv2.fillPoly(big, [np.round(np.array(outline, float) * 4).astype(np.int32)], 255)
    return cv2.resize(big, size, interpolation=cv2.INTER_AREA).astype(np.float32) / 255


def over(below: np.ndarray, above: np.ndarray) -> np.ndarray:
    return above + below * (1 - above[..., 3:] / 255)


def compose(dump: dict, hide: list[str], tints: dict | None = None) -> np.ndarray:
    """The parts of a dump laid over each other as the game shows them (unlit), premultiplied."""
    size = tuple(dump["size"])
    canvas = np.zeros((size[1], size[0], 4), np.float32)
    for part in sorted(dump["parts"], key=lambda p: (p["z"], p["tree_index"])):
        if any(part["name"].startswith(prefix) for prefix in hide):
            continue
        texture = premultiplied(load(ROOT / part["file"].removeprefix("res://")))
        texture[..., :3] *= (tints or {}).get(part["name"], part["tint"])
        if part["kind"] == "mesh":
            shown = mesh_warp(texture, part, size)
        else:
            xx, xy, yx, yy, ox, oy = part["xform"]
            shown = cv2.warpAffine(texture, np.array([[xx, yx, ox], [xy, yy, oy]]), size, flags=cv2.INTER_AREA)
        canvas = over(canvas, shown)
    return canvas


def bone_matrix(xform: list) -> np.ndarray:
    xx, xy, yx, yy, ox, oy = xform
    return np.array([[xx, yx, ox], [xy, yy, oy], [0, 0, 1]], float)


def thinned(picture: np.ndarray, area: np.ndarray, keep: float, below: int) -> np.ndarray:
    """Ink (every channel under `below`) deeper than `keep` pixels inside the figure takes the colour of the cloth next to it."""
    solid = picture[..., 3] > 128
    ink = ndimage.binary_dilation(solid & area & (picture[..., :3].max(axis=2) < below), iterations=2) & solid
    extra = ink & area & (ndimage.distance_transform_edt(solid) > keep)
    nearest = ndimage.distance_transform_edt(ink | ~solid | ~area, return_distances=False, return_indices=True)
    out = picture.copy()
    out[extra, :3] = picture[nearest[0][extra], nearest[1][extra], :3]
    return out


def marked(picture: np.ndarray, marks: list) -> np.ndarray:
    """Lays marks over a picture: opaque shapes and lines in one colour, areas made darker or lighter, areas emptied."""
    from make_parts import draw_guide
    size = picture.shape[1::-1]
    for mark in marks:
        if "clear" in mark:
            picture = np.where(filled(mark["clear"], size)[..., None] > 0.5, 0, picture).astype(np.uint8)
            continue
        if "thin" in mark:
            picture = thinned(picture, filled(mark["thin"], size) > 0.5, mark["keep"], mark["below"])
            continue
        area = draw_guide(np.zeros_like(picture), [dict(mark, color=[255, 255, 255])])[..., :1].astype(np.float32)
        if mark.get("soft"):
            area = cv2.GaussianBlur(area, (0, 0), mark["soft"])[..., None]
        if "factor" in mark:
            picture = np.dstack([picture[..., :3] * (1 + (mark["factor"] - 1) * area / 255), picture[..., 3]]).clip(0, 255).round().astype(np.uint8)
            continue
        colour = np.dstack([np.broadcast_to(np.array(mark["color"], np.float32), (*area.shape[:2], 3)) * area / 255, area])
        picture = straight(over(premultiplied(picture), colour))
    return picture


def make_base(folder: Path, config: dict, dump_dir: Path) -> None:
    dump = json.loads((dump_dir / "armor.json").read_text(encoding="utf8"))
    x, y, w, h = config["window"]
    if w % 32 or h % 32 or x + w > dump["size"][0] or y + h > dump["size"][1]:
        raise SystemExit(f"[pose_redraw] window {config['window']}: sides in multiples of 32, inside the dump {dump['size']}")
    picture = straight(compose(dump, config.get("hide", ARMS), config.get("tints")))[y:y + h, x:x + w]
    Image.fromarray(picture).save(folder / "base.png")
    shift = np.array([[1, 0, -x], [0, 1, -y], [0, 0, 1]], float)
    config["bones"] = {bone["name"]: (shift @ bone_matrix(bone["xform"]))[:2].round(5).tolist() for bone in dump["bones"]}
    print(f"base.png {w}x{h}")


def edit(folder: Path, name: str, base: np.ndarray, config: dict, seed: int) -> None:
    from comfy_api import paste_masked, qwen
    size = base.shape[1::-1]
    mask = np.max([filled(area, size) for area in config["mask"]], axis=0) > 0.5
    for area in config.get("keep", []):
        mask &= filled(area, size) < 0.5
    Image.fromarray(mask.astype(np.uint8) * 255).save(folder / f"{name}_mask.png")
    Image.fromarray(paste_masked(base, marked(base, config.get("guide", [])), mask)).save(folder / f"{name}_guide.png")
    if seed < 0:
        return
    made = qwen("This is an RGBA image with transparency. " + config["prompt"] + " The image has alpha channel and the background is transparent.",
                images=[str(folder / f"{name}_guide.png"), *(str(ROOT / path) for path in config.get("references", []))], seed=seed,
                prefix=f"{folder.parents[1].name}_{folder.name}", resolution=0, mask=str(folder / f"{name}_mask.png"))[0]
    Image.fromarray(paste_masked(base, load(Path(made)), mask)).save(folder / f"{name}_s{seed}.png")
    print(f"{name}_s{seed}.png")


def draw(folder: Path, config: dict, seed: int | None, again: bool) -> None:
    """The first drawing starts from base.png, `again` from the retouched drawing."""
    part = config["again"] if again else config
    base = marked(load(folder / config["drawing"]), config.get("retouch", [])) if again else load(folder / "base.png")
    edit(folder, "again" if again else "redraw", base, part, part.get("seed", 1) if seed is None else seed)


def picture(folder: Path, config: dict) -> np.ndarray:
    """The approved drawing, premultiplied, without the haze the model leaves around the figure."""
    again = config.get("again", {}).get("drawing")
    image = load(folder / (again or config["drawing"]))
    image = marked(image, (config["again"] if again else config).get("retouch", []))
    image[image[..., 3] < HAZE] = 0
    return premultiplied(image)


def cut(folder: Path, config: dict, character_dir: Path, character: dict) -> None:
    pose, parts = folder.name, {part["name"]: part for part in character["parts"]}
    drawing = picture(folder, config) if "drawing" in config else None
    entries = []
    for slot, piece in config["pieces"].items():
        base = parts[slot]
        standing = character["textures"][base["texture"]]
        name, texture = base["texture"], standing
        if not piece.get("same"):
            old = premultiplied(load(character_dir / standing["file"]))
            pivot = np.array(standing["pivot"], float)
            name = f"{slot}_{pose}"
            if "erase" in piece:
                size = old.shape[1::-1]
                made = old * (1 - filled(piece["erase"], size)[..., None])
            else:
                # texture pixel -> bone -> window pixel; the canvas grows to hold a buttock wider than the standing thigh
                scale = character["texture_scale"]
                offset = np.array(base.get("pos", base.get("offset", [0, 0])), float)
                to_window = np.vstack([config["bones"][base["bone"]], [0, 0, 1]]) @ np.array([[scale, 0, offset[0]], [0, scale, offset[1]], [0, 0, 1]])
                own = drawing * filled(piece["outline"], drawing.shape[1::-1])[..., None]
                if "under" in piece:
                    solid = own[..., 3] > 250
                    nearest = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
                    own = over(drawing[tuple(nearest)] * filled(piece["under"], drawing.shape[1::-1])[..., None], own)
                ys, xs = np.nonzero(own[..., 3] > 0)
                corners = np.linalg.inv(to_window) @ np.array([[x, y, 1] for x in (xs.min(), xs.max()) for y in (ys.min(), ys.max())], float).T
                low = np.floor(np.minimum(corners[:2].min(1) + pivot, 0)).astype(int) - 2
                high = np.ceil(np.maximum(corners[:2].max(1) + pivot, old.shape[1::-1])).astype(int) + 2
                size = tuple((high - low).tolist())
                move = to_window @ np.array([[1, 0, low[0] - pivot[0]], [0, 1, low[1] - pivot[1]], [0, 0, 1]])
                made = cv2.warpAffine(own, move[:2], size, flags=cv2.INTER_LINEAR | cv2.WARP_INVERSE_MAP)
                pivot = pivot - low
                solid = np.nonzero(made[..., 3] > 8)
                y0, y1, x0, x1 = max(solid[0].min() - 2, 0), solid[0].max() + 3, max(solid[1].min() - 2, 0), solid[1].max() + 3
                made = made[y0:y1, x0:x1]
                pivot = pivot - (x0, y0)
                if (pivot < 0).any() or (pivot > made.shape[1::-1]).any():
                    raise ValueError(f"{folder}/redraw.json pieces.{slot}: the outline does not reach the joint")
            Image.fromarray(straight(made)).save(character_dir / f"parts/{name}.png")
            texture = {"file": f"parts/{name}.png", "size": list(made.shape[1::-1]), "pivot": pivot.round(2).tolist(),
                       "note": "tools/comfyui/pose_redraw.py"}
            character["textures"][name] = texture
        drawn = "outline" in piece
        tint = config.get("cut_tint", 1.0) if drawn else config.get("tints", {}).get(slot)  # the drawing already shows the far leg darker
        entries.append({"slot": slot, "texture": name, "bone": base["bone"], **({"z": piece["z"]} if "z" in piece else {}),
                        **({"tint": tint} if tint is not None else {}), **({"rigid": True} if drawn else {})})
        print(f"  {pose}/{slot}: {name} {texture['size']}")
    character.setdefault("pose_parts", {})[pose] = {"parts": entries, **({"switch": config["switch"]} if "switch" in config else {})}


def cut_character(character_id: str, work: Path, poses: list[str] | None = None) -> None:
    character_dir = ROOT / "art/characters" / character_id
    path = character_dir / "character.json"
    character = json.loads(path.read_text(encoding="utf8"))
    for config_path in sorted((work / "poses").glob("*/redraw.json")):
        config = json.loads(config_path.read_text(encoding="utf8"))
        if (poses is None or config_path.parent.name in poses) and "pieces" in config:
            cut(config_path.parent, config, character_dir, character)
    path.write_text(json.dumps(character, ensure_ascii=False, indent=2) + "\n", encoding="utf8", newline="\n")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("step", choices=["base", "draw", "cut"])
    ap.add_argument("--id", required=True)
    ap.add_argument("--pose")
    ap.add_argument("--dump", type=Path)
    ap.add_argument("--seed", type=int, help="-1 only writes the mask and the guide")
    ap.add_argument("--again", action="store_true", help="redraw the spots listed under \"again\"")
    args = ap.parse_args()
    work = ROOT / "art_src/characters" / args.id
    if args.step == "cut":
        return cut_character(args.id, work, [args.pose] if args.pose else None)
    folder = work / "poses" / args.pose
    path = folder / "redraw.json"
    config = json.loads(path.read_text(encoding="utf8"))
    if args.step == "base":
        make_base(folder, config, args.dump)
        path.write_text(json.dumps(config, ensure_ascii=False, indent=1) + "\n", encoding="utf8", newline="\n")
    else:
        draw(folder, config, args.seed, args.again)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
