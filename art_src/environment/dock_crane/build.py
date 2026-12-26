"""碼頭倉庫天車的捲揚機與吊具（NE-638）：清掉鏤空處殘留的白點，縮成遊戲用的四倍解析度，補法線圖；另外拼一張吊具落在貨櫃頂上的樣子。
python art_src/environment/dock_crane/build.py
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[2] / "art/environment/scene_props/dock_warehouse"
SCALE = 4
TROLLEY = (44, 20)
# 吊具原圖：環的中心、兩個鉤子勾住貨櫃吊孔的那一點、環左右各切到哪裡。
RING = (411, 29)
HOOKS = ((36, 243), (786, 243))
RING_X = (376, 446)
# 一條腿在遊戲裡多長；貨櫃兩個吊孔離中心多遠、離頂邊多深（data 裡貨櫃 185×81，圖上的孔量出來的）。
LEG = 94.0
CORNER = (89.0, 3.0)
LYING = (196, 20)
ROOF = 9   # 這張圖的第幾像素是貨櫃頂


def clean(picture: Image.Image) -> Image.Image:
    """鏈環與捲筒縫裡沒去乾淨的白底：又亮又沒有顏色的小塊。"""
    pixels = np.asarray(picture.convert("RGBA")).copy()
    light = (pixels[..., :3].min(2) > 205) & (pixels[..., 3] > 0)
    spots, count = ndimage.label(light)
    sizes = ndimage.sum(light, spots, range(count + 1))
    left = np.isin(spots, [i for i in range(1, count + 1) if sizes[i] >= 4])
    pixels[ndimage.binary_dilation(left) & (pixels[..., :3].min(2) > 150), 3] = 0
    return Image.fromarray(pixels)


def even(sling: Image.Image) -> Image.Image:
    """右邊那條腿用左邊的鏡射：原圖右鉤上的鏽斑讀起來像字。"""
    half = sling.crop((0, 0, RING_X[0], sling.height))
    out = Image.new("RGBA", (RING[0] * 2 + 1, sling.height))
    out.paste(half, (0, 0))
    out.paste(sling.crop((RING_X[0], 0, RING_X[1], sling.height)), (RING_X[0], 0))
    out.paste(half.transpose(Image.FLIP_LEFT_RIGHT), (out.width - half.width, 0))
    return out


def normals(picture: Image.Image) -> Image.Image:
    pixels = np.asarray(picture).astype(float) / 255.0
    height = ndimage.gaussian_filter(pixels[..., :3].mean(2) * pixels[..., 3], 1.0)
    across, down = ndimage.sobel(height, 1), ndimage.sobel(height, 0)
    facing = np.dstack([-across, down, np.full_like(height, 0.7)])
    facing /= np.linalg.norm(facing, axis=2, keepdims=True)
    return Image.fromarray(np.dstack([(facing * 0.5 + 0.5) * 255, pixels[..., 3] * 255]).round().astype("uint8"))


def save(picture: Image.Image, name: str) -> None:
    picture.save(OUT / f"dock_warehouse__{name}.png")
    normals(picture).save(OUT / f"dock_warehouse__{name}_n.png")
    print(name, picture.size)


def lying(sling: Image.Image, ratio: float) -> Image.Image:
    """鋼索斷了以後：鉤子還勾在吊孔裡，兩條腿攤平在貨櫃頂上，環在中間。"""
    size = (LYING[0] * SCALE, LYING[1] * SCALE)
    grip = round((ROOF + CORNER[1]) * SCALE)
    out = Image.new("RGBA", size)
    for i, (hook, crop) in enumerate(zip(HOOKS, ((0, RING_X[0] + 2), (RING_X[1] - 2, sling.width)))):
        leg = Image.new("RGBA", sling.size)
        leg.paste(sling.crop((crop[0], 0, crop[1], sling.height)), (crop[0], 0))
        way = 1 if i == 0 else -1
        angle = np.degrees(np.arctan2(HOOKS[0][1] - RING[1], RING[0] - HOOKS[0][0])) - 1.8   # 環那一頭擱在頂上，比吊孔高一點
        side = max(sling.size) * 2
        room = Image.new("RGBA", (side, side))
        room.paste(leg, (side // 2 - hook[0], side // 2 - hook[1]))
        turned = room.rotate(-angle * way, Image.BICUBIC)
        turned = turned.resize((round(side * ratio), round(side * ratio)), Image.LANCZOS)
        x = size[0] // 2 - way * round(CORNER[0] * SCALE)
        out.alpha_composite(turned.crop((turned.width // 2 - x, turned.height // 2 - grip, turned.width // 2 - x + size[0], turned.height // 2 - grip + size[1])))
    ring = sling.crop((RING_X[0], 0, RING_X[1], RING[1] * 2 + 4))
    ring = ring.resize((round(ring.width * ratio), round(ring.height * ratio * 0.45)), Image.LANCZOS)   # 躺平的環看到的是側面
    out.alpha_composite(ring, (size[0] // 2 - ring.width // 2, ROOF * SCALE - ring.height * 2 // 3))
    return out


def main() -> None:
    trolley = clean(Image.open(HERE / "dock_warehouse__crane_trolley.png"))
    save(trolley.resize((TROLLEY[0] * SCALE, TROLLEY[1] * SCALE), Image.LANCZOS), "crane_trolley")
    sling = even(clean(Image.open(HERE / "dock_warehouse__container_sling.png")))
    ratio = LEG * SCALE / float(np.hypot(RING[0] - HOOKS[0][0], HOOKS[0][1] - RING[1]))
    save(sling.resize((round(sling.width * ratio), round(sling.height * ratio)), Image.LANCZOS), "container_sling")
    save(lying(sling, ratio), "sling_lying")
    print("ratio %.4f" % ratio)


if __name__ == "__main__":
    main()
