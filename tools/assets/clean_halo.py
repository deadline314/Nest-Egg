#!/usr/bin/env python3
"""把擺設圖上去背沒去乾淨的半透明殘影清掉（BG-124）：python tools/assets/clean_halo.py <圖檔> [<圖檔> ...] [--preview <jpg>]

只清「成片的半透明藍紫色」（模型把夜景的光暈畫進了背景），抗鋸齒的邊、玻璃、污漬與水不碰。
要清哪一張由人看過決定，不整批跑；清完放大看過，再用 text_review.py 重新登記。
"""
from __future__ import annotations

import argparse

import numpy as np
from PIL import Image
from scipy import ndimage


def clean(rgba: np.ndarray) -> np.ndarray:
    r, g, b, a = (rgba[..., i].astype(int) for i in range(4))
    haze = (a > 2) & (a < 250) & (b > r + 18) & (b > g + 18)
    solid = ndimage.binary_opening(haze, iterations=2)
    region = ndimage.binary_dilation(solid, iterations=4) & haze
    out = rgba.copy()
    out[region, 3] = 0
    return out


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("files", nargs="+")
    ap.add_argument("--preview", default="")
    args = ap.parse_args()
    tiles = []
    for path in args.files:
        old = np.asarray(Image.open(path).convert("RGBA"))
        new = clean(old)
        print(f"{path}：清掉 {int((old[..., 3] != new[..., 3]).sum())} 個像素")
        for picture in (old, new):
            tile = Image.new("RGBA", (old.shape[1], old.shape[0]), (110, 110, 118, 255))
            tile.alpha_composite(Image.fromarray(picture))
            tiles.append(tile.convert("RGB"))
        if not args.preview:
            Image.fromarray(new).save(path, optimize=True)
    if args.preview:
        sheet = Image.new("RGB", (sum(t.width + 8 for t in tiles), max(t.height for t in tiles)))
        x = 0
        for tile in tiles:
            sheet.paste(tile, (x, 0))
            x += tile.width + 8
        sheet.save(args.preview, quality=90)


if __name__ == "__main__":
    main()
