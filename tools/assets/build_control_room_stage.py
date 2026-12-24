"""燈的控制室過場用的螢幕牆與求救面板（BG-120）。

- 螢幕牆：中間的紅色警示不動，其他八格的畫面收成同一個暗青色，一眼先看到警示；兩格清單上像字的亂點換成橫線。
- 求救面板：紅燈的燈罩壓暗，亮的部分交給舞台上一閃一閃的光團，看得出亮滅。
- 面板的小螢幕：清空後畫一支響著的聽筒（關卡裡的面板只有它）；過場副本的聽筒往上靠，下面那行字由遊戲照語言寫（ch6_control_station.py）。
螢幕牆的原圖不動，過場專用的寫成 `_stage` 副本。可以重複跑。

用法：python tools/assets/build_control_room_stage.py
"""
import colorsys
import pathlib
import shutil

import numpy as np
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parents[2]
ART = ROOT / "art/environment/scene_props/control_room"
ALERT_BOX = (233, 143, 408, 265)  # 原圖像素：中間的紅色警示螢幕（含上面的紅色指示條）
SCREEN_HUE = 188 / 360  # 和地圖螢幕同一個青色
SCREEN_SAT = 0.42
SCREEN_DIM = 0.55
LAMP_TOP = 120  # 求救面板上半部才是紅燈（下面的綠燈不動）
LAMP_DIM = 0.42
SCREEN = (41, 98, 79, 121)       # 求救面板小螢幕的亮面（原圖像素）
BLANK_ROWS = (103, 116)          # 圖示只畫在這幾列裡；上下兩列沒有畫過東西，清空時從它們內插
LISTS = (  # 兩格通訊清單：範圍（x0, y0, x1, y1）、各列中線、各欄（x、最長幾格）。原圖的字是一團亂點，讀不出來又像字
    ((451, 180, 580, 249), (189, 198, 207, 215, 222, 230, 238, 245), ((457, 2), (471, 7), (506, 9), (560, 9))),
    ((256, 297, 387, 361), (304, 311, 319, 327, 335, 342, 350, 358), ((260, 5), (269, 2), (284, 8), (326, 8), (369, 11))),
)
LIST_INK = (74, 128, 138)
HANDSET = (32, 30, 38)
HANDSET_SIZE = 12


def _hsv(rgb):
    return np.vectorize(colorsys.rgb_to_hsv, otypes=[float, float, float])(*(rgb[..., i] / 255.0 for i in range(3)))


def _rgb(h, s, v):
    r, g, b = np.vectorize(colorsys.hsv_to_rgb, otypes=[float, float, float])(h, s, v)
    return np.stack([r, g, b], axis=-1) * 255.0


def monitor_wall():
    image = np.asarray(Image.open(ART / "control_room__monitor_wall.png").convert("RGBA")).astype(float)
    h, s, v = _hsv(image[..., :3])
    screen = (s > 0.3) & (v > 0.2) & (image[..., 3] > 0)
    x0, y0, x1, y1 = ALERT_BOX
    screen[y0:y1, x0:x1] = False
    out = image.copy()
    out[..., :3] = np.where(screen[..., None], _rgb(np.full_like(h, SCREEN_HUE), np.minimum(s, SCREEN_SAT), v * SCREEN_DIM), image[..., :3])
    for (left, top, right, bottom), rows, columns in LISTS:
        patch = out[top:bottom, left:right, :3]
        quiet = np.median(patch, axis=1, keepdims=True)  # 每一列自己的底色：格線留著，亂點蓋掉
        patch[:] = np.where((patch - quiet).max(axis=2, keepdims=True) > 7, quiet, patch)
        for row, y in enumerate(rows):
            for column, (x, longest) in enumerate(columns):
                length = longest if longest < 4 else longest - (row * 3 + column * 2) % 4  # 長短不一才像清單
                out[y:y + 2, x:x + length, :3] = LIST_INK
    Image.fromarray(out.round().clip(0, 255).astype(np.uint8), "RGBA").save(ART / "control_room__monitor_wall_stage.png")
    return int(screen.sum())


def _clear_screen(image):
    """把小螢幕中間幾列改成上下兩列的內插（圖和法線都用同一招）。"""
    x0, _, x1, _ = SCREEN
    top, bottom = BLANK_ROWS
    above, below = image[top - 1, x0:x1].copy(), image[bottom, x0:x1].copy()
    for row in range(top, bottom):
        t = (row - top + 1) / (bottom - top + 1)
        image[row, x0:x1] = above * (1 - t) + below * t


def _draw_handset(image, centre_y):
    """斜放的話筒和兩道鈴聲弧線；放大 16 倍畫再縮回來。"""
    big = 16
    side = HANDSET_SIZE * big
    mask = Image.new("L", (side, side), 0)
    draw = ImageDraw.Draw(mask)
    u = side / 24
    draw.arc((3 * u, -9 * u, 33 * u, 21 * u), 97, 173, fill=255, width=round(4.2 * u))         # 握把
    for x, y, angle in ((5.6, 6.4, 10), (17.6, 18.4, -100)):                                   # 聽的那頭、說的那頭
        cup = Image.new("L", (side, side), 0)
        ImageDraw.Draw(cup).rounded_rectangle((x * u - 3.6 * u, y * u - 3.6 * u, x * u + 3.6 * u, y * u + 3.6 * u), 1.6 * u, fill=255)
        mask.paste(255, mask=cup.rotate(angle, center=(x * u, y * u)))
    for r in (5, 9):                                                                           # 鈴聲
        draw.arc((13 * u - r * u, 11 * u - r * u, 13 * u + r * u, 11 * u + r * u), -80, -10, fill=255, width=round(2 * u))
    small = np.asarray(mask.resize((HANDSET_SIZE, HANDSET_SIZE), Image.BOX)).astype(float)[..., None] / 255
    x0 = (SCREEN[0] + SCREEN[2] - HANDSET_SIZE) // 2
    y0 = round(centre_y - HANDSET_SIZE / 2)
    area = image[y0:y0 + HANDSET_SIZE, x0:x0 + HANDSET_SIZE, :3]
    area[:] = area * (1 - small) + np.array(HANDSET, float) * small


def _save(image, name):
    Image.fromarray(image.round().clip(0, 255).astype(np.uint8), "RGBA").save(ART / name)


def sos_panel():
    path = ART / "control_room__sos_panel.png"
    image = np.asarray(Image.open(path).convert("RGBA")).astype(float)
    _clear_screen(image)
    blank = image.copy()
    _draw_handset(image, (BLANK_ROWS[0] + BLANK_ROWS[1]) / 2)
    _save(image, path.name)
    normal = np.asarray(Image.open(ART / "control_room__sos_panel_n.png").convert("RGBA")).astype(float)
    _clear_screen(normal)
    _save(normal, "control_room__sos_panel_n.png")
    image = blank
    _draw_handset(image, SCREEN[1] + HANDSET_SIZE / 2 + 1)
    r, g, b = image[..., 0], image[..., 1], image[..., 2]
    red = (r > 120) & (r > g * 1.8) & (r > b * 1.8)
    red[LAMP_TOP:] = False
    out = image.copy()
    out[red, :3] *= LAMP_DIM
    _save(out, "control_room__sos_panel_stage.png")
    ys, xs = np.nonzero(red)
    return (round(xs.mean(), 1), round(ys.mean(), 1)) if len(xs) else None


def main() -> int:
    print("monitor wall: recoloured pixels", monitor_wall())
    print("sos panel: red lamp centre", sos_panel())
    # 求救面板的外殼照實際的光，外形沒變，法線沿用原圖的（螢幕牆自己發光，不用法線）
    shutil.copyfile(ART / "control_room__sos_panel_n.png", ART / "control_room__sos_panel_stage_n.png")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
