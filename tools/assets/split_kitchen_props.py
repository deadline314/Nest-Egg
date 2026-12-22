"""把關卡廚房的擺設拆成過場能動的部件（NE-575）：餐桌、兩張椅子、飯碗，和拿走水壺的爐子。

關卡的餐桌連同椅子和碗筷畫在同一張圖，爐子上的水壺也畫死在圖裡。過場裡人要把椅子拉出來坐、把碗推過桌子、把水壺提去裝水，
所以照原圖的像素拆開；沒有重畫，只有被擋住的窄條（桌腳後面的椅面、椅子後面的桌腳、水壺後面的煙囪）用旁邊的像素接起來。
關卡仍用原圖；只有椅背那兩對螢光直條改成木頭色，直接寫回原圖。原圖改了就重跑：python tools/assets/split_kitchen_props.py
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/environment/scene_props/pawnshop_kitchen"
OUT = ROOT / "art/environment/scene_props/pawnshop_kitchen_contacts"

# 以下都是 pawnshop_kitchen__dining_table.png（361×204）的像素；右半邊和左半邊對稱，翻過來用同一組數字。
TABLE_SIZE = (361, 204)
CHAIR_RIGHT = 131                        # 左椅的最右邊
SEAT_TOP, SEAT_BOTTOM = 99, 127          # 椅面到椅面下的橫板
RAILS = ((140, 147), (152, 160))         # 椅腳間的兩根橫木
CHAIR_FRONT_LEG = 110                    # 前椅腳從這裡開始
TABLE_LEG, TABLE_BACK_LEG = (68, 89), (93, 108)
TABLE_LEFT, APRON_BOTTOM = 49, 87
CHAIR_BACK = (4, 42, 18, 82)             # 椅背的直條：左、右、上、下（右椅翻過來量）
SLAT_WOOD = (226, 158, 104)              # 椅背旁邊那兩根木條的亮面
BOWL = (87, 143, 33, 57)                 # 左邊那個碗（不含架在上面的筷子）：左、右、上、下
BOWL_LEFT, COVER_LEFT = 87, 82           # 兩個碗的左緣（右邊那個在翻過來的圖上）
BOWL_OUTLINE = ((0, 0), (55, 0), (51, 8), (43, 16), (39, 18), (38, 22), (17, 22), (16, 18), (12, 16), (4, 8))
BOWL_FOOT = (98, 130, 51)                # 碗底蓋在桌面上的範圍：左、右、桌面後緣
CHOPSTICKS_BOTTOM, CHOPSTICKS_RIGHT = 36, 160
# pawnshop_kitchen__kettle_stove.png（149×228）
KETTLE = (4, 70, 41, 94)                 # 左、右、上、下（爐面後緣）
FIRE = (12, 70, 108, 160)
EMBER = (30, 22, 26)                     # 爐門裡沒有火的暗色
FLAT_NORMAL = (128, 128, 255, 255)
PIPE = (29, 55, 34, 40)                  # 煙囪的左、右，和沒被水壺擋到的一段


def _load(name: str, size: tuple[int, int]) -> np.ndarray:
    image = Image.open(SOURCE / f"{name}.png").convert("RGBA")
    if image.size != size:
        raise SystemExit(f"{name}.png 是 {image.size}，拆圖的座標是照 {size} 量的，要重量")
    return np.asarray(image).astype(np.float32).copy()


def _bridge(pixels: np.ndarray, left: int, right: int, top: int, bottom: int) -> None:
    """[left, right) 這一條用兩側的像素接起來。"""
    a, b = pixels[top:bottom, left - 1:left], pixels[top:bottom, right:right + 1]
    t = np.linspace(0.0, 1.0, right - left + 2)[1:-1][None, :, None]
    pixels[top:bottom, left:right] = a * (1 - t) + b * t


def chair(table: np.ndarray) -> np.ndarray:
    out = table[:, :CHAIR_RIGHT].copy()
    out[:SEAT_TOP, TABLE_LEFT - 7:] = 0
    out[SEAT_TOP:SEAT_TOP + 2, TABLE_LEG[1]:CHAIR_FRONT_LEG] = 0   # 椅面後面的桌腳
    _bridge(out, *TABLE_LEG, SEAT_TOP, SEAT_BOTTOM)
    below = out[SEAT_BOTTOM:, TABLE_LEG[0]:CHAIR_FRONT_LEG]
    below[:] = 0
    for top, bottom in RAILS:            # 橫木從桌腳左邊接到前椅腳
        out[top:bottom, TABLE_LEG[0]:CHAIR_FRONT_LEG] = out[top:bottom, TABLE_LEG[0] - 4:TABLE_LEG[0] - 3]
    return out


def _clear_side(table: np.ndarray) -> None:
    """左半邊只留桌子：拿掉椅子和碗。"""
    table[:, :TABLE_LEFT] = 0
    table[72:, TABLE_LEFT:TABLE_LEG[0] + 1] = 0
    table[SEAT_TOP:, TABLE_LEFT:TABLE_LEG[0] + 2] = 0
    back = table[APRON_BOTTOM + 3:SEAT_TOP - 2, TABLE_BACK_LEG[0]:TABLE_BACK_LEG[1]].mean(axis=0, keepdims=True)
    keep = table[APRON_BOTTOM:180, TABLE_BACK_LEG[0]:TABLE_BACK_LEG[1]].copy()
    table[APRON_BOTTOM:, TABLE_LEG[1] - 1:CHAIR_RIGHT] = 0
    for row in range(keep.shape[0]):
        y = APRON_BOTTOM + row
        hidden = SEAT_TOP - 2 <= y < SEAT_BOTTOM + 1 or any(a - 1 <= y < b + 1 for a, b in RAILS)
        table[y, TABLE_BACK_LEG[0]:TABLE_BACK_LEG[1]] = back[0] if hidden else keep[row]
    table[:CHOPSTICKS_BOTTOM, :CHOPSTICKS_RIGHT] = 0
    table[:47, :BOWL[1] + 1] = 0
    table[:BOWL_FOOT[2], :137] = 0
    _bridge(table, BOWL_FOOT[0], BOWL_FOOT[1], BOWL_FOOT[2], BOWL[3])


def _wood_slats(table: np.ndarray) -> None:
    """椅背的直條原本畫成螢光紫與螢光青，改成旁邊的木頭色；亮暗照原本的筆觸。已經是木頭色就不動。"""
    left, right, top, bottom = CHAIR_BACK
    for side in (table[top:bottom, left:right], table[top:bottom, ::-1][:, left:right]):
        rgb = side[..., :3]
        high, low = rgb.max(axis=2), rgb.min(axis=2)
        neon = (high - low > 24.0) & (rgb[..., 2] > rgb[..., 0] * .8) & (side[..., 3] > 0)
        lit = np.power(high[neon] / 255.0, 1.25)[:, None]
        rgb[neon] = np.array(SLAT_WOOD, np.float32) * lit * .82


def bowl(table: np.ndarray, left: int) -> np.ndarray:
    top, bottom = BOWL[2:]
    out = table[top:bottom, left:left + BOWL[1] - BOWL[0]].copy()
    mask = Image.new("L", (out.shape[1], out.shape[0]))
    ImageDraw.Draw(mask).polygon(BOWL_OUTLINE, fill=255)
    out[..., 3] *= np.asarray(mask) / 255.0
    return out


def stove(source: np.ndarray) -> np.ndarray:
    left, right, top, bottom = KETTLE
    out = source.copy()
    out[top:bottom, left:right] = 0
    out[top:bottom, PIPE[0]:PIPE[1]] = source[PIPE[2]:PIPE[3], PIPE[0]:PIPE[1]].mean(axis=0, keepdims=True)
    return out


def fire(source: np.ndarray) -> np.ndarray:
    """爐門裡的火：左、右、上、下範圍內偏橘的像素。關火時這一層不畫。"""
    left, right, top, bottom = FIRE
    out = np.zeros_like(source)
    window = source[top:bottom, left:right]
    warm = np.clip((window[..., 0] - window[..., 2] - 30.0) / 40.0, 0.0, 1.0)
    out[top:bottom, left:right] = window
    out[top:bottom, left:right, 3] = window[..., 3] * warm
    return out


def _put_out(stove_pixels: np.ndarray, flames: np.ndarray) -> np.ndarray:
    """火的位置換成爐門裡的暗色。"""
    share = flames[..., 3:] / 255.0
    out = stove_pixels.copy()
    out[..., :3] = out[..., :3] * (1 - share) + np.array(EMBER, np.float32) * share
    return out


def _save_with_normal(name: str, pixels: np.ndarray, source: np.ndarray, normal: np.ndarray) -> None:
    """部件和它的法線：沿用原圖那幾個像素的法線，用旁邊像素接起來的窄條當成平的。"""
    _save(name, pixels)
    kept = (np.abs(pixels[..., :3] - source[..., :3]).max(axis=2) < 1.0) & (pixels[..., 3] > 0)
    out = np.where(kept[..., None], normal, np.array(FLAT_NORMAL, np.float32))
    out[..., 3] = 255
    _save(f"{name}_n", out)


def _save(name: str, pixels: np.ndarray) -> None:
    Image.fromarray(np.clip(pixels, 0, 255).round().astype(np.uint8), "RGBA").save(OUT / f"{name}.png")
    print(f"{name}.png {pixels.shape[1]}×{pixels.shape[0]}")


def main() -> None:
    table = _load("pawnshop_kitchen__dining_table", TABLE_SIZE)
    table_normal = _load("pawnshop_kitchen__dining_table_n", TABLE_SIZE)
    _wood_slats(table)
    Image.fromarray(table.round().astype(np.uint8), "RGBA").save(SOURCE / "pawnshop_kitchen__dining_table.png")
    mirrored = table[:, ::-1].copy()
    _save_with_normal("chair_left", chair(table), table[:, :CHAIR_RIGHT], table_normal[:, :CHAIR_RIGHT])
    _save_with_normal("chair_right", chair(mirrored)[:, ::-1], table[:, -CHAIR_RIGHT:], table_normal[:, -CHAIR_RIGHT:])
    _save("meal_bowl", bowl(table, BOWL_LEFT))
    _save("meal_bowl_cover", bowl(mirrored, COVER_LEFT)[:, ::-1])
    bare = table.copy()
    _clear_side(bare)
    bare = bare[:, ::-1].copy()
    _clear_side(bare)
    _save_with_normal("table", bare[:, ::-1], table, table_normal)
    source = _load("pawnshop_kitchen__kettle_stove", (149, 228))
    flames = fire(source)
    _save_with_normal("stove", _put_out(stove(source), flames), source, _load("pawnshop_kitchen__kettle_stove_n", (149, 228)))
    _save("stove_fire", flames)
    _save("stove_fire_glow", fire(_load("pawnshop_kitchen__kettle_stove_glow", (149, 228))))


if __name__ == "__main__":
    main()
