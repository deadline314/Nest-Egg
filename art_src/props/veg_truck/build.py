"""菜車與菜箱（NE-681）：補好去背咬掉的地方，切成車身、蓋在菜箱前面的側板，再縮到遊戲用的大小。
執行：python art_src/props/veg_truck/build.py"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[2] / "art/props/veg_truck"
SHRINK = 0.6
RAIL = 279             # 近側板的上緣
BED = (412, 1056)      # 車斗從哪裡到哪裡
POST = [(1034, 34), (1046, 90), (1050, 170), (1050, 300)]   # 車尾撐帆布的鐵管


def mend(truck: Image.Image) -> Image.Image:
    under = Image.new("RGBA", truck.size)
    pen = ImageDraw.Draw(under)
    pen.rectangle((BED[0], 262, BED[1], RAIL + 6), fill=(24, 32, 40, 255))   # 兩片側板中間看得到的車斗
    pen.line(POST, fill=(38, 36, 40, 255), width=9, joint="curve")
    pen.line([(x + 2, y) for x, y in POST], fill=(84, 74, 72, 255), width=3, joint="curve")
    solid = np.array(truck.getchannel("A")) > 128
    holes = ndimage.binary_closing(np.pad(solid, 20), iterations=12)[20:-20, 20:-20] & ~solid
    holes[:395] = False                 # 只補底盤；帆布與車窗之間本來就是空的
    fill = np.zeros((*solid.shape, 4), np.uint8)
    fill[holes] = (20, 24, 30, 255)
    under.alpha_composite(Image.fromarray(fill, "RGBA"))
    seam = np.array(truck)
    band = seam[RAIL - 14:RAIL + 3, BED[0]:BED[1]]
    band[band[..., :3].astype(int).sum(-1) > 420] = (30, 40, 50, 255)   # 兩片側板中間去背留下的白點
    under.alpha_composite(Image.fromarray(seam, "RGBA"))
    return under


def clean(image: Image.Image) -> Image.Image:
    """邊緣去背留下的亮點：比旁邊的實心顏色亮很多就換成旁邊的顏色。"""
    pixels = np.array(image).astype(int)
    alpha = pixels[..., 3]
    inside = ndimage.binary_erosion(alpha > 200, iterations=4)
    near = ndimage.distance_transform_edt(~inside, return_distances=False, return_indices=True)
    core = pixels[near[0], near[1], :3]
    halo = (alpha > 0) & (alpha < 230) & ~inside & (pixels[..., :3].sum(-1) - core.sum(-1) > 150)
    pixels[halo, :3] = core[halo]
    return Image.fromarray(pixels.astype(np.uint8), "RGBA")


def save(image: Image.Image, name: str, width: int) -> None:
    image.resize((width, round(image.height * width / image.width)), Image.LANCZOS).save(OUT / f"{name}.png")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    truck = mend(clean(Image.open(HERE / "veg_truck.png").convert("RGBA")))
    wide = round(truck.width * SHRINK)
    save(truck, "truck", wide)
    front = Image.new("RGBA", truck.size)
    box = (BED[0], RAIL, BED[1], truck.height)
    front.paste(truck.crop(box), box)
    save(front, "truck_side", wide)
    for kind in ("cabbage", "radish", "scallion"):
        save(clean(Image.open(HERE / f"crate_{kind}.png").convert("RGBA")), kind, 180)
