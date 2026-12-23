"""送午飯（NE-588）的部件交付：把 raw/ 的原圖裁掉空白、縮到遊戲用的大小，寫進 art/minigames/meal_round/。
推車沿用診所護理推車：清掉桌面的東西與掛袋、左右翻（把手在左邊）。
用法：python art_src/minigames/meal_round/build.py"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
OUT = ROOT / "art/minigames/meal_round"
CART = ROOT / "art/environment/scene_props/nursing_ward/nursing_ward__nurse_cart.png"
SIZES = {"pot": 120, "hatch": 260, "bowl": 96, "lunchbox": 96, "hands_old": 220, "hands_iv": 220, "hands_young": 220}   # 寬（像素）

HANDLE_RISE = 42


def trolley() -> Image.Image:
    a = np.array(Image.open(CART).convert("RGBA"))
    a[:42, 20:181] = 0       # 桌面上的東西
    a[:26] = 0
    a[47:196, 196:] = 0      # 掛在把手上的袋子
    fade = np.linspace(0.0, 1.0, 24)[:, None, None]
    joint = (a[82:106] * (1.0 - fade) + a[142:166] * fade).round().astype(np.uint8)
    a = np.concatenate([a[:82], joint, a[166:]])   # 腳短一截：送飯的矮推車，鍋口才到得了窗台，也不必把圖壓扁
    image = Image.fromarray(a).transpose(Image.FLIP_LEFT_RIGHT)
    a = np.array(image.crop(image.getbbox()))
    # 推把加高：把手那一段往上移、中間接直桿，站著推才搆得到
    post = a[15:16, :40].copy()
    post[:, 12:32] = 0   # 兩根直桿中間是空的
    tall = np.pad(a, ((HANDLE_RISE, 0), (0, 0), (0, 0)))
    tall[:HANDLE_RISE + 15, :40] = np.concatenate([a[:15, :40], np.repeat(post, HANDLE_RISE, axis=0)])
    return Image.fromarray(tall)


def hatch_only(image: Image.Image) -> Image.Image:
    """窗的原圖連著一塊牆：照窗框與檯面的外緣切下來（四倍大畫遮罩再縮，邊緣才平順）。"""
    k = 4
    mask = Image.new("L", (image.width * k, image.height * k), 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle([v * k for v in (193, 133, 1031, 800)], 38 * k, fill=255)
    draw.polygon([(x * k, y * k) for x, y in ((196, 757), (1030, 757), (1062, 777), (1062, 840), (1055, 847), (173, 847), (166, 840), (166, 777))], fill=255)
    a = np.array(image)
    a[..., 3] = np.minimum(a[..., 3], np.asarray(mask.resize(image.size, Image.LANCZOS)))
    return Image.fromarray(a)


def part(name: str, width: int) -> Image.Image:
    source = next((HERE / "raw").glob(f"{name}_*.png"))
    image = Image.open(source).convert("RGBA")
    a = np.array(hatch_only(image) if name == "hatch" else image)
    a[a[..., 3] < 24] = 0
    image = Image.fromarray(a)
    if name.startswith("hands"):   # 三雙手同一個比例：只裁上下，不裁左右
        image = image.rotate(180)
        if name == "hands_young":   # 兩袖之間露出來的衣襬：照袖子內緣切掉，窗裡才不會飄著一塊布
            clear = Image.new("RGBA", image.size, (0, 0, 0, 0))
            hem = Image.new("L", image.size, 0)
            ImageDraw.Draw(hem).polygon([(322, 0), (330, 52), (369, 104), (371, 146), (400, 190), (800, 190), (834, 122), (848, 60), (864, 0)], fill=255)
            image = Image.composite(clear, image, hem)
        image = image.crop((0, 0, image.width, image.getbbox()[3]))
    else:
        image = image.crop(image.getbbox())
    # 先乘透明度再縮，邊緣不會帶到背景色
    p = np.asarray(image, dtype=np.float32) / 255.0
    p = np.dstack([p[..., :3] * p[..., 3:], p[..., 3:]])
    size = (width, round(image.height * width / image.width))
    small = np.dstack([np.asarray(Image.fromarray(p[..., c]).resize(size, Image.LANCZOS)) for c in range(4)]).clip(0, 1)
    alpha = np.maximum(small[..., 3:], 1e-4)
    return Image.fromarray((np.dstack([(small[..., :3] / alpha).clip(0, 1), small[..., 3]]) * 255).round().astype(np.uint8))


def bowl_full(bowl: Image.Image) -> Image.Image:
    """捧在手上的那一碗：碗口盛滿粥，再把碗口壓扁成平視的角度（窗台上的碗是從上往下看）。"""
    k = 4
    full = Image.new("RGBA", (bowl.width * k, bowl.height * k), (0, 0, 0, 0))
    draw = ImageDraw.Draw(full)
    cx, cy, rx, ry = 47.7 * k, 27.8 * k, 39.5 * k, 21.0 * k
    draw.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=(112, 100, 80, 255))      # 碗壁在粥面上的影子
    draw.ellipse((cx - rx + 5 * k, cy - ry + 6 * k, cx + rx - 5 * k, cy + ry - k), fill=(186, 170, 134, 255))
    draw.arc((cx - rx * 0.6, cy - ry * 0.2, cx + rx * 0.6, cy + ry * 0.8), 200, 290, fill=(214, 203, 174, 255), width=2 * k)
    image = Image.alpha_composite(bowl, full.resize(bowl.size, Image.LANCZOS))
    rim = 53
    out = Image.new("RGBA", (bowl.width, 24 + bowl.height - rim), (0, 0, 0, 0))
    out.paste(image.crop((0, 0, bowl.width, rim)).resize((bowl.width, 24), Image.LANCZOS), (0, 0))
    out.paste(image.crop((0, rim, bowl.width, bowl.height)), (0, 24))
    return out


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    images = {"trolley": trolley()}
    for name, width in SIZES.items():
        if any((HERE / "raw").glob(f"{name}_*.png")):
            images[name] = part(name, width)
            if name == "bowl":   # 白瓷在桌燈下會過曝，壓暗一點
                images[name] = Image.merge("RGBA", [band.point(lambda v: int(v * 0.82)) if k < 3 else band for k, band in enumerate(images[name].split())])
        else:
            print("missing", name)
    images["bowl_full"] = bowl_full(images["bowl"])
    for name, image in images.items():
        image.save(OUT / f"{name}.png")
        print(name, image.size)


if __name__ == "__main__":
    main()
