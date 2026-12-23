"""畫纏絲的觸手：從牆裡扯出來的動力電纜。根部是鋼接頭，中段是一圈圈的膠皮與兩個管箍，膠皮有一段磨破、露出銅網，末端撕開、銅線散著。
取代原本又細又平的酒紅色針。直的一條、上粗下細，彎曲由遊戲的網格處理。

用法：python art_src/creatures/tangle_wire/draw_cable.py && python tools/art/make_creature_parts.py tangle_wire
"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
W, H = 288, 1920
OUTLINE = np.array([12, 11, 15.0])
RUBBER = np.array([98, 86, 96.0])
STEEL = np.array([112, 118, 128.0])
COPPER = np.array([196, 110, 52.0])
rng = np.random.default_rng(11)


def grain(cell: int) -> np.ndarray:
    small = rng.random((H // cell + 2, W // cell + 2))
    return np.asarray(Image.fromarray((small * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)) / 255.0


def main() -> None:
    y, x = np.mgrid[0:H, 0:W].astype(float)
    t = y / H
    mid = W * 0.5
    half = 104.0 - 58.0 * t ** 0.9
    end = H - 210  # 膠皮在這裡撕開，下面只剩銅線

    # 膠皮的橫紋：凸起的圈亮、溝是黑的。
    pitch = 92.0 - 30.0 * t
    phase = np.cumsum(1.0 / pitch[:, 0])
    ring = np.sin(np.pi * (phase % 1.0)) ** 0.5
    width = half + 7.0 * ring[:, None]
    q = (x - mid) / width
    torn = end + 46.0 * (grain(26) - 0.5) * 2.0
    body = (np.abs(q) < 1.0) & (y > 90) & (y < torn)
    # 圓柱的明暗：左上一道窄的濕亮，右側一點反光。
    shade = 0.3 + 0.75 * np.exp(-((q + 0.36) / 0.3) ** 2) + 0.22 * np.exp(-((q - 0.86) / 0.1) ** 2)
    gloss = np.exp(-((q + 0.3) / 0.24) ** 2) * (0.35 + 0.65 * ring[:, None]) * (0.5 + 0.7 * grain(60))
    rgb = RUBBER * (shade * (0.28 + 1.0 * ring[:, None]))[..., None] + np.array([176, 184, 200.0]) * gloss[..., None] * 0.62
    alpha = body.astype(float)

    # 磨破的地方露出斜織的銅網。
    bare = ndimage.gaussian_filter(((np.abs(y - H * 0.53) < 130) & (q > 0.0) & (q < 0.62)).astype(float), 16) + (grain(22) - 0.5) * 0.7 > 0.55
    bare &= body
    weave = 0.55 + 0.45 * np.sin((x + y) * 0.32) * np.sin((x - y) * 0.32)
    rgb[bare] = (COPPER * 0.62 * (weave * (0.35 + shade))[..., None])[bare]
    lip = ndimage.binary_dilation(bare, iterations=5) & ~bare & body
    rgb[lip] = OUTLINE * 1.6

    # 鋼接頭與兩個管箍。
    def collar(top: float, bottom: float, grow: float) -> None:
        k = (x - mid) / (half + grow)
        mask = (np.abs(k) < 1.0) & (y >= top) & (y < bottom)
        edge = np.minimum(y - top, bottom - y)
        light = 0.3 + 1.0 * np.exp(-((k + 0.36) / 0.26) ** 2) + 0.2 * np.exp(-((k - 0.84) / 0.12) ** 2)
        rgb[mask] = (STEEL * (light * np.clip(0.5 + edge / 14.0, 0.5, 1.0))[..., None])[mask]
        alpha[mask] = 1.0
        rgb[mask & (np.abs(y - (top + bottom) / 2) < 5)] *= 0.45

    collar(16, 150, 20)
    collar(H * 0.33, H * 0.33 + 74, 15)
    collar(H * 0.7, H * 0.7 + 62, 13)

    # 末端：幾股銅線往外散，長短不一。
    for i in range(7):
        spread = (i - 3) * 15.0 + rng.uniform(-5, 5)
        length = rng.uniform(110, 190)
        s = np.clip((y - (end - 60)) / (60 + length), 0, 1)
        line = mid + (i - 3) * 9.0 + spread * s ** 1.7 + 5.0 * np.sin(s * 9.0 + i)
        d = (x - line) / (8.5 - 4.0 * s)
        wire = (np.abs(d) < 1.0) & (y > end - 60) & (y < end + length) & ((alpha < 0.5) | (y > torn))
        rgb[wire] = (COPPER * (0.45 + 1.0 * np.exp(-((d + 0.3) / 0.45) ** 2))[..., None])[wire]
        alpha[wire] = 1.0

    dirt = grain(34) * 0.6 + grain(10) * 0.4
    rgb *= (0.72 + 0.5 * dirt)[..., None]
    inside = alpha > 0
    grown = ndimage.binary_dilation(inside, iterations=8)
    rgb[grown & ~inside] = OUTLINE
    out = np.dstack([np.clip(rgb, 0, 255), np.where(grown, 255, 0)]).astype(np.uint8)
    Image.fromarray(out).save(os.path.join(HERE, "cable.png"))


if __name__ == "__main__":
    main()
