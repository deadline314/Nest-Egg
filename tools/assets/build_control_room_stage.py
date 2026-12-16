"""燈的控制室過場用的螢幕牆與求救面板（BG-120）。

- 螢幕牆：中間的紅色警示不動，其他八格的畫面收成同一個暗青色，一眼先看到警示。
- 求救面板：紅燈的燈罩壓暗，亮的部分交給舞台上一閃一閃的光團，看得出亮滅。
關卡裡的原圖不動，只寫過場專用的 `_stage` 副本。

用法：python tools/assets/build_control_room_stage.py
"""
import colorsys
import pathlib
import shutil

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2]
ART = ROOT / "art/environment/scene_props/control_room"
ALERT_BOX = (233, 143, 408, 265)  # 原圖像素：中間的紅色警示螢幕（含上面的紅色指示條）
SCREEN_HUE = 188 / 360  # 和地圖螢幕同一個青色
SCREEN_SAT = 0.42
SCREEN_DIM = 0.55
LAMP_TOP = 120  # 求救面板上半部才是紅燈（下面的綠燈不動）
LAMP_DIM = 0.42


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
    Image.fromarray(out.round().clip(0, 255).astype(np.uint8), "RGBA").save(ART / "control_room__monitor_wall_stage.png")
    return int(screen.sum())


def sos_panel():
    image = np.asarray(Image.open(ART / "control_room__sos_panel.png").convert("RGBA")).astype(float)
    r, g, b = image[..., 0], image[..., 1], image[..., 2]
    red = (r > 120) & (r > g * 1.8) & (r > b * 1.8)
    red[LAMP_TOP:] = False
    out = image.copy()
    out[red, :3] *= LAMP_DIM
    Image.fromarray(out.round().clip(0, 255).astype(np.uint8), "RGBA").save(ART / "control_room__sos_panel_stage.png")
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
