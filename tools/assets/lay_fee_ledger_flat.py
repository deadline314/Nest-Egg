"""手續費總帳攤平在櫃台上的樣子（pawnshop_front__fee_ledger_flat）：把正面那張帳本照櫃台檯面的視角壓平。

內容、封面和頁色都來自 basement__fee_ledger.png，只換視角，再補上朝著我們的書口厚度；要讀內容時遊戲另外切特寫。
原圖改了就重跑：python tools/assets/lay_fee_ledger_flat.py
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

PROPS = Path(__file__).resolve().parents[2] / "art/environment/scene_props"
SOURCE = PROPS / "basement/basement__fee_ledger.png"
OUT = PROPS / "pawnshop_front/pawnshop_front__fee_ledger_flat.png"
SIZE, OVER = (224, 72), 4                       # 遊戲裡 14×4.5 世界像素
PAGES = (21, 4, 262, 161)                       # 原圖裡的內頁（不含封面、影子和書籤）
WORDS, PAPER, SCRIBBLE = ((176, 142, 198, 149), (203, 139, 226, 151)), (243, 240, 232), (120, 116, 112)    # 圈起來的數字、給凜
BACK, FRONT = 26, 3                             # 遠邊、近邊往內縮多少
COVER_DARK, EDGE, EDGE_LINE, SPINE = (30, 33, 42), (196, 186, 168), (150, 139, 122), (74, 34, 36)


def _warp(image: Image.Image, box: tuple[int, int, int, int], quad: tuple[tuple[float, float], ...]) -> Image.Image:
    """box 裡的圖貼到 quad（左上、右上、右下、左下）。"""
    x0, y0, x1, y1 = box
    rows, values = [], []
    for (u, v), (x, y) in zip(((x0, y0), (x1, y0), (x1, y1), (x0, y1)), quad):
        rows += [[x, y, 1, 0, 0, 0, -u * x, -u * y], [0, 0, 0, x, y, 1, -v * x, -v * y]]
        values += [u, v]
    size = (SIZE[0] * OVER, SIZE[1] * OVER)
    out = image.transform(size, Image.PERSPECTIVE, np.linalg.solve(np.array(rows, float), np.array(values, float)), Image.BICUBIC)
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).polygon(quad, fill=255)
    out.putalpha(mask)
    return out


def flat_ledger() -> Image.Image:
    source = Image.open(SOURCE).convert("RGBA")
    pen = ImageDraw.Draw(source)
    for x0, y0, x1, y1 in WORDS:                  # 壓平以後字讀不出來，會像假字；換成一道筆跡
        pen.rectangle((x0, y0, x1, y1), fill=PAPER)
        pen.line((x0 + 2, (y0 + y1) / 2 + 1, x1 - 3, (y0 + y1) / 2 - 1), fill=SCRIBBLE, width=2)
    width, height = SIZE[0] * OVER, SIZE[1] * OVER
    middle = width / 2
    back, front, lip = BACK * OVER, FRONT * OVER, 5 * OVER
    image = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw.polygon(((back, 10 * OVER), (width - back, 10 * OVER), (width - front, height - lip), (width - front, height - 1), (front, height - 1), (front, height - lip)), fill=COVER_DARK)
    near, far = height - 17 * OVER, 5 * OVER          # 內頁的近邊、遠邊；近邊下面是書口
    left, right = front + 7 * OVER, width - front - 7 * OVER
    draw.polygon(((left, near), (right, near), (right - 2 * OVER, height - lip), (left + 2 * OVER, height - lip)), fill=EDGE)
    for i in range(1, 4):
        y = near + (height - lip - near) * i / 4
        draw.line((left + 2 * OVER, y, right - 2 * OVER, y), fill=EDGE_LINE, width=OVER // 2)
    image.alpha_composite(_warp(source, PAGES, ((back + 6 * OVER, far), (width - back - 6 * OVER, far), (right, near), (left, near))))
    draw.polygon(((middle - 1.5 * OVER, far), (middle + 1.5 * OVER, far), (middle + 3 * OVER, height - lip), (middle - 3 * OVER, height - lip)), fill=SPINE)
    return image.resize(SIZE, Image.LANCZOS)


if __name__ == "__main__":
    book = flat_ledger()
    book.save(OUT)
    Image.new("RGB", SIZE, (128, 128, 255)).save(OUT.with_name(f"{OUT.stem}_n.png"))
    print(OUT.name)
