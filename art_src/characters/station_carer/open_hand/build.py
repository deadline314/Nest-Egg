"""看護張開的手（NE-567）：掌心朝上托著人、平掌貼在背上。照阿南平放的手的線稿，換成他的膚色、尺寸和手環。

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


def band(hand: Image.Image) -> Image.Image:
    """手腕上那圈黑手環，和平常的手同一條；蓋住手和前臂的接口。"""
    alpha = np.asarray(hand.getchannel("A")) > 128
    rows = np.flatnonzero(alpha[:, BAND_X + 5 * SS])
    top, low = rows[0], rows[-1]
    wide, bow = 11 * SS, 3 * SS
    layer = Image.new("RGBA", hand.size, (0, 0, 0, 0))
    t = np.linspace(0, 1, 24)
    side = lambda x: [(x + bow * np.sin(np.pi * v), top - SS + (low - top + 2 * SS) * v) for v in t]
    shape = side(BAND_X) + side(BAND_X + wide)[::-1]
    d = ImageDraw.Draw(layer)
    d.polygon(shape, fill=(*BAND, 255))
    d.line(shape + shape[:1], fill=(*INK, 255), width=round(1.6 * SS), joint="curve")
    out = hand.copy()
    out.alpha_composite(layer)
    return out


def finish(hand: Image.Image, size) -> Image.Image:
    return band(ink_edge(hand, 4)).resize(size, Image.LANCZOS)


def main() -> None:
    src = Image.open(ART / "thorn_mother/parts/hand_sit.png").convert("RGBA")
    src = src.crop((WRIST, 0, src.width, src.height))
    size = (round(src.width * LONG), round(src.height * THICK))   # 他的手比較厚
    flat = recolour(src.resize((size[0] * SS, size[1] * SS), Image.LANCZOS))
    finish(flat, size).save(HOME / "hand_flat.png", optimize=True)
    finish(light_from_above(flat.transpose(Image.FLIP_TOP_BOTTOM)), size).save(HOME / "hand_open.png", optimize=True)


if __name__ == "__main__":
    main()
