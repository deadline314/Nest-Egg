"""市集的收租窗口（NE-638）：原圖是一塊方方正正的牆，換成站得住的亭子——窗、檯面與紙照舊，外面是鐵皮屋簷、鐵柱、浪板與底座。
大小與窗的位置不變，窗裡的人與過場照舊對得上。
python art_src/environment/market_rent_booth/build.py  → art/environment/scene_props/neon_market/neon_market__rent_window.png 與 _n.png
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "dock_crane"))
from build import normals  # noqa: E402

PROPS = HERE.parents[2] / "art/environment/scene_props"
OUT = PROPS / "neon_market/neon_market__rent_window"
# 原圖裡要留下的：窗框（左、上、右、下）、檯面、紙。
WINDOW = (48, 55, 319, 266)
SHELF = (7, 265, 387, 287)
NOTICE = (326, 136, 371, 193)
# 鐵門那張圖裡借的：屋簷、左邊的柱子、一段沒有塗鴉的鐵片。
EAVES = (36, 0, 402, 58)
POST = (70, 62, 92, 372)
SLATS = (94, 272, 350, 336)
GREEN = np.array([0.62, 0.74, 0.70])
FOOT = 22
# 捲門底下看得到屋裡的那一塊，和檯燈的燈口。
PANE = (58, 130, 302, 264)
LAMP = (102, 212)


def tint(picture: Image.Image, colour: np.ndarray, light: float) -> Image.Image:
    pixels = np.asarray(picture.convert("RGBA")).astype(float)
    grey = pixels[..., :3].mean(2, keepdims=True)
    pixels[..., :3] = np.clip((grey * 0.75 + pixels[..., :3] * 0.25) * colour * light, 0, 255)
    return Image.fromarray(pixels.astype("uint8"))


def ribs(size: tuple[int, int], pitch: int, seed: int) -> Image.Image:
    """直的浪板：一條亮一條暗，加上從釘子往下流的水痕、下緣的鏽。"""
    wide, high = size
    random = np.random.default_rng(seed)
    x = np.arange(wide)
    wave = 0.5 + 0.5 * np.cos(x / pitch * 2 * np.pi)
    base = 54 + 34 * wave ** 1.6
    base[(x % pitch) == pitch // 2] *= 0.55  # 浪谷一條墨線
    plate = np.repeat(base[None, :], high, 0)
    grain = ndimage.gaussian_filter(random.normal(size=(high, wide)), (14, 1.2))
    plate *= 1 + 0.10 * grain / grain.std()
    colour = plate[..., None] * np.array([0.80, 0.98, 0.94])
    down = np.linspace(0, 1, high)[:, None]
    rust = ndimage.gaussian_filter(random.normal(size=(high, wide)), (9, 3))
    rust = np.clip(rust / rust.std() - 1.25 + 1.5 * down ** 3, 0, 1)[..., None]
    colour = colour * (1 - rust * 0.7) + np.array([92, 58, 40]) * (0.55 + 0.45 * wave[None, :, None]) * rust * 0.7
    for nail in range(pitch, wide - 4, pitch * 3):
        run = random.integers(18, 46)
        for y in range(8, min(high, 8 + run)):
            colour[y, nail:nail + 2] *= 0.62 + 0.38 * (y - 8) / run
        colour[5:8, nail - 1:nail + 2] = (26, 30, 30)
        colour[5, nail] = (120, 130, 126)
    return Image.fromarray(np.clip(colour, 0, 255).astype("uint8")).convert("RGBA")


def lit(booth: Image.Image) -> Image.Image:
    """整座亮一階（攤道上才看得出浪板和木檻），檯燈的光照在窗裡；同一片光也寫進自發光。"""
    pixels = np.asarray(booth).astype(float)
    pixels[..., :3] = 255 * (pixels[..., :3] / 255) ** 0.72 * 1.12
    y, x = np.mgrid[:booth.height, :booth.width]
    left, top, right, bottom = PANE
    inside = (x >= left) & (x < right) & (y >= top) & (y < bottom)
    warm = np.exp(-(((x - LAMP[0]) / 120.0) ** 2 + ((y - LAMP[1]) / 70.0) ** 2)) * inside
    pixels[..., :3] += warm[..., None] * np.array([96, 66, 34])
    old = np.asarray(Image.open(HERE / "window_glow.png").convert("RGBA")).astype(float)
    glow = np.zeros_like(old)
    share = old[..., 3:] / 255
    glow[..., :3] = np.array([255, 188, 112]) * (1 - share) + old[..., :3] * share
    glow[..., 3] = np.maximum(old[..., 3], warm * 62)
    Image.fromarray(glow.astype("uint8")).save(OUT.with_name(OUT.name + "_glow.png"))
    return Image.fromarray(np.clip(pixels, 0, 255).astype("uint8"))


def main() -> None:
    old = Image.open(HERE / "window.png").convert("RGBA")
    door = Image.open(PROPS / "anchor_phone_booth/anchor_phone_booth__shutter_graffiti.png").convert("RGBA")
    wide, high = old.size
    booth = Image.new("RGBA", old.size)
    body = (14, 40, wide - 14, high - FOOT + 4)
    booth.paste(ribs((body[2] - body[0], body[3] - body[1]), 13, 7), body[:2])
    # 腰板：檯面底下釘兩塊橫的舊鐵片，和上半部分得開
    slats = tint(door.crop(SLATS), GREEN, 0.62).resize((wide - 60, 64), Image.LANCZOS)
    booth.alpha_composite(slats, (30, 380))
    ink = ImageDraw.Draw(booth)
    ink.rectangle((29, 379, wide - 31, 444), outline=(16, 20, 21, 255), width=2)
    for x in (38, wide // 2, wide - 40):
        for y in (386, 437):
            ink.ellipse((x - 2, y - 2, x + 2, y + 2), fill=(20, 24, 24, 255))
            ink.point((x - 1, y - 1), fill=(130, 138, 134, 255))
    # 兩根柱子一直到地上，底座是一條厚木檻
    post = tint(door.crop(POST), GREEN, 0.72).resize((20, high - 40), Image.LANCZOS)
    booth.alpha_composite(post, (8, 40))
    booth.alpha_composite(post.transpose(Image.FLIP_LEFT_RIGHT), (wide - 28, 40))
    sill = old.crop((8, 266, wide - 8, 286)).resize((wide - 4, FOOT), Image.LANCZOS)
    booth.alpha_composite(tint(sill, np.array([1.0, 0.9, 0.8]), 0.62), (2, high - FOOT))
    ink.rectangle((2, high - FOOT, wide - 3, high - 1), outline=(14, 14, 14, 255), width=2)
    # 屋簷在窗上面往前伸，底下一片影子
    shade = Image.new("RGBA", old.size)
    ImageDraw.Draw(shade).rectangle((12, 40, wide - 13, 74), fill=(0, 0, 0, 150))
    ImageDraw.Draw(shade).polygon([(9, 288), (wide - 9, 288), (wide - 26, 326), (26, 326)], fill=(0, 0, 0, 120))
    window = old.crop(WINDOW)
    booth.alpha_composite(window, WINDOW[:2])
    ink.rectangle((WINDOW[0] - 1, WINDOW[1] - 1, WINDOW[2], WINDOW[3]), outline=(16, 18, 18, 255), width=2)
    booth.alpha_composite(shade.filter(ImageFilter.GaussianBlur(3)))
    notice = old.crop(NOTICE)
    booth.alpha_composite(notice, NOTICE[:2])
    for x in (52, wide - 60):  # 檯面底下兩支斜撐
        ink.polygon([(x, 286), (x + 8, 286), (x + 8, 318), (x, 312)], fill=(44, 50, 49, 255), outline=(14, 16, 16, 255))
        ink.line([(x + 2, 288), (x + 2, 310)], fill=(86, 98, 94, 255))
    booth.alpha_composite(old.crop(SHELF), SHELF[:2])
    eaves = tint(door.crop(EAVES), np.array([0.95, 0.88, 0.80]), 0.66).resize((wide, 54), Image.LANCZOS)
    booth.alpha_composite(eaves, (0, 0))
    booth = lit(booth)
    booth.save(OUT.with_name(OUT.name + ".png"))
    normals(booth).save(OUT.with_name(OUT.name + "_n.png"))
    print(booth.size)


if __name__ == "__main__":
    main()
