"""收帳人拿帳本的手（NE-663）：帳本下緣壓在手掌上，四指繞到封底後面看不到，拇指從下緣上來壓住封面；拇指和捏紙的是同一根。
書背朝外，名單從書口那一側夾進去。

    python art_src/characters/pinch_hand/ledger.py

讀 art/minigames/collector_round 的 ledger.png、pinch_thumb.png，寫 ledger_hand.png（帳本連手掌）和 ledger_fingers.png（拇指）。
圖上手腕的位置改了，game/props/collector_round.gd 的 FINGERS 要跟著改。
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HOME = Path(__file__).resolve().parents[3] / "art/minigames/collector_round"
SIZE = (250, 290)
WRIST = (120, 238)            # 手腕在圖上哪裡
WRIST_ROUND = 17
PALM = ((120, 221), (168, 221), (184, 230), (180, 246), (164, 255), (144, 257), (114, 255))      # 帳本壓在上面的手掌（前半本壓在前臂上），手指轉到封底後面看不到
PALM_SHADE = ((122, 252), (144, 252), (162, 249), (182, 234), (180, 246), (164, 255), (144, 257), (114, 255))
THUMB_ROOT = (50, 28)        # 拇指根在 pinch_thumb 上哪裡
THUMB_AT = (146, 238)        # 拇指根在手掌上哪裡
THUMB_TURN = 74
BOOK = (150, 207)
BOOK_AT = (112, 128)         # 帳本中心
BOOK_LEAN = 2                # 上緣往胸口倒幾度
INK, SPINE = (24, 14, 16), (62, 27, 31)
S = 4


def laid(picture: Image.Image, centre: tuple, at: tuple, turn: float) -> Image.Image:
    """把圖上的 centre 放到 at，逆時針轉 turn 度；放大算完再縮回來。"""
    big = Image.new("RGBA", (SIZE[0] * S, SIZE[1] * S))
    part = picture.resize((picture.width * S, picture.height * S), Image.BILINEAR)      # 銳利的縮放會在邊緣留一圈亮線
    big.alpha_composite(part, (round((at[0] - centre[0]) * S), round((at[1] - centre[1]) * S)))
    return big.rotate(turn, Image.BICUBIC, center=(at[0] * S, at[1] * S)).resize(SIZE, Image.BOX)


def whole(book: Image.Image) -> Image.Image:
    """補掉書背上透明的縫，外框線描完整。"""
    a = np.array(book)
    solid = a[..., 3] > 128
    inside = (np.maximum.accumulate(solid, 1) & np.maximum.accumulate(solid[:, ::-1], 1)[:, ::-1]) & ~solid
    a[inside] = (*SPINE, 255)
    a[~inside & ~solid] = 0
    room = Image.new("RGBA", (book.width + 8, book.height + 8))
    room.paste(Image.fromarray(a), (4, 4))
    edge = Image.new("RGBA", room.size, (*INK, 0))
    edge.putalpha(room.getchannel("A").point(lambda v: 255 * (v > 128)).filter(ImageFilter.MaxFilter(5)))
    edge.alpha_composite(room)
    return edge


def curve(points: tuple) -> list:
    """頭尾是直角、中間是圓的輪廓，放大 S 倍。"""
    for _ in range(4):
        cut = [points[0]]
        for a, b in zip(points, points[1:]):
            cut += [tuple(p * 0.75 + q * 0.25 for p, q in zip(a, b)), tuple(p * 0.25 + q * 0.75 for p, q in zip(a, b))]
        points = [*cut, points[-1]]
    return [(x * S, y * S) for x, y in points]


def palm(skin: tuple) -> Image.Image:
    """托在帳本下面的手掌；手腕端是圓的、沒有外框，和前臂接在一起。"""
    out = Image.new("RGBA", (SIZE[0] * S, SIZE[1] * S))
    draw = ImageDraw.Draw(out)
    draw.ellipse([(v + d * WRIST_ROUND) * S for d in (-1, 1) for v in WRIST], fill=skin)
    edge = curve(PALM)
    draw.polygon(edge, fill=skin)
    draw.polygon(curve(PALM_SHADE), fill=tuple(round(v * 0.72) for v in skin[:3]) + (255,))
    draw.line(edge[: -2], fill=(*INK, 255), width=3 * S, joint="curve")
    return out.resize(SIZE, Image.BOX)


def main() -> None:
    read = lambda name: Image.open(HOME / f"{name}.png").convert("RGBA")
    book = whole(read("ledger")).resize(BOOK, Image.LANCZOS).transpose(Image.FLIP_LEFT_RIGHT)
    thumb = laid(read("pinch_thumb"), THUMB_ROOT, THUMB_AT, THUMB_TURN)
    out = palm(thumb.getpixel(THUMB_AT))
    out.alpha_composite(laid(book, (BOOK[0] / 2, BOOK[1] / 2), BOOK_AT, BOOK_LEAN))
    out.alpha_composite(thumb)
    out.save(HOME / "ledger_hand.png", optimize=True)
    thumb.save(HOME / "ledger_fingers.png", optimize=True)


if __name__ == "__main__":
    main()
