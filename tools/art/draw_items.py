#!/usr/bin/env python3
"""Item pictures painted with the local Qwen Image 2.1 (NE-617).

    D:/ComfyUI/.venv/Scripts/python.exe tools/art/draw_items.py draw credits_small [--seed 4]   # one source picture
    python tools/art/draw_items.py export [names...]                                             # every size the game uses

Recipes: art_src/items/items.json (prompt, seed, glow, marks). `marks` are the few things that must be exact and are therefore not
left to the model: {"text", "at", "size", "angle", "colour"} or {"line": [[x, y], [x, y]], "width", "colour"}, in source pixels. Sources: art_src/items/<name>.png.
Exports: art/items/icons/<name>.png (32) and _hd.png (384); art/items/world/<name>.png (96) and _glow.png for what lies on the street.
A recipe called <name>_world draws the street picture of an item that stands there in another shape than in the bag. "fill" is how much of the square it takes up
(0.926 when left out): on the street that is its size. An item with a normal map (_n.png) is lit by the lamps, stands on its bottom edge and gets a new normal map with every export.
"""
import json
import os
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
SRC, ICONS, WORLD = ROOT / "art_src/items", ROOT / "art/items/icons", ROOT / "art/items/world"
FAINT = 8  # Qwen leaves a haze of alpha 1-8 on the empty background
FONT = ROOT / "assets_src/fonts/IBMPlexMono-Medium.ttf"


def recipes() -> dict:
    return json.loads((SRC / "items.json").read_text("utf-8"))


def draw(name: str, seed: int | None) -> None:
    data = recipes()
    if name not in data["items"]:
        sys.exit(f"art_src/items/items.json has no item '{name}'")
    item = data["items"][name]
    seed = item["seed"] if seed is None else seed
    os.environ["OUT_DIR"] = str(SRC / "_gen")
    sys.path.insert(0, str(ROOT / "tools/comfyui"))
    from comfy_api import qwen
    prompt = f"This is an RGBA image with transparency. {item['prompt']} {data['style']} The image has alpha channel and the background is transparent."
    made = qwen(prompt, w=1024, h=1024, seed=seed, prefix=f"item_{name}_s{seed}")[0]
    shutil.copy(made, SRC / f"{name}.png")
    print(f"made art_src/items/{name}.png, seed {seed}")


def marked(name: str) -> Image.Image:
    picture = Image.open(SRC / f"{name}.png").convert("RGBA")
    for mark in recipes()["items"][name].get("marks", []):
        layer = Image.new("RGBA", picture.size)
        pen, colour = ImageDraw.Draw(layer), tuple(mark["colour"])
        if "text" in mark:
            at = tuple(mark["at"])
            pen.text(at, mark["text"], colour, ImageFont.truetype(str(FONT), mark["size"]), anchor="mm")
            layer = layer.rotate(mark["angle"], Image.BICUBIC, center=at)
        else:
            pen.line([tuple(point) for point in mark["line"]], colour, mark["width"])
        picture = Image.alpha_composite(picture, layer)
    return picture


def cut_out(name: str, standing: bool = False) -> Image.Image:
    """The picture without its empty border, square, with a little air around it; what is standing touches the bottom edge."""
    pixels = np.array(marked(name))
    pixels[pixels[..., 3] <= FAINT] = 0
    ys, xs = np.nonzero(pixels[..., 3] > 40)
    if len(xs) == 0:
        sys.exit(f"art_src/items/{name}.png is empty")
    picture = Image.fromarray(pixels[ys.min():ys.max() + 1, xs.min():xs.max() + 1])
    side = round(max(picture.size) / recipes()["items"][name].get("fill", 0.926))
    square = Image.new("RGBA", (side, side))
    square.paste(picture, ((side - picture.width) // 2, (side - picture.height) // (1 if standing else 2)))
    return square


def shrink(picture: Image.Image, size: int) -> Image.Image:
    """Shrink with premultiplied alpha, so no dark or light rim appears."""
    values = np.asarray(picture, np.float32) / 255
    values = np.dstack([values[..., :3] * values[..., 3:], values[..., 3]])
    small = np.dstack([np.asarray(Image.fromarray(values[..., i]).resize((size, size), Image.LANCZOS)) for i in range(4)]).clip(0, 1)
    small[..., :3] /= np.maximum(small[..., 3:], 1e-4)
    return Image.fromarray((small.clip(0, 1) * 255 + .5).astype(np.uint8))


def glow_of(picture: Image.Image, colour: list[int]) -> Image.Image:
    """Only what is close to the item's own light colour glows."""
    pixels = np.asarray(picture, np.float32)
    rgb, light = pixels[..., :3], np.array(colour, np.float32)
    near = (rgb @ light) / (np.linalg.norm(rgb, axis=2) * np.linalg.norm(light) + 1e-3)
    strength = ((near - .95) / .04).clip(0, 1) * ((rgb.max(2) - 90) / 90).clip(0, 1) * pixels[..., 3] / 255
    return Image.fromarray(np.dstack([rgb, strength * 255]).astype(np.uint8))


def export(name: str) -> None:
    items = recipes()["items"]
    if name.endswith("_world"):
        return  # exported together with the item it belongs to
    picture = cut_out(name)
    shrink(picture, 32).save(ICONS / f"{name}.png", optimize=True)
    shrink(picture, 384).save(ICONS / f"{name}_hd.png", optimize=True)
    if (WORLD / f"{name}.png").exists():
        source = f"{name}_world" if f"{name}_world" in items else name
        normal = WORLD / f"{name}_n.png"
        small = shrink(cut_out(source, normal.exists()), 96)
        small.save(WORLD / f"{name}.png", optimize=True)
        glow = glow_of(small, items[source]["glow"]) if "glow" in items[source] else Image.new("RGBA", (96, 96))
        glow.save(WORLD / f"{name}_glow.png", optimize=True)
        if normal.exists():
            sys.path.insert(0, str(ROOT / "tools/assets"))
            from depth_normals import depth_normal_map
            lit = depth_normal_map(np.asarray(shrink(cut_out(source, True), 384), np.float32) / 255)
            Image.fromarray((lit[..., :3] * 255 + .5).astype(np.uint8)).resize((96, 96), Image.BOX).save(normal, optimize=True)
    print("exported", name)


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] not in ("draw", "export"):
        sys.exit(__doc__)
    if sys.argv[1] == "draw":
        draw(sys.argv[2], int(sys.argv[sys.argv.index("--seed") + 1]) if "--seed" in sys.argv else None)
    else:
        for each in sys.argv[2:] or list(recipes()["items"]):
            export(each)
