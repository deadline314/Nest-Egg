"""BG-150：把過場背景裡和地圖不一樣的東西，換成地圖上那一件。

來源在 assets_src/generated/matched_scenes/：
  harbor_back.webp、harbor_front.png  開場港邊（原本的屋瓦房已拿掉、天空補回）
  pawnshop_facade.png                 地圖上的當舖門面（遊戲裡同一格連拍取中間值，沒有雨、人與提示）
  hideout_clear.png                   阿勇的帳房，原本的辦公桌已抹掉
  clinic_clear.png                    夾層診所，原本的斜櫃檯與牆上的假字已抹掉
擺設直接讀 art/environment/scene_props/ 的地圖貼圖，那邊換圖之後要重跑一次。

用法：python tools/assets/build_matched_scenes.py [harbor|hideout|clinic ...]
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from qwen_matte import glow_mask

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets_src/generated/matched_scenes"
SCENES = ROOT / "art/environment/scenes"
SIZE = (1536, 864)
BULB = {"hue": [15, 60], "smin": 0.25, "vmin": 0.88, "soft": 2.0}  # 和 qwen_scenes.json 的 bulb 同一條規則


def soft_mask(size: tuple[int, int], polygon: list[tuple[float, float]], blur: float) -> np.ndarray:
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).polygon(polygon, fill=255)
    return np.asarray(mask.filter(ImageFilter.GaussianBlur(blur)), dtype=np.float32)[..., None] / 255.0


def box(x0: float, y0: float, x1: float, y1: float) -> list[tuple[float, float]]:
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


# --- 開場：當舖門面 ---------------------------------------------------------------------------------
FACADE_X, FACADE_GROUND, FACADE_SCALE = 610, 655, 0.42  # 門面左緣與地面線在畫裡的位置；鏡頭只拍到 x 1280
NIGHT = np.array([0.74, 0.70, 0.98], dtype=np.float32)  # 牆面壓進開場的紫夜色
AMBER = np.array([1.0, 0.70, 0.30], dtype=np.float32)


def night_facade() -> Image.Image:
    """門面：牆壓成夜色，本來就亮著的招牌、燈與店窗保留；門上小窗與門縫透出店裡的暖光。"""
    source = Image.open(SRC / "pawnshop_facade.png").convert("RGBA")
    size, rgba = source.size, np.asarray(source, dtype=np.float32) / 255.0
    rgb, alpha = rgba[..., :3], rgba[..., 3:]
    peak, low = rgb.max(-1, keepdims=True), rgb.min(-1, keepdims=True)
    lit = np.clip((peak - 0.55) / 0.3, 0, 1) * np.clip((peak - low) / 0.25, 0, 1)  # 有顏色的亮處＝招牌與門燈
    lit = np.maximum(lit, np.clip((low - 0.6) / 0.2, 0, 1))  # 接近白的＝路燈
    out = rgb * NIGHT * (1 - lit) + rgb * lit
    shop = soft_mask(size, SHOP_WINDOW, 3)
    out = out * (1 - shop) + np.clip(rgb * np.array([1.75, 1.18, 0.62], dtype=np.float32), 0, 1) * shop
    pane = soft_mask(size, DOOR_PANE, 1.2)
    rows = (np.arange(size[1], dtype=np.float32) - DOOR_PANE[0][1]) / (DOOR_PANE[2][1] - DOOR_PANE[0][1])
    fade = np.clip(1.02 - 0.42 * rows, 0.6, 1.02)[:, None, None]  # 上緣亮、往下暗，像店裡的吊燈
    out = out * (1 - pane) + (AMBER * np.array([0.92, 0.86, 0.72], dtype=np.float32) * fade * (0.55 + 2.6 * peak)) * pane
    for polygon, blur, strength in ((DOOR_GAP, 1.0, 0.95), (DOOR_GAP, 9.0, 0.5), (DOOR_SILL, 1.0, 0.8), (DOOR_SILL, 9.0, 0.5), (DOOR_PANE, 14.0, 0.22)):
        out = 1 - (1 - out) * (1 - AMBER * soft_mask(size, polygon, blur) * strength)
    result = np.concatenate([np.clip(out, 0, 1), alpha], -1)
    return Image.fromarray((result * 255 + 0.5).astype(np.uint8))


# 門面原圖的像素座標（pawnshop_facade.png）
SHOP_WINDOW = [(74, 836), (534, 836), (566, 870), (566, 1078), (534, 1108), (74, 1108), (42, 1078), (42, 870)]
DOOR_PANE = box(884, 846, 950, 912)
DOOR_GAP = box(1021, 790, 1026, 1250)
DOOR_SILL = box(819, 1246, 1020, 1251)


def corner_post(canvas: Image.Image, top: int) -> None:
    """牆的外角：一根收邊鐵條，加上往外的一點厚度，不然牆像一張剪下來的紙。"""
    draw, x = ImageDraw.Draw(canvas), FACADE_X
    for x0, x1, color in ((-9, -8, (12, 11, 20)), (-7, -1, (26, 24, 44)), (0, 2, (74, 72, 112)), (3, 11, (44, 46, 66)), (12, 13, (12, 12, 20))):
        draw.rectangle((x + x0, top, x + x1, FACADE_GROUND - 1), fill=(*color, 255))
    for y in range(top + 84, FACADE_GROUND - 40, 148):  # 每一段鐵條的接縫
        draw.rectangle((x, y, x + 11, y + 1), fill=(14, 14, 24, 255))


def harbor() -> None:
    facade = night_facade()
    facade = facade.resize((round(facade.width * FACADE_SCALE), round(facade.height * FACADE_SCALE)), Image.Resampling.LANCZOS)
    at = (FACADE_X, FACADE_GROUND - facade.height)
    for name, out in (("harbor_back.webp", "prologue_harbor_rain.webp"), ("harbor_front.png", "prologue_harbor_rain_front.png")):
        with Image.open(SRC / name) as image:
            canvas = image.convert("RGBA")
        canvas.alpha_composite(facade.crop((0, max(0, -at[1]), min(facade.width, SIZE[0] - at[0]), facade.height)), (at[0], max(0, at[1])))
        corner_post(canvas, max(0, at[1]))
        if out.endswith(".webp"):
            canvas.convert("RGB").save(SCENES / out, quality=90, method=6)
            save_glow(Path(out).stem, [BULB])
        else:
            canvas.save(SCENES / out)
        print(out, canvas.size)


# --- 帳房：阿勇的大桌 -------------------------------------------------------------------------------
# 桌子正面 x 218～380、桌面 y 237、桌腳 y 284（舞台座標 = 畫 ÷ 2 − (64, 36)），見 tools/story/ch2_stages.py。
DESK_SCALE, DESK_LEFT, DESK_BASE = 0.8, 564, 640


def prop_art(scene: str, name: str) -> np.ndarray:
    with Image.open(ROOT / "art/environment/scene_props" / scene / f"{scene}__{name}.png") as image:
        return np.asarray(image.convert("RGBA"), dtype=np.float32) / 255.0


def paste(canvas: Image.Image, rgba: np.ndarray, scale: float, left: int, base: int) -> tuple[int, int, int, int]:
    art = Image.fromarray((np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8))
    art = art.resize((round(art.width * scale), round(art.height * scale)), Image.Resampling.LANCZOS)
    canvas.alpha_composite(art, (left, base - art.height))
    return left, base - art.height, left + art.width, base


def save_glow(name: str, rules: list[dict]) -> None:
    """背景的自發光層（<背景>_glow.webp，舞台會自動疊上去）：畫換了要跟著重做，不然舊燈的光會浮在半空。"""
    with Image.open(SCENES / f"{name}.webp") as painting:
        rgba = np.asarray(painting.convert("RGBA"), dtype=np.float32) / 255.0
    glow = glow_mask(rgba, rules)
    if glow is not None:
        Image.fromarray((glow * 255 + 0.5).astype(np.uint8)).save(SCENES / f"{name}_glow.webp", quality=90, method=6)


def shade(canvas: Image.Image, polygon: list[tuple[float, float]], blur: float, strength: float, color: tuple[int, int, int] = (0, 0, 0)) -> None:
    mask = Image.new("L", canvas.size, 0)
    ImageDraw.Draw(mask).polygon(polygon, fill=round(255 * strength))
    canvas.paste(Image.new("RGBA", canvas.size, (*color, 255)), (0, 0), mask.filter(ImageFilter.GaussianBlur(blur)))


def hideout() -> None:
    desk = prop_art("yong_hideout", "banker_desk")
    rgb = desk[..., :3]
    lamp = np.clip((rgb[..., 1] - rgb[..., 0] * 1.15 - 0.12) / 0.15, 0, 1)[..., None]  # 綠燈罩本來就亮著
    down = np.linspace(1.0, 0.72, desk.shape[0], dtype=np.float32)[:, None, None]  # 吊燈在上方，越靠地面越暗
    room = rgb * np.array([0.86, 0.60, 0.48], dtype=np.float32) * down
    desk = np.concatenate([room * (1 - lamp) + rgb * np.array([0.7, 0.86, 0.7], dtype=np.float32) * lamp, desk[..., 3:]], -1)
    canvas = Image.open(SRC / "hideout_clear.png").convert("RGBA")
    right = DESK_LEFT + round(desk.shape[1] * DESK_SCALE)
    shade(canvas, [(DESK_LEFT - 96, 646), (DESK_LEFT - 66, 626), (right, 626), (right + 4, 646)], 2, 0.5, (24, 8, 8))
    shade(canvas, [(DESK_LEFT + 2, 636), (right - 2, 636), (right + 2, 645), (DESK_LEFT - 2, 645)], 3, 0.6, (12, 4, 4))
    paste(canvas, desk, DESK_SCALE, DESK_LEFT, DESK_BASE)
    canvas.convert("RGB").save(SCENES / "yong_hideout.webp", quality=90, method=6)
    save_glow("yong_hideout", [BULB, {"hue": [95, 150], "smin": 0.6, "vmin": 0.6, "soft": 1.5, "boost": 0.8}])  # 吊燈與綠檯燈
    print("yong_hideout.webp", canvas.size)


# --- 診所：掛號窗口 -------------------------------------------------------------------------------
# 靠著正面的後牆；窗子往上推開（玻璃下緣的橫框移到招牌下），窗裡的人才不會被橫框切到臉。
BOOTH_SCALE, BOOTH_LEFT, BOOTH_BASE = 0.94, 716, 654
SASH = (70, 164, 442, 184)  # 橫框在貼圖裡的位置
SASH_OPEN = 119  # 推上去之後的上緣


def clinic() -> None:
    booth = prop_art("clinic", "reception_window")
    x0, y0, x1, y1 = SASH
    bar, height = booth[y0:y1, x0:x1].copy(), y1 - y0
    booth[SASH_OPEN:y1, x0:x1] = booth[y1 + 3:y1 + 4, x0:x1]
    booth[SASH_OPEN:SASH_OPEN + height, x0:x1] = bar
    rgb = booth[..., :3]
    gray = rgb.mean(-1, keepdims=True)
    # 地圖上是暗的走廊，這裡是日光燈底下：去掉一半的藍，亮部提到和牆面同一階。
    lit = (rgb * 0.45 + gray * 0.55) * np.array([1.12, 1.15, 1.14], dtype=np.float32)
    booth = np.concatenate([lit, booth[..., 3:]], -1)
    canvas = Image.open(SRC / "clinic_clear.png").convert("RGBA")
    right = BOOTH_LEFT + round(booth.shape[1] * BOOTH_SCALE)
    shade(canvas, [(BOOTH_LEFT - 34, 646), (BOOTH_LEFT - 10, 632), (right, 632), (right + 6, 660), (BOOTH_LEFT - 20, 660)], 3, 0.34, (92, 100, 108))
    paste(canvas, booth, BOOTH_SCALE, BOOTH_LEFT, BOOTH_BASE)
    canvas.convert("RGB").save(SCENES / "clinic.webp", quality=90, method=6)
    print("clinic.webp", canvas.size)


BUILDS = {"harbor": harbor, "hideout": hideout, "clinic": clinic}


def main() -> int:
    names = sys.argv[1:] or list(BUILDS)
    unknown = [name for name in names if name not in BUILDS]
    if unknown:
        print(f"build_matched_scenes：沒有 {unknown}，可用 {list(BUILDS)}", file=sys.stderr)
        return 1
    for name in names:
        BUILDS[name]()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
