"""當舖店面立繪下緣的地板延伸（NE-500）：鏡頭拍到立繪下面時，地磚接著往前鋪，往下漸暗。

取立繪最靠前的兩排地磚（不含燈照亮的那一排），越往前越高、左右越往外撐開。立繪換新時重跑一次。
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/environment/scenes/pawnshop_front.webp"
TARGET = ROOT / "art/environment/stages/pawnshop_front_floor.png"
HEIGHT = 220
TOP_ROW, EDGE = 808, 862      # 取樣的地磚排（原圖像素）；862 之後是壓縮造成的深色邊
VANISH_Y = 420                # 地磚縱縫往上收束的高度


def build() -> Image.Image:
    art = np.asarray(Image.open(SOURCE).convert("RGB"), dtype=np.float32)
    height, width, _ = art.shape
    rows = EDGE - TOP_ROW
    out = np.empty((HEIGHT, width, 3), dtype=np.float32)
    for y in range(HEIGHT):
        reach = y / (1.35 + y / 220)                       # 越靠前的地磚越高
        back = reach % (2 * rows)
        source_y = EDGE - 1 - (back if back < rows else 2 * rows - back)
        # 縱縫沿著透視往外撐開，接縫處倍率是 1，線才接得上
        spread = (height + y - VANISH_Y) / (source_y - VANISH_Y) if y else 1.0
        spread = 1.0 + (spread - 1.0) * min(1.0, y / 12)
        x = np.clip((np.arange(width) - width / 2) / spread + width / 2, 0, width - 1.001)
        y0, x0 = int(source_y), x.astype(int)
        fy, fx = source_y - y0, (x - x0)[:, None]
        line = art[y0] * (1 - fy) + art[min(y0 + 1, EDGE)] * fy
        out[y] = (line[x0] * (1 - fx) + line[x0 + 1] * fx) * (1.0 - 0.75 * (y / HEIGHT) ** 0.8)
    return Image.fromarray(out.clip(0, 255).astype(np.uint8))


if __name__ == "__main__":
    build().save(TARGET)
