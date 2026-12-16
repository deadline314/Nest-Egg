"""把一張過場畫的天空挖空，做成前景層（BG-116）。

閃電只亮舞台的天空層，畫在它前面的東西會蓋住光；整張不透明的畫要拆成兩層：
原圖當天空層（舞台檔標 sky），這支輸出天空透明的前景（<畫>_front.png），樓、屋頂、碼頭疊在閃電前面。
天空的判法見 sky_alpha。

用法：python tools/assets/build_sky_cutout.py <畫.webp> [--columns 600 720] [--tolerance 14] [--horizon 0.62]
"""
import argparse
import pathlib
import sys

import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage


def sky_alpha(rgb: np.ndarray, columns: tuple[int, int], tolerance: float, horizon: float) -> np.ndarray:
    """天空的不透明度（0＝天空、1＝前景）。每一列的天空色取 columns 那段一定是天空或雨霧的直條的中位數；
    和它差不到 tolerance 的是天空，差 2 倍以上是前景，中間漸變（雨霧裡的遠樓半透明，閃電從後面透出一點）。
    只算從上緣連過來的那一塊，屋頂、碼頭裡顏色剛好接近的地方不會被挖掉。"""
    h = rgb.shape[0]
    ref = np.median(rgb[:, columns[0]:columns[1]].astype(np.float32), axis=1)  # (h, 3)
    dist = np.linalg.norm(rgb.astype(np.float32) - ref[:, None, :], axis=2)
    alpha = np.clip((dist - tolerance) / tolerance, 0.0, 1.0)
    alpha[int(h * horizon):] = 1.0  # 地平線以下一定不是天空
    labels, _ = ndimage.label(alpha < 1.0)
    connected = np.isin(labels, np.unique(labels[0][labels[0] > 0]))
    return np.where(connected, alpha, 1.0)


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("painting")
    parser.add_argument("--columns", type=int, nargs=2, default=(600, 720), help="畫裡一定是天空或雨霧的直條 x 範圍（原圖像素）")
    parser.add_argument("--tolerance", type=float, default=14.0)
    parser.add_argument("--horizon", type=float, default=0.62)
    args = parser.parse_args(argv)
    src = pathlib.Path(args.painting)
    if not src.is_file():
        print(f"找不到畫：{src}", file=sys.stderr)
        return 1
    image = Image.open(src).convert("RGB")
    opacity = sky_alpha(np.asarray(image), tuple(args.columns), args.tolerance, args.horizon)
    alpha = Image.fromarray((opacity * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5))
    front = image.convert("RGBA")
    front.putalpha(alpha)
    out = src.with_name(src.stem + "_front.png")
    front.save(out, optimize=True)
    print(f"{out}: 天空 {(1.0 - opacity).mean() * 100:.1f}%")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
