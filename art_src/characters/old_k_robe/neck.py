"""老 K 乾衣的脖子與領口（NE-661）：拿掉頭，從兩肩中間重畫一截完整的脖子，領口繞著它。

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/old_k_robe/neck.py [--seed 1] [--sketch]

原本的脖子只是照著膚色往頭底下延伸的一塊：後頸沒有輪廓，領口的切邊露在外面，頭一往前就看得出來。
輸入 body.png，只重畫 MASK 裡面；輸出 neck_s<種子>_large.png（WINDOW 這一塊，放大三倍）與手修後的 neck.png（原尺寸，build.py 貼回去）。--sketch 只存草圖與遮罩。
"""
import argparse
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "tools/comfyui"))
from make_parts import draw_guide  # noqa: E402

WINDOW, ZOOM = (250, 60, 570, 380), 3
SKIN, SKIN_SHADE, INK, CLOTH, CLOTH_SHADE, CLOTH_INK = [222, 172, 128], [128, 88, 68], [40, 27, 20], [236, 214, 142], [150, 122, 52], [74, 48, 18]
MASK = [[312, 172], [330, 128], [346, 118], [356, 88], [470, 88], [470, 176], [462, 204], [430, 214], [396, 204], [350, 184]]
NECK = [[374, 92], [372, 112], [367, 130], [359, 146], [352, 158], [380, 190], [430, 206], [452, 196], [446, 176], [441, 158], [444, 92]]
RIM = [[343, 141], [352, 155], [370, 172], [394, 186], [420, 194], [446, 192]]       # 領口靠近鏡頭的那一圈
BAND = RIM + [[468, 190], [464, 206], [430, 216], [396, 207], [350, 187], [312, 174], [322, 166], [330, 146]]
GUIDE = [
    {"poly": [[340, 138], [360, 134], [372, 150], [360, 164], [348, 156]], "color": CLOTH_SHADE},   # 領子裡面，後頸後方
    {"poly": NECK, "color": SKIN},
    {"poly": [[404, 92], [412, 130], [424, 160], [432, 206], [452, 196], [441, 158], [444, 92]], "color": SKIN_SHADE},
    {"line": NECK[:5], "width": 3, "color": INK}, {"line": NECK[7:], "width": 3, "color": INK},
    {"line": [[404, 112], [410, 140], [420, 170], [424, 190]], "width": 2, "color": INK},
    {"poly": BAND, "color": CLOTH},
    {"line": [[340, 138], [360, 133], [366, 134]], "width": 3, "color": CLOTH_INK},
    {"line": RIM, "width": 3, "color": CLOTH_INK},
    {"line": [[343, 141], [330, 146], [322, 166]], "width": 3, "color": CLOTH_INK},
    {"line": [[322, 166], [356, 186], [384, 210]], "width": 3, "color": CLOTH_INK},
]
# 後頸沿著頭轉動的圓弧往前收（放大三倍的座標）：頭往前低時露出來的是彎過去的後頸，不是一個方角
NAPE = [[331, 283], [336, 262], [345, 241], [358, 225], [376, 213], [400, 205], [430, 201], [600, 201]]
# 畫完後手修（放大三倍的座標）：遮罩邊上多出來的布角清掉，領口下緣的線接到原本的翻領
FINISH = [
    {"clear": [[300, 60], [300, 215], [341, 236], *NAPE[2:], [640, 201], [640, 60]]}, {"line": [*NAPE[:-1], [490, 201]], "width": 9, "color": INK},
    {"clear": [[180, 310], [212, 326], [222, 348], [180, 372]]}, {"clear": [[592, 372], [642, 432], [700, 430], [700, 340], [600, 340]]},
    {"line": [[212, 330], [222, 350]], "width": 9, "color": CLOTH_INK}, {"line": [[332, 383], [352, 392], [372, 404], [394, 418]], "width": 9, "color": CLOTH_INK},
    {"line": [[560, 454], [634, 433]], "width": 9, "color": [168, 138, 76]},
    {"poly": [[494, 588], [540, 566], [562, 640], [532, 662], [500, 628]], "color": [238, 217, 150]},      # 翻領上像字的雜線
]
PROMPT = ("Finish the rough sketch inside this picture of a man in a yellow bathrobe whose head is cut away. "
          "A sturdy older man's neck rises out of the middle of the shoulders: tanned skin with a clean dark outline down the nape and down the throat, one long neck muscle line, shadow on the front half. "
          "The robe's soft rolled collar wraps closely around the base of the neck like a ring, a little higher at the back, with a dark inside edge behind the nape and one fold line below the roll. "
          "Same yellow cloth, same brown ink outline and flat two-tone cel shading. The top of the neck is cut off flat. No head, no hair, no necklace, no shirt. Keep everything else unchanged.")


def moved(points: list) -> list:
    return [[(x - WINDOW[0]) * ZOOM, (y - WINDOW[1]) * ZOOM] for x, y in points]


def finish(seed: int, size: tuple[int, int]) -> None:
    from pose_redraw import marked
    result = marked(np.array(Image.open(HERE / f"neck_s{seed}_large.png").convert("RGBA")), FINISH)
    result[result[..., 3] < 32] = 0
    Image.fromarray(result).save(HERE / "neck_work/finished.png")
    Image.fromarray(result).resize((size[0] // ZOOM, size[1] // ZOOM), Image.LANCZOS).save(HERE / "neck.png")
    print("neck.png")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--sketch", action="store_true")
    ap.add_argument("--finish", action="store_true", help="只重做手修，不重畫")
    args = ap.parse_args()
    body = np.array(Image.open(HERE / "body.png").convert("RGBA"))
    head = np.array(Image.open(ROOT / "art_src/characters/old_k/07_refined/head.png").convert("RGBA"))[..., 3] > 0
    head = cv2.dilate(head.astype("uint8"), np.ones((7, 7))) > 0
    rows = np.mgrid[0:body.shape[0], 0:body.shape[1]][0]
    body[(head & (rows < 204)) | (rows < 118)] = 0
    size = ((WINDOW[2] - WINDOW[0]) * ZOOM, (WINDOW[3] - WINDOW[1]) * ZOOM)
    base = np.array(Image.fromarray(body).crop(WINDOW).resize(size, Image.LANCZOS))
    mask = cv2.fillPoly(np.zeros(size[::-1], "uint8"), [np.array(moved(MASK), np.int32)], 255) > 0
    sketch = base.copy()
    sketch[mask] = 0
    for mark in GUIDE:
        mark = {**mark, **{key: moved(mark[key]) for key in ("poly", "line") if key in mark}, "width": mark.get("width", 1) * ZOOM}
        area = draw_guide(np.zeros_like(sketch), [{**mark, "color": [255, 255, 255]}])[..., 0]
        sketch = np.where((area > 127)[..., None], np.array([*mark["color"], 255], "uint8"), sketch)
    work = HERE / "neck_work"
    work.mkdir(exist_ok=True)
    sketch = np.where(mask[..., None], sketch, base).astype("uint8")
    Image.fromarray(sketch).save(work / "sketch.png")
    Image.fromarray(mask.astype("uint8") * 255).save(work / "mask.png")
    if args.sketch:
        return
    if args.finish:
        return finish(args.seed, size)
    from comfy_api import paste_masked, qwen
    made = qwen("This is an RGBA image with transparency. " + PROMPT + " The image has alpha channel and the background is transparent.",
                images=[str(work / "sketch.png")], seed=args.seed, prefix="old_k_robe_neck", resolution=0, mask=str(work / "mask.png"))[0]
    result = paste_masked(base, np.array(Image.open(made).convert("RGBA")), mask)
    Image.fromarray(result).save(HERE / f"neck_s{args.seed}_large.png")
    finish(args.seed, size)


if __name__ == "__main__":
    main()
