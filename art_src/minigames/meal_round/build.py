"""送午飯（NE-588）的部件交付：把 raw/ 的原圖裁掉空白、縮到遊戲用的大小，寫進 art/minigames/meal_round/。
推車沿用診所護理推車：清掉桌面的東西與掛袋、左右翻（把手在左邊）。
用法：python art_src/minigames/meal_round/build.py"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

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


# 三張手的原圖（轉正之後）裡碗的中心與半徑
BOWLS = {"hands_old": (584.5, 530.1, 282.4, 232.4), "hands_iv": (608.3, 551.6, 214.4, 179.6), "hands_young": (611.8, 538.5, 234.4, 220.0)}


def enamel_bowl(image: Image.Image, name: str) -> Image.Image:
    """手裡捧的碗重畫成用舊的搪瓷碗（NE-664）：看得到碗口的厚度、往下收的內壁和碗底。手指照原圖蓋在前面。"""
    a = np.array(image).astype(int)
    span = a[..., :3].max(-1) - a[..., :3].min(-1)
    cx, cy, rx, ry = BOWLS[name]
    yy, xx = np.mgrid[:image.height, :image.width]
    inside = ((xx - cx) / (rx + 4)) ** 2 + ((yy - cy) / (ry + 4)) ** 2 < 1.0
    old = Image.fromarray(((a[..., 3] > 200) & (span < 22) & inside).astype(np.uint8) * 255)   # 白瓷是灰階的，手是膚色
    old = old.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5))   # 補掉原圖碗裡的細線，不吃到手的外框
    k = 2
    rng = np.random.default_rng(int(cx))
    art = Image.new("RGB", (image.width * k, image.height * k), (150, 151, 144))
    draw = ImageDraw.Draw(art)

    def ring(scale: float, dy: float, tone: tuple, sy: float = 1.0) -> None:
        w, h, y = rx * scale, ry * scale * sy, cy + dy * ry
        draw.ellipse([(cx - w) * k, (y - h) * k, (cx + w) * k, (y + h) * k], fill=tone)

    def arc(scale: float, dy: float, start: float, end: float, tone: tuple, width: float) -> None:
        t = np.radians(np.linspace(start, end, 60))
        points = [((cx + np.cos(v) * rx * scale) * k, (cy + dy * ry + np.sin(v) * ry * scale) * k) for v in t]
        draw.line(points, fill=tone, width=round(width * k), joint="curve")

    ring(1.02, 0.0, (34, 38, 46))                 # 外框
    ring(0.985, 0.0, (58, 74, 98))                # 深藍的碗口
    arc(0.955, 0.0, 20, 160, (98, 118, 142), 7)   # 靠近看的人的那一段吃光
    ring(0.915, 0.012, (76, 80, 82))              # 碗口往裡翻下去的暗邊
    ring(0.895, 0.022, (150, 151, 142))           # 內壁
    ring(0.86, 0.06, (178, 178, 167))
    ring(0.80, 0.125, (190, 190, 178))            # 對面的壁迎著光
    ring(0.70, 0.17, (166, 167, 157))             # 往碗底收
    ring(0.60, 0.20, (138, 140, 133))             # 碗底一圈的轉折
    ring(0.575, 0.215, (170, 170, 159))
    ring(0.50, 0.25, (180, 180, 168))
    arc(0.80, 0.035, 200, 238, (214, 214, 202), 9)   # 壁上的反光
    arc(0.80, 0.035, 244, 252, (208, 208, 196), 6)
    arc(0.53, 0.21, 30, 118, (196, 196, 184), 4)
    for _ in range(26):                           # 湯匙刮出來的細痕
        v, r = rng.uniform(0, 2 * np.pi), rng.uniform(0.1, 0.72)
        x, y = cx + np.cos(v) * rx * r, cy + (0.18 + np.sin(v) * r) * ry
        turn = rng.uniform(-0.5, 0.5)
        size = rng.uniform(10, 34)
        draw.line([x * k, y * k, (x + np.cos(turn) * size) * k, (y + np.sin(turn) * size) * k], fill=(152, 152, 142), width=k)
    for v in np.radians([38, 71, 118, 236, 292]):   # 碗口磕掉的瓷，露出裡面的鐵
        x, y = cx + np.cos(v) * rx * 0.955, cy + np.sin(v) * ry * 0.955
        n = 9
        reach = rng.uniform(5, 10)
        chip = [(x + np.cos(t) * reach * rng.uniform(0.9, 1.7), y + np.sin(t) * reach * rng.uniform(0.6, 1.0)) for t in np.linspace(0, 2 * np.pi, n, endpoint=False)]
        draw.polygon([(px * k, py * k) for px, py in chip], fill=(112, 82, 62))
        draw.polygon([((px * 0.6 + x * 0.4) * k, (py * 0.6 + y * 0.4) * k) for px, py in chip], fill=(48, 44, 44))
    art = art.resize(image.size, Image.LANCZOS).convert("RGBA")
    art.putalpha(image.getchannel("A"))
    return Image.composite(art, image, old.filter(ImageFilter.GaussianBlur(0.8)))


def enamel_rim(bowl: Image.Image) -> Image.Image:
    """沒人捧的那一碗也是同一款：深藍碗口、看得到內壁。"""
    k = 4
    top = bowl.resize((bowl.width * k, bowl.height * k), Image.LANCZOS)
    alpha = top.getchannel("A")
    draw = ImageDraw.Draw(top)
    for w, h, y, tone in ((47.6, 27.4, 27.6, (40, 50, 68)), (46.6, 26.4, 27.4, (52, 66, 88)), (43.2, 23.4, 27.8, (66, 70, 72)), (42.4, 22.6, 28.2, (146, 147, 139)),
            (36.0, 17.4, 30.4, (130, 131, 124)), (28.0, 12.6, 32.6, (112, 114, 108)), (26.6, 11.8, 33.0, (138, 138, 130))):
        draw.ellipse([(47.7 - w) * k, (y - h) * k, (47.7 + w) * k, (y + h) * k], fill=(*tone, 255))
    draw.arc([2.6 * k, 2.6 * k, 92.8 * k, 52.6 * k], 30, 150, fill=(88, 106, 128, 255), width=round(1.3 * k))
    for v in np.radians([52, 110, 205, 310]):
        x, y = 47.7 + np.cos(v) * 45, 27.5 + np.sin(v) * 25
        draw.ellipse([(x - 1.3) * k, (y - 0.8) * k, (x + 1.3) * k, (y + 0.8) * k], fill=(74, 56, 46, 255))
    top.putalpha(alpha)
    return top.resize(bowl.size, Image.LANCZOS)


def part(name: str, width: int) -> Image.Image:
    source = next((HERE / "raw").glob(f"{name}_*.png"))
    image = Image.open(source).convert("RGBA")
    a = np.array(hatch_only(image) if name == "hatch" else image)
    a[a[..., 3] < 24] = 0
    image = Image.fromarray(a)
    if name.startswith("hands"):   # 三雙手同一個比例：只裁上下，不裁左右
        image = enamel_bowl(image.rotate(180), name)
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
    face = Image.new("L", full.size, 0)
    ImageDraw.Draw(face).ellipse((cx - rx + 5 * k, cy - ry + 6 * k, cx + rx - 5 * k, cy + ry - k), fill=255)
    porridge = Image.open(OUT / "porridge.png").convert("RGBA").crop((20, 20, 212, 162)).resize(full.size, Image.LANCZOS)   # 粥面由 paint_ladle.py 畫
    full.paste(porridge, (0, 0), face)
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
                images[name] = enamel_rim(images[name])
        else:
            print("missing", name)
    images["bowl_full"] = bowl_full(images["bowl"])
    for name, image in images.items():
        image.save(OUT / f"{name}.png")
        print(name, image.size)


if __name__ == "__main__":
    main()
