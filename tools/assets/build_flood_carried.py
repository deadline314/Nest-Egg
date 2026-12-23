"""洪水那一夜揹在老K背上的凜（ST-84）：把一張側面圖切成身體、頭、上臂、前臂、腿五件，讓她能夾在他身體前後。

來源 assets_src/generated/flood_memory_carried.webp：原本坐著縮手的那張（art/environment/stages/flood_memory_child.png）
放進 768×960 的灰底，用 Qwen 遮罩只重畫近側的手臂（種子 5071），其他地方是原圖。
五件都用同一個畫布、縮成三分之一輸出（環境圖不做 mipmap，4K 時剛好一比一）；轉軸和手掌托的地方寫在 game/cutscene/play/piggyback.gd，用輸出圖的像素。

  python tools/assets/build_flood_carried.py
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets_src/generated/flood_memory_carried.webp"
CHILD = ROOT / "art/environment/stages/flood_memory_child.png"
OUT = ROOT / "art/environment/stages/flood_memory_carried__%s.png"
CHILD_AT = (60, 40)          # 原圖放在來源畫布的哪裡
INK = (12, 15, 18)
SKIN = (222, 190, 170)
CLOTH = (60, 75, 84)
LINE = 5                     # 補的輪廓線多粗（來源像素）

HOOD = [(240, 150), (262, 200), (288, 222), (342, 236), (362, 262), (374, 286), (400, 284), (424, 300), (470, 300), (560, 160), (420, 20), (280, 30)]
HOOD_ROOT = 175              # 身體那一件留到兜帽的哪一列，頭晃的時候後面不會空
SLEEVE = [(262, 318), (268, 280), (296, 248), (330, 240), (352, 262), (372, 306), (396, 346), (412, 384), (508, 548), (504, 574), (452, 592), (440, 556), (398, 506), (352, 452), (318, 404), (296, 352)]
HAND = [(456, 580), (500, 566), (522, 610), (506, 684), (464, 682)]
ELBOW = (376, 412)
ELBOW_RADIUS = 46
TROUSERS = [(352, 512), (322, 522), (300, 552), (290, 600), (300, 650), (280, 690), (276, 716), (262, 860), (264, 900), (400, 914), (410, 884), (366, 846), (358, 800), (364, 722), (384, 716), (398, 690), (396, 640), (424, 600), (432, 560), (418, 530), (390, 514)]


LEG_SHIFT = (96, -36)        # 腿往前夾到他的腰側；原圖的腿在她身體前面不夠遠
THIGH = [(352, 511), (222, 556), (166, 652), (196, 668), (300, 664), (380, 600), (380, 520)]   # 往後接到她的衣襬底下（衣襬線往回移 LEG_SHIFT）
THIGH_SHADE = [(196, 668), (300, 664), (330, 640), (250, 640), (178, 634), (166, 652)]
THIGH_FOLDS = [[(236, 566), (276, 590), (300, 594)], [(212, 604), (258, 622), (290, 622)]]
TROUSER, TROUSER_DARK = (66, 60, 64), (43, 38, 42)


def _with_thigh(leg: np.ndarray) -> np.ndarray:
    """大腿往後補一段，再把整條腿往前移。"""
    height, width = leg.shape[:2]
    thigh = Image.new("RGBA", (width, height))
    pen = ImageDraw.Draw(thigh)
    pen.polygon(THIGH, fill=(*TROUSER, 255))
    pen.polygon(THIGH_SHADE, fill=(*TROUSER_DARK, 255))
    for fold in THIGH_FOLDS:
        pen.line(fold, fill=(*TROUSER_DARK, 255), width=5, joint="curve")
    pen.line([THIGH[1], THIGH[0]], fill=(*INK, 255), width=LINE)
    pen.line([THIGH[2], THIGH[3], THIGH[4]], fill=(*INK, 255), width=LINE, joint="curve")
    thigh.alpha_composite(Image.fromarray(leg))
    moved = Image.new("RGBA", (width, height))
    moved.alpha_composite(thigh.crop((0, -LEG_SHIFT[1], width - LEG_SHIFT[0], height)), (LEG_SHIFT[0], 0))
    return np.array(moved)


def _inside(size: tuple[int, int], polygon: list[tuple[int, int]]) -> np.ndarray:
    area = Image.new("L", size)
    ImageDraw.Draw(area).polygon(polygon, fill=255)
    return np.array(area) > 0


def _piece(picture: np.ndarray, area: np.ndarray, outlined: np.ndarray | None = None) -> np.ndarray:
    """area 裡的像素；outlined 是要自己補輪廓線的範圍（切口、來源鋸齒的地方）。"""
    piece = picture.copy()
    piece[~area] = 0
    if outlined is not None:
        rim = area & ~ndimage.binary_erosion(area, iterations=LINE) & outlined
        piece[rim, :3] = INK
    return piece


def build() -> None:
    drawn = np.array(Image.open(SOURCE).convert("RGBA"))
    height, width = drawn.shape[:2]
    size = (width, height)
    child = Image.new("RGBA", size)
    child.alpha_composite(Image.open(CHILD).convert("RGBA"), CHILD_AT)
    whole = np.array(child)                       # 原圖有乾淨的透明邊緣
    solid = whole[:, :, 3] > 0
    sleeve, hand = _inside(size, SLEEVE), _inside(size, HAND)
    background = np.abs(drawn[:, :, :3].astype(int) - np.array([203, 207, 212])).max(axis=2) < 26
    hand &= ~background & ~sleeve
    hand = ndimage.binary_erosion(ndimage.binary_opening(hand, iterations=2), iterations=1)
    skin = drawn[:, :, :3].astype(int)
    grey = hand & (skin[:, :, 0] - skin[:, :, 2] < 22) & (skin.min(axis=2) > 90)   # 邊緣混到的灰底換回膚色
    drawn[grey, :3] = SKIN
    drawn[hand, :3] = (drawn[hand, :3] * 0.86).astype(np.uint8)                       # 夜裡、昏過去的人
    ring = ndimage.binary_dilation(hand, iterations=3) & ~hand & ~sleeve
    drawn[ring, :3] = INK
    hand |= ring
    drawn[:, :, 3] = 255
    # 袖子左緣有一段重畫時沒接好的白色鋸齒，換回雨衣的顏色
    pale = sleeve & (drawn[:, :, :3].min(axis=2) > 64)
    drawn[ndimage.binary_dilation(pale, iterations=4) & sleeve & (drawn[:, :, :3].max(axis=2) > 66), :3] = CLOTH

    # 身體：手臂底下用旁邊的雨衣補平，手臂稍微動不會露出洞
    torso_edge = [(330, 300), (338, 420), (318, 500), (322, 524), (250, 470), (240, 300)]
    body_area = solid & ~_inside(size, [(338, 300), (470, 250), (560, 330), (540, 700), (440, 520), (338, 500)])
    body = whole.copy()
    body[~body_area] = 0
    patch = _inside(size, torso_edge) & body_area
    body[patch, :3] = CLOTH
    hood = _inside(size, HOOD) & solid
    rows = np.arange(height)[:, None]
    body[hood & (rows < HOOD_ROOT)] = 0
    leg_area = _inside(size, TROUSERS) & solid
    body[leg_area | (solid & (rows > 700) & (np.arange(width)[None, :] > 255))] = 0

    away = np.hypot(np.arange(width)[None, :] - ELBOW[0], rows - ELBOW[1])
    axis = np.array([0.62, 0.78])                 # 手臂從肩膀往手的方向
    along = (np.arange(width)[None, :] - ELBOW[0]) * axis[0] + (rows - ELBOW[1]) * axis[1]
    near = away < ELBOW_RADIUS
    ragged = rows > 400
    pieces = {
        "body": body,
        "head": _piece(whole, hood),
        "arm": _piece(drawn, sleeve & ((along < 0) | near), sleeve),
        "forearm": _piece(drawn, (sleeve & ((along > 0) | near)) | hand, sleeve & ragged),
        "leg": _with_thigh(_piece(whole, leg_area, leg_area & (rows > 690))),
    }
    for name, piece in pieces.items():
        labels, count = ndimage.label(piece[:, :, 3] > 0)          # 切剩的碎片丟掉，只留最大的一塊
        if count > 1:
            piece[labels != 1 + np.argmax(np.bincount(labels.ravel())[1:])] = 0
        small = Image.fromarray(piece).convert("RGBa").resize((width // 3, height // 3), Image.LANCZOS).convert("RGBA")
        small.save(str(OUT) % name, optimize=True)
        print(name, small.getbbox())


if __name__ == "__main__":
    build()
