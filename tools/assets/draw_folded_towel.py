#!/usr/bin/env python3
"""ST-19 當舖櫃臺的乾毛巾：畫一條摺好的毛巾（正面看，三層摺邊，兩端圓角，近兩端各一道細條紋）。

現有素材裡沒有能乾淨裁下的毛巾（船上的毯子被保溫瓶、外套與長凳蓋住），所以用和其他擺設相同的畫法自己畫：
深色描邊、兩階明暗、上緣受光，加一點毛圈布的顆粒。輸出是候選原圖，由 tools/assets/story_staging_art.py
照 assets_src/pipeline/story_staging_art.json 收進遊戲（補法線、對齊偶數邊）。

另外兩張是同一條毛巾拿起來以後的樣子（NE-501）：抖開垂著（擦頭髮時蓋在後腦，不擋臉）、用過隨手放下的一團。
三張的握點都在 GRIP，換圖時手不會離開布。

用法：python3 tools/assets/draw_folded_towel.py [輸出資料夾]
同一個種子每次畫出一樣的圖（雜湊登記在清單裡）。
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUT = ROOT / "assets_src/candidates/st19_towel"
WIDTH, HEIGHT = 480, 132
MARGIN = 6
SEED = 1906
GRIP = (240, 30)             # 手捏住的點（三張共用，tools/story/towel_staging.py 的 RIN_GRIP）
HANGING_HEIGHT = 440

# 抖開的毛巾：面向左的人用，布從手（GRIP）往右後方蓋過頭頂，垂到後頸；左緣停在髮際，不進臉。
HANGING_OUTLINE = ((196, 34), (222, 12), (262, 6), (312, 18), (356, 50), (384, 104), (398, 180), (408, 270), (422, 372), (418, 410),
                   (388, 402), (356, 420), (324, 404), (292, 414), (272, 396), (270, 320), (264, 240), (250, 170), (226, 110), (202, 66))
# 用過隨手放下的一團：底邊是平的（放在櫃臺上），上緣高低不平。
USED_OUTLINE = ((20, 125), (14, 104), (40, 82), (84, 70), (118, 48), (164, 40), (204, 20), (246, 16), (288, 30), (322, 28), (358, 52),
                (404, 62), (440, 88), (468, 108), (462, 125), (400, 126), (240, 126), (90, 126))

BASE = np.array([226, 218, 202], float)      # 米白毛圈布
SHADE = np.array([178, 166, 150], float)     # 背光面
LIGHT = np.array([244, 238, 226], float)     # 上緣受光
STRIPE = np.array([92, 132, 138], float)     # 兩端的細條紋（灰青）
OUTLINE = np.array([58, 44, 36], float)      # 和其他擺設同色系的深褐描邊


def _shape(width: int, height: int) -> np.ndarray:
    """圓角長條：兩端是半徑約高度一半的圓，上緣略微鼓起（布摺好後中間比兩端厚一點）。"""
    y, x = np.mgrid[0:height, 0:width].astype(float)
    left, right = MARGIN, width - MARGIN
    top, bottom = MARGIN, height - MARGIN
    radius = (bottom - top) * 0.42
    bulge = 5.0 * np.sin(np.clip((x - left) / (right - left), 0, 1) * np.pi)
    inside = (x >= left) & (x <= right) & (y >= top - bulge + 6) & (y <= bottom)
    for cx in (left + radius, right - radius):
        cy = top + radius + 6
        corner = ((x - cx) ** 2 + (y - cy) ** 2 <= radius ** 2)
        side = (x < left + radius) if cx < width / 2 else (x > right - radius)
        inside &= ~side | corner | (y > cy)
        # 底邊的角也稍微圓一點（布的厚度），不是方的切口。
        foot = 10.0
        fx = cx + (radius - foot) * (-1 if cx < width / 2 else 1)
        fy = bottom - foot
        beyond = (x < fx) if cx < width / 2 else (x > fx)
        inside &= ~(beyond & (y > fy)) | ((x - fx) ** 2 + (y - fy) ** 2 <= foot ** 2)
    return inside


def _finish(color: np.ndarray, mask: np.ndarray, out: Path) -> Path:
    """三張共用的收尾：毛圈布顆粒、深褐描邊、存檔。"""
    rng = np.random.default_rng(SEED)
    # 毛圈布的顆粒。
    grain = rng.normal(0, 1, mask.shape)
    grain = np.array(Image.fromarray(((grain * 18) + 128).clip(0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6)), float) - 128
    color += grain[..., None] * 0.45

    # 描邊：外圍 3 像素深褐，內側 1 像素過渡。
    alpha = Image.fromarray((mask * 255).astype(np.uint8))
    eroded = np.array(alpha.filter(ImageFilter.MinFilter(7)), bool)
    soft = np.array(alpha.filter(ImageFilter.MinFilter(9)), bool)
    color = np.where((mask & ~eroded)[..., None], OUTLINE, color)
    color = np.where((eroded & ~soft)[..., None], color * 0.75 + OUTLINE * 0.25, color)

    rgba = np.dstack([color.clip(0, 255), mask * 255.0]).astype(np.uint8)
    image = Image.fromarray(rgba, "RGBA")
    out.parent.mkdir(parents=True, exist_ok=True)
    image.save(out)
    return out


def draw_folded(out: Path) -> Path:
    mask = _shape(WIDTH, HEIGHT)
    y, x = np.mgrid[0:HEIGHT, 0:WIDTH].astype(float)
    rows = np.where(mask.any(axis=1))[0]
    top, bottom = rows.min(), rows.max()
    t = (y - top) / max(1, bottom - top)  # 0 上緣 → 1 底邊

    color = BASE + (SHADE - BASE) * np.clip((t - 0.35) * 1.4, 0, 1)[..., None]
    color = np.where((t < 0.22)[..., None], LIGHT + (BASE - LIGHT) * (t / 0.22)[..., None], color)
    # 三層摺邊：每層下緣一道暗線、上緣一道亮線。
    for edge in (0.42, 0.64, 0.84):
        dark = np.exp(-((t - edge) / 0.018) ** 2)
        lit = np.exp(-((t - edge - 0.045) / 0.02) ** 2) * 0.6
        color = color * (1 - 0.45 * dark[..., None]) + LIGHT * (0.35 * lit[..., None])
    # 兩端的細條紋（摺疊後在正面看到的那一段）。
    for cx in (0.16, 0.84):
        band = np.exp(-(((x / WIDTH) - cx) / 0.012) ** 2)
        color = color * (1 - 0.75 * band[..., None]) + STRIPE * (0.75 * band[..., None])
    # 兩端圓弧暗一點，看得出布捲過去。
    ends = np.clip(1 - np.minimum(x - MARGIN, WIDTH - MARGIN - x) / 40.0, 0, 1)
    color *= (1 - 0.25 * ends ** 2)[..., None]
    return _finish(color, mask, out)


def _spline(points: tuple, steps: int = 12) -> list[tuple[float, float]]:
    """封閉的 Catmull-Rom 曲線，布邊才不會有折角。"""
    p = np.array(points, float)
    out = []
    for i in range(len(p)):
        a, b, c, d = p[i - 1], p[i], p[(i + 1) % len(p)], p[(i + 2) % len(p)]
        for k in range(steps):
            t = k / steps
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    return out


def _cloth(outline: tuple, height: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    big = Image.new("L", (WIDTH * 4, height * 4))
    ImageDraw.Draw(big).polygon([(x * 4, y * 4) for x, y in _spline(outline)], fill=255)
    mask = np.array(big.resize((WIDTH, height), Image.LANCZOS)) > 127
    y, x = np.mgrid[0:height, 0:WIDTH].astype(float)
    return mask, x, y


def _shade(amount: np.ndarray) -> np.ndarray:
    """amount −1（暗摺）～ +1（受光）。"""
    up, down = np.clip(amount, 0, 1)[..., None], np.clip(-amount, 0, 1)[..., None]
    return BASE + (LIGHT - BASE) * up + (SHADE * 0.82 - BASE) * down


def draw_hanging(out: Path) -> Path:
    """摺線從手往下散開，下擺有兩道條紋與縫邊。"""
    mask, x, y = _cloth(HANGING_OUTLINE, HANGING_HEIGHT)
    left = np.where(mask.any(1), mask.argmax(1), 0).astype(float)[:, None]
    right = np.where(mask.any(1), WIDTH - 1 - mask[:, ::-1].argmax(1), 1).astype(float)[:, None]
    u = np.clip((x - left) / np.maximum(right - left, 1), 0, 1)  # 布的左緣 0 → 右緣 1
    fall = np.clip((y - GRIP[1]) / 160.0, 0, 1)
    folds = np.sin((u * 3.1 + 0.15 + 0.12 * np.sin(y / 70.0)) * 2 * np.pi)
    amount = fall * (0.75 * folds - 0.1) + (1 - fall) * 0.55 - 0.55 * np.clip((u - 0.72) / 0.28, 0, 1)
    color = _shade(amount)
    hem = y + 7.0 * np.sin(u * 3.1 * 2 * np.pi)
    for at, width, tone, strength in ((340, 7, STRIPE, 0.8), (360, 4, STRIPE, 0.65), (392, 2.2, OUTLINE, 0.35)):
        band = strength * np.exp(-((hem - at) / width) ** 2)[..., None]
        color = color * (1 - band) + tone * band
    return _finish(color, mask, out)


def draw_used(out: Path) -> Path:
    """隨手放下的一團：幾道斜的皺摺，底部是陰影。"""
    mask, x, y = _cloth(USED_OUTLINE, HEIGHT)
    top = np.where(mask.any(0), mask.argmax(0), 0).astype(float)[None, :]
    v = np.clip((y - top) / np.maximum(126.0 - top, 1), 0, 1)
    ridge = np.sin((x / 92.0 + 0.9 * v + 0.35 * np.sin(x / 37.0)) * 2 * np.pi)
    color = _shade(0.6 * (1 - v) + 0.55 * ridge * np.clip(v * 2, 0, 1) - 0.7 * v ** 2)
    stripe = x + 60 * v + 8 * np.sin(y / 11.0)
    for at in (108, 124, 402):
        band = 0.7 * np.exp(-((stripe - at) / 5.0) ** 2)[..., None]
        color = color * (1 - band) + STRIPE * band
    return _finish(color, mask, out)


def main(argv: list[str]) -> int:
    folder = Path(argv[1]) if len(argv) > 1 else DEFAULT_OUT
    for name, draw in (("folded", draw_folded), ("hanging", draw_hanging), ("used", draw_used)):
        print(f"wrote {draw(folder / f'{name}-towel-drawn.png')}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
