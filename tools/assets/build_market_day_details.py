"""BG-115 複審：市集兩張畫（看證／代收處共用的街景、租攤窗口）往關卡的藍綠雨天靠，補燈籠、晾衣，輸出 *_set.webp。

0. 色調：整張乘上關卡市集的藍綠偏色（關卡牆面 (66,74,73)，畫裡 (71,73,75)），紅與綠的帆布棚一起偏過去。
1. 燈籠：畫裡原本的紅燈籠改成關卡那種暗紅（降亮度與彩度，筆觸不動）。
2. 街景加一串小燈籠：掛在右棟二樓雨遮前緣（鏡頭拍得到），燈籠從同一張畫切下來縮小。
3. 街景加一組晾衣：同一張畫左上窗下那串衣服（只取布料），移到鏡頭拍得到的左棟牆上，遠離中間的焦點。
4. 租攤窗口：左邊攤子的帆布棚下掛三盞小燈籠（窗口在中間，燈籠在左邊安靜的地方）。
座標都是原畫像素（1536×864）。
用法：python tools/assets/build_market_day_details.py
"""
from __future__ import annotations

import colorsys
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
SCENES = ROOT / "art/environment/scenes"
STREET, WINDOW = "market_day_rain", "market_rent_window"
TONE = np.array([0.925, 1.0, 0.99], np.float32)
LANTERN_DARK = (0.5, 0.9)       # 亮度、彩度倍數
LANTERNS = ((57, 416), (125, 415), (221, 409), (311, 395), (1359, 416), (1444, 416))  # 畫裡燈籠的左上角（量自紅色色塊）
LANTERN_SIZE = (27, 25)
STRING_STREET = ((986, 410), (1236, 412), (1010, 1068, 1126, 1184), 0.8)   # 線的兩端、燈籠的 x、縮放
STRING_WINDOW = ((150, 470), (372, 472), (190, 260, 330), 0.8)
LAUNDRY_SRC = (240, 282, 360, 332)  # 原畫晾衣（含後面的鐵窗與牆，只取布料）
# 鏡頭只拍到原圖第 400 列以下：晾衣改掛在巷口橫樑下的一條線上，冷氣外機掛在鐵捲門左邊的牆上，都在畫面裡、離人物遠一點
LAUNDRY_LINE = ((424, 466), (598, 468))   # 巷口橫樑下、兩邊牆之間
LAUNDRY_AT = (446, 456)   # 布的上緣（原圖第 8 列 × 1.25）落在線上
LAUNDRY_SCALE = 1.25
AC_SRC = (514, 294, 585, 352)   # 原畫二樓的冷氣外機（含腳架）
AC_AT = (610, 412)
AC_SCALE = 0.75


def _red_mask(a: np.ndarray) -> np.ndarray:
    return (a[..., 0] > a[..., 1] + 50) & (a[..., 0] > 110) & (a[..., 2] < a[..., 0] - 40)


def _darken_lanterns(img: Image.Image) -> Image.Image:
    a = np.asarray(img).astype(np.float32) / 255.0
    m = _red_mask(np.asarray(img).astype(int))
    hsv = np.asarray(img.convert("HSV")).astype(np.float32)
    hsv[..., 2] = np.where(m, hsv[..., 2] * LANTERN_DARK[0], hsv[..., 2])
    hsv[..., 1] = np.where(m, hsv[..., 1] * LANTERN_DARK[1], hsv[..., 1])
    return Image.fromarray(hsv.astype(np.uint8), "HSV").convert("RGB")


def _lantern(street: Image.Image, scale: float) -> Image.Image:
    x, y = LANTERNS[1]
    box = (x - 2, y - 5, x + LANTERN_SIZE[0] + 2, y + LANTERN_SIZE[1] + 6)  # 含上面的蓋與下面的穗
    crop = street.crop(box)
    a = np.asarray(crop).astype(int)
    body = _red_mask(a)
    cols = np.nonzero(body.any(axis=0))[0]
    rows = np.nonzero(body.any(axis=1))[0]
    cx = (cols.min() + cols.max()) / 2
    xx = np.arange(a.shape[1])[None, :]
    yy = np.arange(a.shape[0])[:, None]
    dark = a.max(axis=2) < 80
    cap = dark & (abs(xx - cx) <= 5) & (yy >= rows.min() - 3) & (yy < rows.min() + 2)      # 上蓋
    tassel = dark & (abs(xx - cx) <= 1.5) & (yy > rows.max()) & (yy <= rows.max() + 5)   # 下面的穗
    keep = body | cap | tassel
    alpha = Image.fromarray((keep * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(0.6))
    out = _darken_lanterns(crop).convert("RGBA")
    out.putalpha(alpha)
    w, h = out.size
    return out.resize((max(1, round(w * scale)), max(1, round(h * scale))), Image.LANCZOS)


def _string(img: Image.Image, lantern: Image.Image, spec) -> Image.Image:
    (x0, y0), (x1, y1), xs, _ = spec
    out = img.convert("RGBA")
    draw = ImageDraw.Draw(out)
    sag = 7
    pts = [(x0 + (x1 - x0) * t / 20, y0 + (y1 - y0) * t / 20 + sag * 4 * (t / 20) * (1 - t / 20)) for t in range(21)]
    draw.line(pts, fill=(38, 40, 42, 230), width=1)
    for x in xs:
        t = (x - x0) / (x1 - x0)
        wy = y0 + (y1 - y0) * t + sag * 4 * t * (1 - t)
        out.alpha_composite(lantern, (round(x - lantern.width / 2), round(wy)))
    return out.convert("RGB")


def _laundry(img: Image.Image, src: Image.Image) -> Image.Image:
    crop = src.crop(LAUNDRY_SRC)
    a = np.asarray(crop).astype(int)
    rows = np.arange(a.shape[0])[:, None]
    white = (a.min(axis=2) > 140) & (rows > 8)            # 毛巾
    blue = (a[..., 2] > a[..., 0] + 22) & (a[..., 2] > 100) & (rows > 8)  # 襯衫
    cloth = (a[..., 0] > a[..., 2] + 15) & (a[..., 0] > 75) & (rows > 14)  # 紅褐色的布
    keep = white | blue | cloth
    alpha = Image.fromarray((keep * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6))
    piece = crop.convert("RGBA")
    piece.putalpha(alpha)
    piece = piece.resize((round(piece.width * LAUNDRY_SCALE), round(piece.height * LAUNDRY_SCALE)), Image.LANCZOS)
    out = img.convert("RGBA")
    ImageDraw.Draw(out).line(LAUNDRY_LINE, fill=(44, 46, 48, 235), width=1)
    out.alpha_composite(piece, LAUNDRY_AT)
    return out.convert("RGB")


def _ac_unit(img: Image.Image, src: Image.Image) -> Image.Image:
    unit = src.crop(AC_SRC)
    unit = unit.resize((round(unit.width * AC_SCALE), round(unit.height * AC_SCALE)), Image.LANCZOS)
    out = img.convert("RGBA")
    shade = Image.new("RGBA", out.size, (0, 0, 0, 0))
    x, y = AC_AT
    ImageDraw.Draw(shade).rectangle((x + 2, y + 3, x + unit.width + 2, y + unit.height + 4), fill=(20, 22, 24, 110))
    out.alpha_composite(shade.filter(ImageFilter.GaussianBlur(2.5)))
    out.paste(unit, AC_AT)
    return out.convert("RGB")


def _tone(img: Image.Image) -> Image.Image:
    a = np.asarray(img).astype(np.float32) * TONE
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def build(out_dir: Path = SCENES) -> None:
    street_src = Image.open(SCENES / f"{STREET}.webp").convert("RGB")
    lantern = _lantern(street_src, STRING_STREET[3])
    street = _ac_unit(_laundry(_darken_lanterns(street_src), street_src), street_src)
    street = _tone(_string(street, lantern, STRING_STREET))
    street.save(out_dir / f"{STREET}_set.webp", quality=90, method=6)
    window = Image.open(SCENES / f"{WINDOW}.webp").convert("RGB")
    window = _tone(_string(_darken_lanterns(window), _lantern(street_src, STRING_WINDOW[3]), STRING_WINDOW))
    window.save(out_dir / f"{WINDOW}_set.webp", quality=90, method=6)


if __name__ == "__main__":
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else SCENES
    build(out)
    print("wrote", out / f"{STREET}_set.webp", out / f"{WINDOW}_set.webp")
