"""看護張開的手（NE-567）：掌心朝上托著人、平掌貼著。照阿南平放的手的線稿，換成他的膚色、尺寸和手環。
hand_wrap 是從背後環過來、四指扶住上臂的那隻手，從扶著走的目標圖（wrap_source.png，照兩個人的立繪畫的）描下來。

  python art_src/characters/station_carer/open_hand/build.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ART = Path(__file__).resolve().parents[4] / "art/characters"
HOME = ART / "station_carer/parts"
WRIST = 34                    # 來源圖上手環右邊開始才是手
SS = 4
LONG, THICK = 1.0, 1.42      # 他的手比較厚
BAND_X, WRIST_END = 12 * SS, 4 * SS
INK, SKIN, SHADE = (24, 20, 19), (196, 160, 129), (150, 112, 86)
BAND = (43, 40, 39)
WRAP_AXIS = 20.0             # 目標圖上這隻手朝右下斜幾度
WRAP_WRIST = (330, 566)      # 以下都是 wrap_source.png 放大四倍的座標：手腕中心，與沿著墨線外緣描的手
WRAP_SCALE = 20.0 / 18.0
WRAP_BOX = (-1.0, -4.4, 6.0, 4.0)   # 手腕算起的範圍（世界像素）
WRAP = [(300, 420), (392, 488), (440, 468), (490, 454), (532, 460), (578, 478), (622, 498), (647, 512), (651, 532), (640, 552), (612, 562), (640, 584), (664, 604), (679, 630),
        (675, 654), (655, 666), (674, 686), (685, 708), (682, 734), (664, 752), (671, 776), (662, 798), (640, 806), (580, 805), (594, 824), (590, 844), (566, 855), (520, 850),
        (468, 828), (432, 802), (404, 786), (375, 755), (345, 722), (300, 662), (240, 598)]


def recolour(hand: Image.Image) -> Image.Image:
    a = np.asarray(hand).astype(float)
    lum = a[..., :3] @ [0.299, 0.587, 0.114]
    dark, mid, light = 35.0, 105.0, 152.0
    stops = np.array([INK, SHADE, SKIN], float)
    out = np.empty_like(a)
    for c in range(3):
        out[..., c] = np.interp(lum, [dark, mid, light], stops[:, c])
    out[..., 3] = a[..., 3]
    return Image.fromarray(out.clip(0, 255).astype("uint8"), "RGBA")


def light_from_above(hand: Image.Image) -> Image.Image:
    """翻過來以後暗面跑到上面：把膚色鋪平，再沿下緣補一條硬邊陰影；線條不動。"""
    a = np.asarray(hand).astype(float).copy()
    lum = a[..., :3] @ [0.299, 0.587, 0.114]
    solid = a[..., 3] > 128
    flat = solid & (lum > 92)
    a[flat, :3] = SKIN
    top, low = solid.argmax(0).astype(float), solid.shape[0] - 1.0 - solid[::-1].argmax(0)
    soft = lambda edge: np.convolve(np.pad(edge, 20, mode="edge"), np.ones(41) / 41, "valid")
    line = soft(low) - 0.3 * (soft(low) - soft(top))
    a[flat & (np.arange(a.shape[0])[:, None] > line), :3] = SHADE
    return Image.fromarray(a.astype("uint8"), "RGBA")


def ink_edge(hand: Image.Image, wide: int) -> Image.Image:
    """最外圈一律是描邊，不留淺色的雜邊；手腕那一頭是切口，不描。"""
    inner = np.asarray(hand.getchannel("A").point(lambda v: 255 if v > 128 else 0).filter(ImageFilter.MinFilter(wide * 2 + 1))) > 0
    a = np.asarray(hand).copy()
    edge = ~inner
    edge[:, :WRIST_END] = False
    a[edge, :3] = INK
    return Image.fromarray(a, "RGBA")


def band(hand: Image.Image, start: int = BAND_X) -> Image.Image:
    """手腕上那圈黑手環，和平常的手同一條；蓋住手和前臂的接口。"""
    alpha = np.asarray(hand.getchannel("A")) > 128
    rows = np.flatnonzero(alpha[:, start + 5 * SS])
    top, low = rows[0], rows[-1]
    wide, bow = 11 * SS, 3 * SS
    layer = Image.new("RGBA", hand.size, (0, 0, 0, 0))
    t = np.linspace(0, 1, 24)
    side = lambda x: [(x + bow * np.sin(np.pi * v), top - SS + (low - top + 2 * SS) * v) for v in t]
    shape = side(start) + side(start + wide)[::-1]
    d = ImageDraw.Draw(layer)
    d.polygon(shape, fill=(*BAND, 255))
    d.line(shape + shape[:1], fill=(*INK, 255), width=round(1.6 * SS), joint="curve")
    out = hand.copy()
    out.alpha_composite(layer)
    return out


def finish(hand: Image.Image, size) -> Image.Image:
    return band(ink_edge(hand, 4)).resize(size, Image.LANCZOS)


def wrap() -> tuple[Image.Image, tuple[float, float]]:
    """描下來的手轉成朝 +X，手腕在支點上。"""
    src = Image.open(Path(__file__).with_name("wrap_source.png")).convert("RGBA")
    big = src.resize((src.width * 4, src.height * 4), Image.LANCZOS)
    mask = Image.new("L", big.size)
    ImageDraw.Draw(mask).polygon(WRAP, fill=255)
    big.putalpha(mask)
    k = 1.0 / WRAP_SCALE         # 成品（放大 SS 倍）的一像素＝來源（放大四倍）的幾像素
    c, sn = np.cos(np.radians(WRAP_AXIS)) * k, np.sin(np.radians(WRAP_AXIS)) * k
    x0, y0, x1, y1 = (v * 20 * SS for v in WRAP_BOX)
    size = (round(x1 - x0), round(y1 - y0))
    shift = lambda x, y: (WRAP_WRIST[0] + c * x - sn * y, WRAP_WRIST[1] + sn * x + c * y)
    ox, oy = shift(x0, y0)
    hand = big.transform(size, Image.AFFINE, (c, -sn, ox, sn, c, oy), Image.BICUBIC)
    return band(ink_edge(hand, 4), 13 * SS).resize((size[0] // SS, size[1] // SS), Image.LANCZOS), (-x0 / SS, -y0 / SS)


def main() -> None:
    src = Image.open(ART / "thorn_mother/parts/hand_sit.png").convert("RGBA")
    src = src.crop((WRIST, 0, src.width, src.height))
    size = (round(src.width * LONG), round(src.height * THICK))   # 他的手比較厚
    flat = recolour(src.resize((size[0] * SS, size[1] * SS), Image.LANCZOS))
    finish(flat, size).save(HOME / "hand_flat.png", optimize=True)
    finish(light_from_above(flat.transpose(Image.FLIP_TOP_BOTTOM)), size).save(HOME / "hand_open.png", optimize=True)
    hand, pivot = wrap()
    hand.save(HOME / "hand_wrap.png", optimize=True)
    print("hand_wrap", hand.size, "pivot", pivot)


if __name__ == "__main__":
    main()
