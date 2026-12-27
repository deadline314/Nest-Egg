"""第四章的寄放清單用到的擺設（NE-614）：安全臺的工作檯與燈、天穹的回收櫃、病房外的傘架。去掉灰底、縮成遊戲用的四倍解析度、補法線與發光圖。
python art_src/environment/ward_list/build.py
原圖：本機 Qwen Image（bench.png、return_box.png、umbrella_stand.png 已去背）。
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[2] / "art/environment/scene_props"
SCALE = 4


def cut(picture: Image.Image, near: float, hole: int, floor: int, feet=(), keep=()) -> Image.Image:
    """和灰底差不多、連成一大片的就是背景；地上的影子也去掉，只留腳（feet 是左右範圍）；keep 是顏色和灰底太像、整塊都要留的地方。"""
    px = np.asarray(picture.convert("RGB")).astype(float)
    ground = np.median(np.concatenate([px[:12].reshape(-1, 3), px[:, :12].reshape(-1, 3)]), 0)
    glow = px.mean(2) - ground.mean()
    flat = (np.abs(px - px.mean(2, keepdims=True)).max(2) < 7) & (np.abs(glow) < near)
    spots, count = ndimage.label(flat)
    sizes = ndimage.sum(flat, spots, range(count + 1))
    solid = ~np.isin(spots, [i for i in range(1, count + 1) if sizes[i] >= hole])
    for left, top, right, bottom in keep:
        solid[top:bottom, left:right] = True
    if feet:
        across = np.zeros(px.shape[1], bool)
        for left, right in feet:
            across[left:right] = True
        solid[floor - 39:, ~across] = False
    solid[floor + 3:] = False
    spots, count = ndimage.label(solid)
    sizes = ndimage.sum(solid, spots, range(count + 1))
    solid = spots == sizes.argmax()
    solid = ndimage.binary_erosion(solid, iterations=1)
    alpha = ndimage.gaussian_filter(solid.astype(float), 0.8)
    out = Image.fromarray(np.dstack([px, alpha * 255]).round().astype("uint8"))
    return out.crop(out.getbbox())


def normals(picture: Image.Image) -> Image.Image:
    """大致面向前方，只有邊緣和掉漆的地方微微凸起；細管子才不會整根側過去、照不到光。"""
    pixels = np.asarray(picture).astype(float) / 255.0
    height = ndimage.gaussian_filter(pixels[..., :3].mean(2) * pixels[..., 3], 1.0)
    facing = np.dstack([-ndimage.sobel(height, 1), ndimage.sobel(height, 0), np.full_like(height, 3.5)])
    facing /= np.linalg.norm(facing, axis=2, keepdims=True)
    return Image.fromarray(np.dstack([(facing * 0.5 + 0.5) * 255, pixels[..., 3] * 255]).round().astype("uint8"))


def save(picture: Image.Image, wide: float, name: str, glow=None) -> None:
    size = (round(wide * SCALE), round(wide * SCALE * picture.height / picture.width))
    px = np.asarray(picture).astype(float)
    px[..., :3] *= px[..., 3:] / 255.0
    small = np.dstack([np.asarray(Image.fromarray(px[..., i].astype("float32")).resize(size, Image.LANCZOS)) for i in range(4)])
    small[..., :3] = small[..., :3] / np.maximum(small[..., 3:] / 255.0, 0.02)
    done = Image.fromarray(small.clip(0, 255).round().astype("uint8"))
    path = OUT / name.split("__")[0]
    done.save(path / f"{name}.png")
    normals(done).save(path / f"{name}_n.png")
    if glow is not None:
        lit = small.clip(0, 255) * glow(small)[..., None]
        lit[..., 3] = np.where(lit[..., :3].max(2) > 2, 255, 0)
        Image.fromarray(lit.round().astype("uint8")).save(path / f"{name}_glow.png")
    print(name, size, "world", round(wide, 1), round(size[1] / SCALE, 1))


def lit_bulb(px: np.ndarray) -> np.ndarray:
    return ((px[..., :3].min(2) - 185) / 40).clip(0, 1) * (np.arange(px.shape[0]) < px.shape[0] * 0.3)[:, None]


def lit_line(px: np.ndarray) -> np.ndarray:
    return ((px[..., 2] - px[..., 0] - 25) / 30).clip(0, 1) * (px[..., 2] > 120)


def main() -> None:
    save(cut(Image.open(HERE / "bench.png"), 26, 60, 860, ((172, 250), (982, 1058)), ((218, 476, 1006, 534), (168, 493, 1062, 534))), 66.0, "abandoned_factory__work_bench", lit_bulb)
    stand = Image.open(HERE / "umbrella_stand.png")
    stand = Image.merge("RGBA", [c.point(lambda v: min(250, round(v * 1.25 + max(0, v - 90) * 0.6))) for c in stand.split()[:3]] + [stand.getchannel("A")])
    save(stand.crop(stand.getbbox()), 18.5, "clinic__umbrella_stand")
    box = cut(Image.open(HERE / "return_box.png"), 26, 300, 1006, ((268, 306), (522, 560), (300, 530)), ((256, 270, 566, 985),))
    box = Image.merge("RGBA", [c.point(lambda v: round(v * 0.74)) for c in box.split()[:3]] + [box.getchannel("A")])   # 廠裡暗，全白會跳出來
    save(box, 20.0, "abandoned_factory__return_box", lit_line)


if __name__ == "__main__":
    main()
