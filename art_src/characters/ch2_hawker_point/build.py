"""擺攤的人伸出食指的手（ST-92）：她原本的手，只把食指伸直；其他手指、手背和描邊都沒有動。

  python art_src/characters/ch2_hawker_point/build.py
"""
import json
import re
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HOME = Path(__file__).resolve().parents[3] / "art/characters/ch2_hawker"
K = 8                                   # 放大幾倍來畫，再縮回原尺寸
WIDE = 138                              # 食指伸出去要的畫布寬
TIP = (131.5, 20.6)                     # 指尖（手的圖上的像素）
INK, SKIN, SHADE, NAIL = (45, 28, 17), (201, 151, 105), (158, 104, 66), (222, 178, 140)
# 食指的上緣和下緣：掌指關節、近端關節微微鼓起、末節收細
TOP = [(66, 9.2), (78, 10.0), (88, 11.6), (96, 12.0), (106, 13.6), (113, 14.0), (122, 15.6), (128, 17.2), (131.5, 20.0)]
BOTTOM = [(130.4, 23.8), (124, 25.6), (114, 25.4), (106, 25.8), (97, 25.4), (88, 25.4), (79, 24.2), (71, 23.2)]


def _smooth(points):
    """經過每一點的圓滑曲線。"""
    p = np.array([points[0], *points, points[-1]], float)
    out = []
    for i in range(1, len(p) - 2):
        for t in np.linspace(0, 1, 12, endpoint=False):
            out.append(0.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t ** 2
                              + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    return [tuple(np.asarray(v) * K) for v in (*out, points[-1])]


def _layer(size, paint):
    layer = Image.new("RGBA", (size[0] * K, size[1] * K), (0, 0, 0, 0))
    paint(ImageDraw.Draw(layer))
    return layer


def build() -> Image.Image:
    hand = Image.open(HOME / "parts/hand.png").convert("RGBA")
    size = (WIDE, hand.height)
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    out.paste(hand)
    pixels = np.array(out)
    ys, xs = np.mgrid[0:size[1], 0:size[0]]
    pixels[(xs > 84) & (ys < np.minimum(23.0 + (xs - 71) * 0.3, 31.0)) | (xs > 94) & (ys < 40)] = 0      # 原本彎下去的指尖；中指的描邊留著
    out = Image.fromarray(pixels)
    top, bottom = _smooth(TOP), _smooth(BOTTOM)
    shape = top + bottom

    def paint(d):
        d.polygon(shape, fill=(*SKIN, 255))
        under = [(x, y) for x, y in bottom]
        d.polygon(under + [(x, y - (3.4 + 1.2 * np.sin(x / K / 9)) * K) for x, y in reversed(under)], fill=(*SHADE, 255))
        d.polygon([(125.4 * K, 16.8 * K), (129.4 * K, 18.0 * K), (131.0 * K, 20.0 * K), (126.4 * K, 18.9 * K)], fill=(*NAIL, 255))
        d.line([(125.4 * K, 16.8 * K), (126.4 * K, 18.9 * K), (130.6 * K, 20.0 * K)], fill=(*INK, 130), width=int(0.5 * K))
        for x, y in ((96, 13.6), (98.4, 13.9), (113, 15.6), (115, 15.9)):  # 關節上的兩道紋
            d.line([(x * K, y * K), ((x - 0.7) * K, (y + 3.2) * K)], fill=(*INK, 120), width=int(0.55 * K))
        d.line(top[24:], fill=(*INK, 255), width=int(1.5 * K), joint="curve")
        d.line([top[-1], *bottom], fill=(*INK, 255), width=int(1.6 * K), joint="curve")
    finger = _layer(size, paint)
    finger = finger.filter(ImageFilter.GaussianBlur(K * 0.28)).resize(size, Image.LANCZOS)
    root = np.clip((xs - 68.0) / 9.0, 0.0, 1.0)                            # 指根慢慢接進手背，不留一條線
    finger.putalpha(Image.fromarray((np.array(finger.getchannel("A")) * root).astype(np.uint8)))
    out.alpha_composite(finger)
    return out


def main() -> None:
    picture = build()
    picture.save(HOME / "parts/hand_point.png", optimize=True)
    path = HOME / "character.json"
    text = path.read_text(encoding="utf-8")
    if "hand_point" in text:
        return
    data = json.loads(text)
    rest = data["textures"]["hand"]["pivot"]
    tip = [round((TIP[k] - rest[k]) * data["texture_scale"], 3) for k in (0, 1)]
    # 過場的 reach 寫 grip 就換成這隻手，碰到東西的是指尖。檔案的排版照舊，只插這兩段
    text = text.replace('  "textures": {', '  "textures": {\n    "hand_point": %s,' % json.dumps(
        {"file": "parts/hand_point.png", "size": list(picture.size), "pivot": rest, "note": "art_src/characters/ch2_hawker_point/build.py"}, ensure_ascii=False), 1)
    text = re.sub(r'("bone": "hand_front",\s*"z": 10)', lambda m: m.group(1) + ', "grip_texture": "hand_point", "grip_offset": %s' % json.dumps(tip), text, count=1)
    path.write_text(text, encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
