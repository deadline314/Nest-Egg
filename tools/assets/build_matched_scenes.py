"""BG-150：把過場背景裡和地圖不一樣的東西，換成地圖上那一件。

來源在 assets_src/generated/matched_scenes/：
  harbor_back.webp、harbor_front.png  開場港邊（原本的屋瓦房已拿掉、天空補回）
  pawnshop_facade.png                 地圖上的當舖門面（遊戲裡同一格連拍取中間值，沒有雨、人與提示）
  hideout_clear.png                   阿勇的帳房，原本的辦公桌已抹掉
  clinic_clear.png                    夾層診所，原本的斜櫃檯、候診椅與牆上的假字已抹掉
  rooftop_clear.webp、rooftop_morning_clear.webp  屋頂的夜與清晨，原本的天線與水塔已抹掉
  factory_office_clear.webp           舊廠辦公室，保險櫃、桌椅、佈告欄已抹掉
  clearwater_clear.webp               樣品房，窗邊的木椅已抹掉
  clearwater_reception_clear.webp     樣品房接待處，牆邊的盆栽已抹掉
  white_curtains.png                  地圖上白窗簾的原圖
  revival_lounge_clear.webp           復原館，舊吧台凳子落在地上的部分已抹掉
擺設直接讀 art/environment/scene_props/ 的地圖貼圖，那邊換圖之後要重跑一次。

用法：python tools/assets/build_matched_scenes.py [harbor|hideout|clinic|rooftop|office|showroom|lounge|glass_wall ...]
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps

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


def save_glow(name: str, rules: list[dict], only: tuple[int, int, int, int] | None = None) -> None:
    """背景的自發光層（<背景>_glow.webp，舞台會自動疊上去）：畫換了要跟著重做，不然舊燈的光會浮在半空。only 只留這一框裡的光（白紙也很亮，但不會發光）。"""
    with Image.open(SCENES / f"{name}.webp") as painting:
        rgba = np.asarray(painting.convert("RGBA"), dtype=np.float32) / 255.0
    glow = glow_mask(rgba, rules)
    if glow is not None and only is not None:
        keep = np.zeros(glow.shape[:2], dtype=bool)
        keep[only[1]:only[3], only[0]:only[2]] = True
        glow = np.where(keep.reshape(keep.shape + (1,) * (glow.ndim - 2)), glow, 0)
    if glow is not None:
        Image.fromarray((glow * 255 + 0.5).astype(np.uint8)).save(SCENES / f"{name}_glow.webp", quality=90, method=6)


def shade(canvas: Image.Image, polygon: list[tuple[float, float]], blur: float, strength: float, color: tuple[int, int, int] = (0, 0, 0)) -> None:
    mask = Image.new("L", canvas.size, 0)
    ImageDraw.Draw(mask).polygon(polygon, fill=round(255 * strength))
    canvas.paste(Image.new("RGBA", canvas.size, (*color, 255)), (0, 0), mask.filter(ImageFilter.GaussianBlur(blur)))


LAMPS = [(624, 170, 0.42), (773, 290, 0.40)]  # 兩盞吊燈：燈泡中心 x、燈泡底 y、貼圖倍率


def pendant() -> np.ndarray:
    """地圖那排吊燈的第一盞，從燈頭裁起；房間裡只有燈光，燈罩壓暗、燈泡照原樣亮。"""
    lamp = prop_art("yong_hideout", "pendant_bulbs")[104:236, :146]
    rgb, rows = lamp[..., :3], np.arange(lamp.shape[0])[:, None, None]
    lit = np.where(rows > 100, np.clip((rgb.min(-1, keepdims=True) - 0.35) / 0.2, 0, 1), 0)
    grey = rgb.mean(-1, keepdims=True)
    shell = np.minimum(np.where(rows < 56, grey, rgb), 0.45) * np.array([0.62, 0.55, 0.46], dtype=np.float32)  # 燈頭上的彩色反光是街上的霓虹，屋裡沒有
    warm = rgb * np.array([1.0, 0.84, 0.62], dtype=np.float32)
    return np.concatenate([shell * (1 - lit) + warm * lit, lamp[..., 3:]], -1).astype(np.float32)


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
    lamp = pendant()
    for x, bottom, scale in LAMPS:
        paste(canvas, lamp, scale, round(x - 71 * scale), bottom)
    canvas.convert("RGB").save(SCENES / "yong_hideout.webp", quality=90, method=6)
    save_glow("yong_hideout", [BULB, {"hue": [95, 150], "smin": 0.6, "vmin": 0.6, "soft": 1.5, "boost": 0.8}])  # 吊燈與綠檯燈
    print("yong_hideout.webp", canvas.size)


# --- 診所：掛號窗口 -------------------------------------------------------------------------------
# 靠著正面的後牆；窗子往上推開（玻璃下緣的橫框移到招牌下），窗裡的人才不會被橫框切到臉。
BOOTH_SCALE, BOOTH_LEFT, BOOTH_BASE = 0.94, 716, 654
SASH = (70, 164, 442, 184)  # 橫框在貼圖裡的位置
SASH_OPEN = 119  # 推上去之後的上緣


CHAIRS_LEFT, CHAIRS_BASE = 10, 690  # 候診椅和窗口同一個縮放，擺在盆栽前面


def fluorescent(rgb: np.ndarray, gain: float) -> np.ndarray:
    """地圖上是暗的走廊，這裡是日光燈底下：去掉一半的藍，亮部提到和牆面同一階。"""
    return (rgb * 0.45 + rgb.mean(-1, keepdims=True) * 0.55) * np.array([1.12, 1.15, 1.14], dtype=np.float32) * gain


def clinic() -> None:
    booth = prop_art("clinic", "reception_window")
    x0, y0, x1, y1 = SASH
    bar, height = booth[y0:y1, x0:x1].copy(), y1 - y0
    booth[SASH_OPEN:y1, x0:x1] = booth[y1 + 3:y1 + 4, x0:x1]
    booth[SASH_OPEN:SASH_OPEN + height, x0:x1] = bar
    booth = np.concatenate([fluorescent(booth[..., :3], 1.0), booth[..., 3:]], -1)
    canvas = Image.open(SRC / "clinic_clear.png").convert("RGBA")
    right = BOOTH_LEFT + round(booth.shape[1] * BOOTH_SCALE)
    shade(canvas, [(BOOTH_LEFT - 34, 646), (BOOTH_LEFT - 10, 632), (right, 632), (right + 6, 660), (BOOTH_LEFT - 20, 660)], 3, 0.34, (92, 100, 108))
    paste(canvas, booth, BOOTH_SCALE, BOOTH_LEFT, BOOTH_BASE)
    chairs = prop_art("clinic", "waiting_chairs")
    rgb = chairs[..., :3]
    chairs = np.concatenate([fluorescent(rgb, 1.0) * 0.45 + rgb * 0.62, chairs[..., 3:]], -1)  # 椅背的藍留著，認得出是同一排
    left, right = CHAIRS_LEFT, CHAIRS_LEFT + round(chairs.shape[1] * BOOTH_SCALE)
    shade(canvas, [(left + 30, CHAIRS_BASE - 26), (right - 4, CHAIRS_BASE - 26), (right - 20, CHAIRS_BASE + 4), (left + 20, CHAIRS_BASE + 4)], 5, 0.36, (78, 88, 98))
    paste(canvas, chairs, BOOTH_SCALE, left, CHAIRS_BASE)
    canvas.convert("RGB").save(SCENES / "clinic.webp", quality=90, method=6)
    print("clinic.webp", canvas.size)


# --- 屋頂：樓梯間與水塔（夜、清晨同一張構圖） ----------------------------------------------------------
# 縮放照這一場的人（2.2 倍）：貼圖 422 寬＝世界 103.6。樓梯間蓋住原本那座水泥塔，曬衣繩改從它的牆上拉出來。
HUT_SCALE, HUT_RIGHT, HUT_BASE = 1.08, 432, 566
TANK_SCALE, TANK_LEFT, TANK_BASE = 0.7, 1322, 584
ROOF_LIGHT = {  # 染色、去色的比例、亮著的燈保留多少、燈光落在碎石上的顏色與濃度
    "rooftop": ((0.27, 0.42, 0.55), 0.25, 1.0, (255, 196, 96), 0.2),
    "rooftop_morning": ((0.66, 0.70, 0.74), 0.72, 0.55, (244, 226, 190), 0.16),
}


def rooftop() -> None:
    for name, (tint, fade, lamp, spill, amount) in ROOF_LIGHT.items():
        canvas = Image.open(SRC / f"{name}_clear.webp").convert("RGBA")
        for prop, scale, left, base in (("rusty_water_tank", TANK_SCALE, TANK_LEFT, TANK_BASE), ("stairwell_hut", HUT_SCALE, None, HUT_BASE)):
            art = prop_art("rooftop", prop)
            rgb = art[..., :3]
            lit = np.clip((rgb[..., 0] - rgb[..., 2] - 0.42) / 0.2, 0, 1) * np.clip((rgb[..., 1] - 0.5) / 0.2, 0, 1)  # 黃燈與門縫
            lit = lit[..., None] * lamp
            gray = rgb.mean(-1, keepdims=True)
            room = (rgb * (1 - fade) + gray * fade) * np.array(tint, dtype=np.float32)
            art = np.concatenate([room * (1 - lit) + rgb * lit, art[..., 3:]], -1)
            width = round(art.shape[1] * scale)
            left = HUT_RIGHT - width if left is None else left
            shade(canvas, [(left + 6, base - 8), (left + width - 6, base - 8), (left + width + 8, base + 8), (left - 4, base + 8)], 4, 0.5, (4, 10, 16))
            if prop == "stairwell_hut":  # 半開的門把光灑在門前的碎石上
                shade(canvas, [(left + 0.39 * width, base), (left + 0.69 * width, base), (left + 0.8 * width, 612), (left + 0.3 * width, 612)], 9, amount, spill)
            cut = max(0, round(-left / scale))  # 左邊超出畫面的部分
            paste(canvas, art[:, cut:], scale, max(0, left), base)
        canvas.convert("RGB").save(SCENES / f"{name}.webp", quality=90, method=6)
        print(f"{name}.webp", canvas.size)


# --- 舊廠辦公室：桌、椅、檔案櫃、佈告欄（演員 3.9 倍，貼圖 8 像素＝世界 1） -----------------------------
OFFICE_PROPS = (  # 擺設、縮放、左緣、底邊、離桌燈多近（1＝就在燈旁）
    ("bulletin_board", 0.8, 1246, 372, 0.25),
    ("filing_cabinet", 0.975, 196, 634, 0.35),
    ("desk_with_ledger", 0.975, 566, 664, 1.0),
    ("toppled_chair", 0.975, 962, 658, 0.45),
)


def office() -> None:
    canvas = Image.open(SRC / "factory_office_clear.webp").convert("RGBA")
    for prop, scale, left, base, near in OFFICE_PROPS:
        art = prop_art("factory_office", prop)
        art = art[: np.flatnonzero((art[..., 3] > 0.5).any(1))[-1] + 1]  # 佈告欄的貼圖下面留了一截空白
        rgb, gray = art[..., :3], art[..., :3].mean(-1, keepdims=True)
        lit = np.clip((gray - 0.86) / 0.1, 0, 1) * (prop == "desk_with_ledger")  # 燈罩裡亮著的那一塊
        room = (rgb * 0.8 + gray * 0.2) * np.array([1.0, 0.9, 0.7], dtype=np.float32) * (0.5 + 0.34 * near)
        art = np.concatenate([room * (1 - lit) + rgb * lit, art[..., 3:]], -1)
        right = left + round(art.shape[1] * scale)
        if prop != "bulletin_board":
            shade(canvas, [(left + 4, base - 10), (right - 4, base - 10), (right + 16, base + 5), (left - 6, base + 5)], 4, 0.5, (14, 12, 6))
        else:
            shade(canvas, box(left + 3, base - round(art.shape[0] * scale) + 6, right + 6, base + 7), 3, 0.45, (14, 12, 6))
        paste(canvas, art, scale, left, base)
    canvas.convert("RGB").save(SCENES / "factory_office.webp", quality=90, method=6)
    save_glow("factory_office", [{**BULB, "smin": 0.0}], (630, 404, 678, 444))  # 燈罩裡面
    print("factory_office.webp", canvas.size)


# --- 樣品房：窗邊的扶手椅與小圓桌（演員 2.4 倍） ---------------------------------------------------------
# 擺設是一張圖，左邊圓桌、右邊椅子；分開擺，圓桌退到兩個人中間的牆邊，凜走去坐下不會穿過它。
CHAIR_SCALE, CHAIR_SPLIT = 0.6, 83
CHAIR_LEFT, CHAIR_BASE = 1038, 612
TABLE_LEFT, TABLE_BASE = 878, 592


# 椅子後面那片窗簾的下襬：左緣、右邊接到窗框旁那一褶，兩端離地的高度。抹掉原本的椅子時補得太硬，邊緣一格一格的。
HEM_LEFT, HEM_RIGHT, HEM_TOP, HEM_BOTTOM = 1101, 1143, 584.0, 594.5


def curtain_hem(canvas: Image.Image) -> None:
    """重畫那段下襬：順著布褶微微起伏、柔邊，收一條淡淡的摺邊；窗簾左邊多出來的一小塊還給踢腳板。"""
    a = np.asarray(canvas.convert("RGB"), np.float32).copy()
    a[560:584, HEM_LEFT - 5:HEM_LEFT] = a[560:584, HEM_LEFT - 8:HEM_LEFT - 7]
    floor = a[570:602, HEM_LEFT - 8].copy()
    floor[:14] = floor[14]
    y = np.arange(570, 602, dtype=np.float32)
    a[584:602, HEM_LEFT - 5:HEM_LEFT] = floor[14:, None]
    for x in range(HEM_LEFT, HEM_RIGHT):
        t = (x - HEM_LEFT) / (HEM_RIGHT - HEM_LEFT)
        edge = HEM_TOP + (HEM_BOTTOM - HEM_TOP) * t + 1.1 * np.sin(t * 4.5 * np.pi)
        cloth = a[576, x] * (1.0 - 0.13 * np.clip(1.0 - np.abs(y - edge + 1.2), 0.0, 1.0))[:, None]
        cover = np.clip(edge - y + 0.5, 0.0, 1.0)[:, None]
        a[570:602, x] = cloth * cover + floor * (1.0 - cover)
    canvas.paste(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)))


BED_RAIL = (118, 297, 621, 644)  # 床側板靠床頭那一段（左、右、上、下）：原圖比右邊薄一截，中間錯開一階


def bed_rail(canvas: Image.Image) -> None:
    """把床側板接成一整條：左半段補到和右半段一樣厚，再抹掉中間那條接縫。"""
    x0, x1, y0, y1 = BED_RAIL
    canvas.paste(canvas.crop((x1 + 4, y0, x1 + 4 + x1 - x0, y1)).transpose(Image.Transpose.FLIP_LEFT_RIGHT), (x0, y0))
    top = y0 - 11  # 被子的下緣
    canvas.paste(canvas.crop((x1 - 30, top, x1 - 12, y1)), (x1 - 12, top))


def showroom() -> None:
    art = prop_art("clearwater", "window_chair")
    canvas = Image.open(SRC / "clearwater_clear.webp").convert("RGBA")
    curtain_hem(canvas)
    bed_rail(canvas)
    right = CHAIR_LEFT + round((art.shape[1] - CHAIR_SPLIT) * CHAIR_SCALE)
    shade(canvas, [(CHAIR_LEFT - 76, 592), (CHAIR_LEFT, 596), (right, 600), (right - 2, 612), (CHAIR_LEFT + 6, 613)], 3, 0.34, (150, 118, 88))
    shade(canvas, [(TABLE_LEFT - 40, 584), (TABLE_LEFT + 8, 582), (TABLE_LEFT + 46, 588), (TABLE_LEFT + 6, 592)], 2, 0.3, (150, 118, 88))
    for x0, x1, base in ((TABLE_LEFT + 4, TABLE_LEFT + 46, TABLE_BASE - 4), (CHAIR_LEFT + 12, CHAIR_LEFT + 34, CHAIR_BASE), (right - 24, right, CHAIR_BASE)):
        shade(canvas, box(x0, base - 5, x1, base + 2), 2, 0.42, (120, 92, 70))
    paste(canvas, art[:, :CHAIR_SPLIT], CHAIR_SCALE, TABLE_LEFT, TABLE_BASE)
    paste(canvas, art[:, CHAIR_SPLIT:], CHAIR_SCALE, CHAIR_LEFT, CHAIR_BASE)
    canvas.convert("RGB").save(SCENES / "clearwater.webp", quality=90, method=6)
    print("clearwater.webp", canvas.size)
    canvas = Image.open(SRC / "clearwater_reception_clear.webp").convert("RGBA")
    shade(canvas, box(1364, 630, 1452, 641), 3, 0.3, (150, 118, 88))
    plant = prop_art("clearwater", "tall_floor_plant")
    plant[..., :3] = plant[..., :3] * 0.82 + 0.17  # 這間很亮，暗葉子提亮一階
    paste(canvas, plant, 0.63, 1342, 638)
    canvas.convert("RGB").save(SCENES / "clearwater_reception.webp", quality=90, method=6)
    print("clearwater_reception.webp", canvas.size)


# --- 復原館：吧台（只換檯子與凳子，牆上的酒櫃與燈照過場） ------------------------------------------------
# 過場的檯子比地圖長：中間的鑲板重複兩段，再各放寬一點，讓第四張凳子落在凜坐的位置（舞台 x 247）。
# 檯面 y 178、凳面 y 203 和舊的一樣，坐著的人與檯面上的碗都不用動（tools/story/build_ch1_story.py 的 FURNITURE）。
BAR_PANEL = (275, 441)  # 貼圖裡重複一次剛好接得起來的一段（兩張凳子之間的空隙到下一個）
BAR_WIDEN = ((150, 34), (290, 34))  # 在這一欄（素木板）多插幾欄
BAR_LEFT, BAR_BASE, BAR_X, BAR_Y = 240, 582, 0.6476, 0.667
TILL = [(183, 111), (183, 94), (194, 93), (192, 73), (192, 60), (246, 60), (248, 73), (259, 73), (268, 111)]


def long_bar() -> np.ndarray:
    art = prop_art("revival_lounge", "bar_counter")
    keep = np.asarray(polygon_mask((art.shape[1], art.shape[0]), TILL)) | (np.arange(art.shape[0])[:, None] >= 109)
    art[..., 3] *= keep  # 檯面以上只留收銀機
    x0, x1 = BAR_PANEL
    columns = np.concatenate([np.arange(x1), np.arange(x0, x1), np.arange(x0, art.shape[1])])
    for at, extra in sorted(BAR_WIDEN, reverse=True):
        spot = int(np.flatnonzero(columns == at)[0])
        columns = np.concatenate([columns[:spot], np.full(extra, at), columns[spot:]])
    return art[:, columns]


def polygon_mask(size: tuple[int, int], polygon: list[tuple[float, float]]) -> np.ndarray:
    mask = Image.new("1", size, 0)
    ImageDraw.Draw(mask).polygon(polygon, fill=1)
    return np.asarray(mask)


def lounge() -> None:
    bar = long_bar()
    rows = np.arange(bar.shape[0], dtype=np.float32)[:, None, None]
    rgb = bar[..., :3]
    room = np.power(rgb, 0.8) * np.array([0.80, 0.52, 0.48], dtype=np.float32) * (1.0 - 0.25 * rows / rows[-1])  # 吊燈在上方，往地面變暗
    haze = np.clip((rows - 250) / 92, 0, 1) * 0.3  # 過場地面那層淡淡的霧
    room = room * (1 - haze) + np.array([0.27, 0.15, 0.13], dtype=np.float32) * haze
    bar = np.concatenate([room, bar[..., 3:]], -1)
    canvas = Image.open(SRC / "revival_lounge_clear.webp").convert("RGBA")
    art = Image.fromarray((np.clip(bar, 0, 1) * 255 + 0.5).astype(np.uint8))
    art = art.resize((round(art.width * BAR_X), round(art.height * BAR_Y)), Image.Resampling.LANCZOS)
    shade(canvas, box(BAR_LEFT + 16, 566, BAR_LEFT + art.width - 16, 588), 4, 0.5, (20, 8, 8))
    canvas.alpha_composite(art, (BAR_LEFT, BAR_BASE - art.height))
    canvas.convert("RGB").save(SCENES / "revival_lounge.webp", quality=90, method=6)
    print("revival_lounge.webp", canvas.size)


# --- 天穹候梯迴廊：會議室的玻璃牆（過場 → 地圖） -------------------------------------------------------
GLASS_WALL = (253, 166, 746, 662)  # 過場的畫裡兩格玻璃，含左右直框與下框
MAP_SHADE = 0.6  # 走廊本來就亮，凜的手電筒再照上去會整片死白，所以比過場暗一階


def glass_wall() -> None:
    """地圖的隔間直接用過場的畫：接著跑 place_drawn_props.py tianqiong_corridor__frosted_partition。"""
    panel = Image.open(SCENES / "tianqiong_corridor.webp").convert("RGBA").crop(GLASS_WALL)
    pen, (w, h) = ImageDraw.Draw(panel), panel.size
    for x in (0, w - 7):  # 裁斷的兩側補上和中間一樣的直框
        pen.rectangle((x, 0, x + 6, h), fill=(196, 208, 220, 255), outline=(112, 128, 146, 255))
    out = ROOT / "assets_src/generated/drawn_props/tianqiong_corridor__frosted_partition.png"
    panel.convert("RGB").point(lambda v: round(v * MAP_SHADE)).save(out)  # 整塊不透明
    print(out.name, panel.size)


# --- 樣品房：要去量的那扇窗（過場 → 地圖），和量完之後放下遮陽簾的樣子 --------------------------------------
BLIND = (66, 56, 1406, 872)  # 簾子在原圖裡的範圍，下緣停在硬幣上面
WINDOW, WINDOW_SHADE = (57, 50, 1417, 1178), 0.74  # 窗框裡到窗台面；外面是白天，比牆亮一階


def coin_window() -> None:
    """兩張都寫成單件：接著跑 place_drawn_props.py clearwater__sill_with_coin clearwater__late_window_shaded。"""
    window = Image.open(SRC / "window_with_coin.png").convert("RGB").crop((8, 0, 1464, 1856))  # 兩側各有幾格洋紅雜邊
    window = ImageOps.expand(window, (8, 0), (24, 22, 24))
    sky = Image.new("L", window.size, round(MAP_SHADE * 255))
    sky.paste(round(WINDOW_SHADE * 255), WINDOW)
    window = ImageChops.multiply(window, Image.merge("RGB", (sky,) * 3))
    shaded, (left, top, right, bottom) = window.copy(), BLIND
    pen = ImageDraw.Draw(shaded)
    for y in range(top, bottom - 40, 48):
        pen.rectangle((left, y, right, y + 47), fill=(133, 124, 109), outline=(36, 31, 27), width=3)
        pen.rectangle((left + 3, y + 32, right - 3, y + 44), fill=(112, 102, 88))
    pen.rectangle((left, bottom - 30, right, bottom), fill=(93, 83, 71), outline=(24, 20, 18), width=5)
    for x in (left + 190, right - 190):
        pen.rectangle((x - 5, top, x + 5, bottom - 30), fill=(79, 69, 58))
    pen.rectangle((left, top, right, bottom), outline=(24, 20, 18), width=5)
    for ident, picture in (("sill_with_coin", window), ("late_window_shaded", shaded)):
        picture.save(ROOT / f"assets_src/generated/drawn_props/clearwater__{ident}.png")
        print(ident, picture.size)


# --- 樣品房：掛在地圖上的白窗簾 --------------------------------------------------------------------------
CURTAIN_SHADE = (0.50, 0.70)  # 褶子的暗處、亮處：原圖八成是純白，手電筒一照整塊死白
CURTAIN_FOLDS = (0.17, 0.255, 0.335, 0.42, 0.505, 0.60, 0.685, 0.79, 0.88, 0.965)  # 每個吊環底下鼓一褶（占圖寬）
CURTAIN_ROD = 14  # 桿子與吊環到第幾列為止，照舊


def white_curtain() -> None:
    """照原圖壓暗，並從每個吊環往下補一道布褶；輪廓、綁帶、桿子不動。"""
    art = np.asarray(Image.open(SRC / "white_curtains.png").convert("RGBA"), np.float32).copy()
    high, wide = art.shape[:2]
    x = np.arange(wide, dtype=np.float32) / wide
    folds = np.array(CURTAIN_FOLDS)
    low, top = CURTAIN_SHADE
    for y in range(CURTAIN_ROD, high):
        down = (y - CURTAIN_ROD) / (high - CURTAIN_ROD)
        # 左半邊被綁帶收到旁邊，褶子跟著往綁帶靠；右半邊直直垂下，只微微歪。
        lean = folds + 0.012 * np.sin(folds * 40 + down * 3.0) - np.where(folds < 0.42, (folds - 0.2) * 0.8 * np.sin(min(down / 0.55, 1.0) * np.pi / 2), 0.0)
        place = np.interp(x, lean, np.arange(len(folds)))
        ridge = 0.5 + 0.5 * np.cos((place - np.round(place)) * 2 * np.pi)  # 1＝鼓出來，0＝凹進去
        soft = 0.55 + 0.45 * np.sin((place * 2.3 + 0.7) + down * 1.5) ** 2  # 每一褶深淺不同，不是一排一樣的條紋
        tone = low + (top - low) * (1.0 - soft * (1.0 - ridge))
        art[y, :, :3] *= tone[:, None] * np.array([1.0, 1.0, 1.02])
    art[:CURTAIN_ROD, :, :3] *= 0.8
    out = ROOT / "art/environment/scene_props/clearwater/clearwater__white_curtains.png"
    Image.fromarray(np.clip(art, 0, 255).astype(np.uint8)).save(out, optimize=True)
    print(out.name, (wide, high))


BUILDS = {"harbor": harbor, "hideout": hideout, "clinic": clinic, "rooftop": rooftop, "office": office,
          "showroom": showroom, "lounge": lounge, "glass_wall": glass_wall, "coin_window": coin_window, "white_curtain": white_curtain}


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
