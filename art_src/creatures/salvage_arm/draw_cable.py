"""畫打撈臂的腿：鎧裝液壓纜管（一節一節的鋼環、每隔幾節一個管箍與鉚釘、旁邊一條細油管、末端是抓地的鋼蹄）。
取代原本像章魚腳的觸手。直的一條、上粗下細，彎曲由遊戲的網格處理。

用法：python art_src/creatures/salvage_arm/draw_cable.py && python tools/art/make_creature_parts.py salvage_arm
"""
import os

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
W, H = 288, 2176
OUTLINE = np.array([14, 15, 18.0])
STEEL = np.array([88, 96, 104.0])
RUBBER = np.array([44, 47, 53.0])
RUST = np.array([122, 66, 32.0])
PAINT = np.array([206, 124, 24.0])
rng = np.random.default_rng(7)


def grain(cell: int) -> np.ndarray:
    small = rng.random((H // cell + 2, W // cell + 2))
    img = Image.fromarray((small * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)
    return np.asarray(img) / 255.0


def main() -> None:
    y, x = np.mgrid[0:H, 0:W].astype(float)
    t = y / H
    mid = W * 0.5
    half = 118.0 - 66.0 * t ** 0.85  # 上粗下細
    rgb = np.zeros((H, W, 3))
    alpha = np.zeros((H, W))

    # 鋼環：間距跟著粗細縮短；環是凸的、環縫是暗的橡膠。
    edges, at = [], 150.0
    while at < H - 250:
        step = 112.0 - 40.0 * at / H
        edges.append((at, step))
        at += step
    bulge = np.zeros(H)
    clamp = np.zeros(H, bool)
    ring = np.zeros(H)
    for i, (top, step) in enumerate(edges):
        rows = np.arange(int(top), int(top + step))
        u = (rows - top) / step
        ring[rows] = np.sin(np.pi * np.clip(u / 0.8, 0, 1)) ** 0.6
        bulge[rows] = 9.0 * ring[rows]
        if i % 5 == 2:
            clamp[rows] = True
            ring[rows] = np.where((u > 0.06) & (u < 0.94), 1.0, 0.2)
            bulge[rows] = 13.0
    width = half + bulge[:, None]
    q = (x - mid) / width
    body = (np.abs(q) < 1.0) & (y > 130) & (y < H - 230)
    shade = 0.34 + 0.86 * np.exp(-((q + 0.38) / 0.34) ** 2) - 0.2 * np.clip(q, 0, 1)
    base = RUBBER + (STEEL - RUBBER) * ring[:, None, None]
    base = np.where(clamp[:, None, None], STEEL * 0.86, base)
    lip = 0.5 + 0.8 * ring[:, None]
    colour = base * (shade * lip)[..., None]
    rgb[body], alpha[body] = colour[body], 1.0

    # 兩端的接頭：上面是機身同色、掉漆的法蘭，下面是鋼蹄。
    def solid(mask, tint, light):
        rgb[mask] = (tint * light[..., None])[mask]
        alpha[mask] = 1.0

    top_q = (x - mid) / 134.0
    solid((np.abs(top_q) < 1.0) & (y > 14) & (y < 150), PAINT, 0.4 + 0.75 * np.exp(-((top_q + 0.36) / 0.4) ** 2))
    foot = np.clip((y - (H - 240)) / 220.0, 0, 1)
    foot_half = 62.0 + 34.0 * np.sin(np.pi * np.clip(foot, 0, 1) * 0.72)
    foot_q = (x - mid) / foot_half
    solid((np.abs(foot_q) < 1.0) & (y >= H - 240) & (y < H - 18), STEEL * 0.8, 0.35 + 0.9 * np.exp(-((foot_q + 0.36) / 0.36) ** 2))
    split = (np.abs(x - mid - 4) < 7) & (y > H - 150) & (y < H - 18)
    rgb[split] = OUTLINE

    # 細油管貼在右側，跟著管箍走。
    line = mid + (half + 4.0) * 0.62 + 5.0 * np.sin(t * 26.0)
    d = (x - line) / 13.0
    pipe = (np.abs(d) < 1.0) & (y > 120) & (y < H - 260) & ~clamp[:, None]
    rgb[pipe] = (np.array([34, 30, 30.0]) * (0.7 + 1.5 * np.exp(-((d + 0.3) / 0.4) ** 2))[..., None])[pipe]

    # 鏽、泥與掉漆。
    dirt = grain(40) * 0.6 + grain(12) * 0.4
    wear = np.clip((dirt - 0.56) * 5.0, 0, 1)[..., None] * 0.45
    rgb = rgb * (1 - wear) + RUST * (0.35 + 0.5 * shade[..., None]) * wear
    chips = (y > 14) & (y < 150) & (grain(18) > 0.68)
    rgb[chips] = STEEL * 0.55
    rgb *= (0.86 + 0.28 * grain(5))[..., None]

    # 管箍與法蘭上的小鉚釘。
    rivets = [(mid - 78, 82), (mid + 6, 82), (mid + 84, 82)]
    for i, (top, step) in enumerate(edges):
        if i % 5 == 2:
            rivets.append((mid - half[int(top), 0] * 0.42, top + step * 0.5))
    for cx, cy in rivets:
        r = np.hypot(x - cx, y - cy)
        rgb[r < 13] = OUTLINE * 1.4
        head = r < 9
        rgb[head] = (np.array([150, 152, 150.0]) * np.clip(1.0 - (x - cx + y - cy) / 26.0, 0.4, 1.2)[..., None])[head]

    # 外框和機身一樣是深色的粗邊。
    inside = alpha > 0
    grown = inside.copy()
    for _ in range(9):
        grown[1:] |= grown[:-1]; grown[:-1] |= grown[1:]
        grown[:, 1:] |= grown[:, :-1]; grown[:, :-1] |= grown[:, 1:]
    border = grown & ~inside
    rgb[border] = OUTLINE
    out = np.dstack([np.clip(rgb, 0, 255), np.where(grown, 255, 0)]).astype(np.uint8)
    Image.fromarray(out).save(os.path.join(HERE, "cable.png"))


if __name__ == "__main__":
    main()
