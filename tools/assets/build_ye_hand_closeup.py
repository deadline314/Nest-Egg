"""葉的手背特寫（BG-122）：在畫好的手（qwen 管線 ch3_ye_hand_closeup）上寫劇本裡那一行字。

字不交給生圖模型（中文字常寫錯），用字型排好再做成原子筆寫在皮膚上的樣子：
沿手背的弧度彎、跟著手背的斜度轉、筆壓有輕重、墨色有褪的地方，只留在皮膚上。
底下再壓一行洗得差不多的舊字，是前幾天寫過又洗掉的痕跡（葉每天補寫）。

用法：python tools/assets/build_ye_hand_closeup.py [--font=C:/Windows/Fonts/kaiu.ttf]
"""
import argparse
import colorsys
import pathlib

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/environment/scenes/ch3_ye_hand_closeup.webp"
OUT = ROOT / "art/environment/scenes/ch3_ye_hand_written.webp"
TEXT = "他叫阿翰。你愛他。"  # 和 tools/story/ch3_source.py 的旁白一致
FONT = "C:/Windows/Fonts/kaiu.ttf"  # 標楷體：筆畫有起收，比黑體像手寫；只用來畫成圖，不隨遊戲發佈
CENTRE = (726, 396)  # 原圖像素：手背靠手腕那一半，最平的地方
ANGLE = -7.0  # 手背往指尖微微向下斜（度，PIL 逆時針為正）
GLYPH = 36  # 字高（原圖像素）
BULGE = 7.0  # 手背隆起：字行兩端比中間低多少像素
INK = (34, 40, 62)  # 藍黑色原子筆
SEED = 7


def _skin_mask(image: np.ndarray) -> np.ndarray:
    h, s, v = np.vectorize(colorsys.rgb_to_hsv, otypes=[float, float, float])(*(image[..., i] / 255.0 for i in range(3)))
    skin = (h > 0.03) & (h < 0.12) & (s > 0.12) & (s < 0.5) & (v > 0.45)
    # 先閉合（皮膚上的線稿、皺褶也寫得上去），再往內縮，字不會寫到手的外框外面
    mask = Image.fromarray((skin * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.MinFilter(9))
    return np.asarray(mask.filter(ImageFilter.MinFilter(11)).filter(ImageFilter.GaussianBlur(3))).astype(float) / 255.0


def _line(font: ImageFont.FreeTypeFont, rng: np.random.Generator, pressure: tuple[float, float]) -> Image.Image:
    """一行字，每個字有一點歪、一點高低、筆壓不同（alpha 0～255）。"""
    pad = GLYPH
    width = int(len(TEXT) * GLYPH * 1.02 + pad * 2)
    canvas = Image.new("L", (width, GLYPH * 3), 0)
    x = pad
    for char in TEXT:
        big = Image.new("L", (GLYPH * 4, GLYPH * 4), 0)  # 兩倍大排字再縮小，邊緣比較柔
        ImageDraw.Draw(big).text((GLYPH, GLYPH // 2), char, font=font, fill=int(255 * rng.uniform(*pressure)))
        k = rng.uniform(0.9, 1.08) / 2
        glyph = big.resize((int(big.width * k), int(big.height * k)), Image.LANCZOS).rotate(rng.uniform(-5, 5), resample=Image.BICUBIC)
        dy = int(rng.uniform(-3, 3) + (GLYPH - glyph.height / 2) * 0.5)
        stop = char in "。"
        canvas.paste(glyph, (int(x - GLYPH // 2 - (GLYPH * 0.28 if stop else 0)), GLYPH // 2 + dy), glyph)
        x += GLYPH * (0.5 if stop else 0.96) * rng.uniform(0.94, 1.04)
    return canvas.crop((0, 0, int(x + pad), canvas.height))


def _bend(line: Image.Image) -> np.ndarray:
    """沿手背的弧度彎：中間高、兩端低，兩端稍微被擠窄（看到的是斜過去的面）。"""
    src = np.asarray(line).astype(float)
    h, w = src.shape
    cx = w / 2
    out = np.zeros_like(src)
    xs = np.arange(w)
    u = (xs - cx) / cx  # -1..1
    sx = cx + np.sign(u) * cx * np.abs(u) ** 1.12  # 兩端擠窄
    dy = BULGE * u ** 2
    for col in range(w):
        x0 = int(round(sx[col]))
        if 0 <= x0 < w:
            shift = int(round(dy[col]))
            out[max(0, shift):, col] = src[:h - max(0, shift), x0]
    return out


def _ink(alpha: np.ndarray, rng: np.random.Generator, fade: float) -> np.ndarray:
    """墨色有褪的地方：低頻的濃淡加一點斷筆。"""
    h, w = alpha.shape
    low = Image.fromarray((rng.random((max(2, h // 18), max(2, w // 18))) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    patchy = np.asarray(low).astype(float) / 255.0
    grain = np.asarray(Image.fromarray((rng.random((h, w)) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))).astype(float) / 255.0
    keep = np.clip(0.68 + 0.45 * patchy, 0, 1) * np.clip(0.85 + 0.3 * grain, 0, 1)
    return alpha / 255.0 * keep * fade


def _place(layer: np.ndarray, size: tuple[int, int], centre: tuple[float, float]) -> np.ndarray:
    img = Image.fromarray((np.clip(layer, 0, 1) * 255).astype(np.uint8)).rotate(ANGLE, resample=Image.BICUBIC, expand=True)
    full = Image.new("L", size, 0)
    full.paste(img, (int(centre[0] - img.width / 2), int(centre[1] - img.height / 2)))
    return np.asarray(full.filter(ImageFilter.GaussianBlur(0.7))).astype(float) / 255.0


def build(font_path: str) -> pathlib.Path:
    base = np.asarray(Image.open(SOURCE).convert("RGB")).astype(float)
    size = (base.shape[1], base.shape[0])
    rng = np.random.default_rng(SEED)
    font = ImageFont.truetype(font_path, GLYPH * 2)
    fresh = _place(_ink(_bend(_line(font, rng, (0.85, 1.0))), rng, 1.0), size, CENTRE)
    # 前幾天寫過又洗掉的：同一行字往下錯開半行、糊開、只剩一點灰
    old = _place(_ink(_bend(_line(font, rng, (0.5, 0.8))), rng, 0.22), size, (CENTRE[0] + 14, CENTRE[1] + GLYPH * 0.85))
    old = np.asarray(Image.fromarray((old * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2.2))).astype(float) / 255.0
    skin = _skin_mask(base)
    ink = np.array(INK, float)
    out = base.copy()
    for amount in (old * skin, fresh * skin):
        out = out * (1 - amount[..., None]) + (out * ink / 255.0 * 0.35 + ink * 0.65) * amount[..., None]
    Image.fromarray(out.round().clip(0, 255).astype(np.uint8)).save(OUT, "WEBP", quality=92, method=6)
    return OUT


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--font", default=FONT)
    print(build(ap.parse_args().font))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
