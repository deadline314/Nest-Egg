"""宵夜麵攤過場的整張畫（BG-117）：從生圖流程的原圖補三件事，輸出 dawn_noodle_stall_set.webp。

0. 攤車車身的木板改成關卡裡那台的綠色（只換色相，筆觸不動），一看就是同一攤。
1. 阿梨的油紙傘補上兩塊補丁（復原館吧台旁那把傘的記號），一看就是同一把。
2. 板凳腳、攤車輪子、傘尖落地處畫接觸陰影（同一張畫裡的筆觸，不另外疊色塊）。
3. 過場用的桌子另存一份拿掉兩張塑膠凳的（_stage）：凳子由立繪裡的木凳負責，關卡裡的那張桌子照舊有凳子。
4. 下緣往下鏡射延長 60 列柏油路：麵攤的鏡頭（360, 262、1.3 倍）照到地面線以下 68 像素，原圖只到 70.5。
5. 霧裡的街（BG-117 複審）：地面線以上、攤子以外的地方加大局部對比，兩側樓影與電線桿讀得出來但還在霧裡。
6. 牆腳到路緣之間鋪一條濕的人行道：只蓋在霧色上（板凳、車輪照舊），暗一階並淡淡倒映上方。
7. 阿梨的傘掛在棚架的鉤子上：傘尖以下到地面的那段傘桿擦掉（復原館吧台旁那把也是掛著）。

座標都是原圖像素（1536×864）；地面線 y=700。
用法：python tools/assets/build_noodle_stall_set.py
"""
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/environment/scenes/dawn_noodle_stall_cart.webp"
OUT = ROOT / "art/environment/scenes/dawn_noodle_stall_set.webp"
GROUND_Y = 701
EXTEND_ROWS = 60
# (中心 x, 半寬)：矮凳四腳、高凳四腳、兩個大輪、小輪。
CONTACTS = ((572, 9), (633, 9), (656, 8), (712, 9), (800, 26), (870, 28), (935, 14))
# 補丁：中心、寬高、傾角（度）。
PATCHES = (((982, 500), (12, 16), -8.0), ((996, 584), (11, 13), 6.0))


CART_BODY = (722, 590, 975, 700)  # 車身木板（不含檯面、輪子、板凳）
CART_GREEN_HUE = 154 / 360  # 關卡攤車車身的中位色 (50, 105, 81)


def _green_cart(image: Image.Image) -> Image.Image:
    body = image.crop(CART_BODY).convert("HSV")
    h, sat, v = body.split()
    brown = [15 / 360 * 255 <= hh <= 50 / 360 * 255 and ss > 38 for hh, ss in zip(h.tobytes(), sat.tobytes())]
    h = Image.frombytes("L", body.size, bytes(int(CART_GREEN_HUE * 255) if b else hh for b, hh in zip(brown, h.tobytes())))
    sat = Image.frombytes("L", body.size, bytes(min(255, int(ss * 1.15)) if b else ss for b, ss in zip(brown, sat.tobytes())))
    out = image.copy()
    out.paste(Image.merge("HSV", (h, sat, v)).convert("RGB"), CART_BODY[:2])
    return out


def _contact_shadows(image: Image.Image) -> Image.Image:
    mask = Image.new("L", image.size, 0)
    draw = ImageDraw.Draw(mask)
    for x, half in CONTACTS:
        # 腳與輪子正下方一塊實的暗（複審：原本 ±3 列在遊戲畫面只剩一條細線）
        draw.ellipse((x - half - 6, GROUND_Y - 5, x + half + 6, GROUND_Y + 5), fill=215)
    mask = mask.filter(ImageFilter.GaussianBlur(2.0))
    dark = Image.new("RGB", image.size, (26, 29, 37))
    return Image.composite(dark, image, mask)


def _patches(image: Image.Image) -> Image.Image:
    layer = Image.new("RGBA", image.size, (0, 0, 0, 0))
    for (cx, cy), (w, h), angle in PATCHES:
        patch = Image.new("RGBA", (w + 4, h + 4), (0, 0, 0, 0))
        ImageDraw.Draw(patch).rectangle((2, 2, w + 1, h + 1), fill=(214, 194, 152, 215), outline=(150, 120, 86, 235))
        patch = patch.rotate(angle, resample=Image.BICUBIC, expand=True).filter(ImageFilter.GaussianBlur(0.5))
        layer.alpha_composite(patch, (cx - patch.width // 2, cy - patch.height // 2))
    out = image.convert("RGBA")
    out.alpha_composite(layer)
    return out.convert("RGB")


STALL_BOX = (548, 360, 1030, GROUND_Y)  # 攤子（車、凳、傘、燈籠）照原畫，不加對比
MIST_CONTRAST = 1.9
PAVEMENT_TOP = 668
UMBRELLA_SHAFT = (992, 656, 1022)  # 傘尖下方要擦掉的傘桿：左、上、右（逐列用左右兩側的底色內插）


def _misted_street(image: Image.Image) -> Image.Image:
    pixels = np.asarray(image).astype(np.float32)
    mist = np.asarray(image.filter(ImageFilter.GaussianBlur(40))).astype(np.float32)
    keep = Image.new("L", image.size, 0)
    ImageDraw.Draw(keep).rectangle(STALL_BOX, fill=255)
    weight = 1.0 - np.asarray(keep.filter(ImageFilter.GaussianBlur(10))) / 255.0
    weight[GROUND_Y - 4:] = 0.0
    boosted = mist + (pixels - mist) * MIST_CONTRAST
    out = pixels + (boosted - pixels) * weight[..., None]
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def _hung_umbrella(image: Image.Image) -> Image.Image:
    pixels = np.asarray(image).astype(np.float32).copy()
    left, top, right = UMBRELLA_SHAFT
    t = np.linspace(0.0, 1.0, right - left + 1)[:, None]
    for y in range(top, GROUND_Y + 6):
        pixels[y, left:right + 1] = pixels[y, left] * (1 - t) + pixels[y, right] * t
    return Image.fromarray(np.clip(pixels, 0, 255).astype(np.uint8))


def _wet_pavement(image: Image.Image) -> Image.Image:
    pixels = np.asarray(image).astype(np.float32).copy()
    band = pixels[PAVEMENT_TOP:GROUND_Y]
    rows = np.arange(PAVEMENT_TOP, GROUND_Y)
    depth = ((rows - PAVEMENT_TOP) / (GROUND_Y - PAVEMENT_TOP))[:, None, None]
    fog = (band.mean(axis=2) > 130) & (band.max(axis=2) - band.min(axis=2) < 45)
    mirror = pixels[2 * PAVEMENT_TOP - GROUND_Y:PAVEMENT_TOP][::-1]
    wet = (band * (0.80 - 0.18 * depth) + np.array([-4, -2, 4], np.float32)) * 0.82 + mirror * 0.18 * (0.85 - 0.18 * depth)
    blend = np.clip((rows - PAVEMENT_TOP) / 6.0, 0, 1)[:, None, None] * fog[..., None]
    pixels[PAVEMENT_TOP:GROUND_Y] = band * (1 - blend) + wet * blend
    return Image.fromarray(np.clip(pixels, 0, 255).astype(np.uint8))


PROPS = ROOT / "art/environment/scene_props/dawn_noodle_stall"
TABLES = ("dawn_noodle_stall__noodle_bowls_table", "dawn_noodle_stall__noodle_table_empty")
# 桌子貼圖（1370×1150）裡兩張塑膠凳的範圍整塊擦掉，只留桌子兩隻斜前腳（FEET：折線、半寬）。
# 右凳是紅的、桌腳是藍黑色：腳的帶子裡偏紅（紅多過藍）的是凳子的碎邊，也擦掉。
STOOLS = ((0, 512, 392, 1150), (1000, 540, 1370, 1150))
FEET = ((((405, 1025), (293, 1128)), 16), (((950, 950), (962, 1000), (1140, 1128)), 16))


def _table_alpha(color: Image.Image) -> Image.Image:
    """擦掉兩張凳子後的不透明度。"""
    clear = Image.new("L", color.size, 0)
    draw = ImageDraw.Draw(clear)
    for box in STOOLS:
        draw.rectangle(box, fill=255)
    keep = Image.new("L", color.size, 0)
    for points, half in FEET:
        ImageDraw.Draw(keep).line(points, fill=255, width=half * 2, joint="curve")
    red = bytes(255 if r > b + 10 else 0 for r, b in zip(color.getchannel("R").tobytes(), color.getchannel("B").tobytes()))
    keep.paste(0, mask=Image.frombytes("L", color.size, red))
    clear.paste(0, mask=keep)
    alpha = color.getchannel("A")
    alpha.paste(0, mask=clear)
    return alpha


def _stage_tables() -> None:
    for name in TABLES:
        color = Image.open(PROPS / f"{name}.png").convert("RGBA")
        alpha = _table_alpha(color)
        for suffix in ("", "_n"):
            image = Image.open(PROPS / f"{name}{suffix}.png").convert("RGBA")
            image.putalpha(Image.composite(image.getchannel("A"), alpha, alpha))
            image.save(PROPS / f"{name}_stage{suffix}.png", optimize=True)


def main() -> int:
    if not SOURCE.is_file():
        print(f"找不到原圖：{SOURCE}（先跑 qwen_scenes.py --only dawn_noodle_stall_cart）", file=sys.stderr)
        return 1
    image = _hung_umbrella(_misted_street(_green_cart(Image.open(SOURCE).convert("RGB"))))
    image = _patches(_contact_shadows(_wet_pavement(image)))
    tail = image.crop((0, image.height - EXTEND_ROWS, image.width, image.height)).transpose(Image.FLIP_TOP_BOTTOM)
    tall = Image.new("RGB", (image.width, image.height + EXTEND_ROWS))
    tall.paste(image, (0, 0))
    tall.paste(tail, (0, image.height))
    tall.save(OUT, quality=92, method=6)
    _stage_tables()
    print(f"{OUT.relative_to(ROOT)} {tall.size[0]}x{tall.size[1]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
