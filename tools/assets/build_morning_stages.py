"""早上版的天台（BG-118）：從夜景的畫推出來，格局、家具、物件一格不動，只換光和窗外；另外出廚房水缸的低彩度副本。

天台：夜空換成陰雨的灰白天，遠處樓群退進雨霧、窗燈關掉，近處屋頂照白天的灰。
當舖店面與廚房的過場改用關卡照下來的背景（NE-575），原本推早上版的那兩段已經拿掉；
scenes/pawnshop_front_morning.webp 留著當估價小遊戲背景的來源圖。

用法：python tools/assets/build_morning_stages.py
"""
import pathlib

import numpy as np
from PIL import Image, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[2]
SCENES = ROOT / "art/environment/scenes"


def _luma(rgb: np.ndarray) -> np.ndarray:
    return rgb @ np.array([0.299, 0.587, 0.114])


def _save(rgb: np.ndarray, name: str) -> None:
    out = SCENES / name
    image = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8))
    if out.suffix == ".png":
        image.save(out, optimize=True)
    else:
        image.save(out, quality=92, method=6)
    print(out.relative_to(ROOT))


ROOF_HORIZON = 300   # 遠樓群頂端以上是天
ROOF_NEAR = 470      # 這一列以下是近處的女兒牆與屋頂
# 在遠景高度但其實是近處的東西：不加霧（樓梯間、晾衣繩、水塔；原圖像素）
ROOF_NEAR_BOXES = ((0, 40, 236, 560), (566, 360, 690, 480), (1314, 300, 1474, 590))
FOG = np.array([168.0, 175.0, 183.0])


def _lights_off(rgb: np.ndarray, top: int, bottom: int) -> np.ndarray:
    """遠樓的亮窗與塔頂的燈關掉：比附近中位數亮一截的小點換成附近的中位數。"""
    band = Image.fromarray(rgb[top:bottom].clip(0, 255).astype(np.uint8))
    median = np.asarray(band.filter(ImageFilter.MedianFilter(15)), np.float32)
    part = rgb[top:bottom]
    lit = (_luma(part) - _luma(median) > 12.0)[..., None]
    out = rgb.copy()
    out[top:bottom] = np.where(lit, median, part)
    return out


def _near_mask(rgb: np.ndarray) -> np.ndarray:
    """近處物件的剪影：框內和同一列背景（列中位數）差很多的像素。框只限定範圍，邊緣跟著物件走。"""
    boxes = Image.new("L", (rgb.shape[1], rgb.shape[0]), 0)
    for box in ROOF_NEAR_BOXES:
        boxes.paste(255, box)
    row = np.median(rgb, axis=1, keepdims=True)
    diff = np.abs(rgb - row).sum(axis=2)
    shape = Image.fromarray((np.clip((diff - 30.0) / 30.0, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3))
    boxes = boxes.filter(ImageFilter.GaussianBlur(10))
    mask = np.asarray(shape.filter(ImageFilter.GaussianBlur(1.5)), np.float32) * np.asarray(boxes, np.float32) / 255.0 / 255.0
    return mask[..., None]


def rooftop() -> None:
    """夜裡藍色的天台換成陰雨的早上：天是灰白、遠樓退進雨霧、近處是濕的灰色水泥；格局不動。
    夜裡的藍拿掉，水塔的鏽色、樓梯間門口的暖光留著。"""
    rgb = np.asarray(Image.open(SCENES / "rooftop.webp").convert("RGB"), np.float32)
    near = _near_mask(rgb)
    rgb = rgb * near + _lights_off(rgb, 0, ROOF_NEAR) * (1.0 - near)
    luma = _luma(rgb)[..., None]
    blue = (rgb[..., 2:3] > rgb[..., 0:1] + 8.0)
    gray = luma + (rgb - luma) * np.where(blue, 0.18, 0.7)
    lifted = 34.0 + gray * 1.2
    lifted = lifted * np.array([0.97, 0.99, 1.03])               # 留一點冷
    ys = np.arange(rgb.shape[0], dtype=np.float32)[:, None, None]
    haze = np.where(ys < ROOF_HORIZON, 0.62,                     # 天：霧色，留雲的起伏
                    np.where(ys < ROOF_NEAR, 0.62 - (ys - ROOF_HORIZON) / (ROOF_NEAR - ROOF_HORIZON) * 0.2, 0.08))
    haze = haze * (1.0 - near * 0.85)
    out = lifted + (FOG - lifted) * haze
    # 霧裡不會有比天還亮的東西（夜裡發光的塔）：天與遠樓壓到霧色多一點為止
    ceiling = float(_luma(FOG[None, :])[0]) + 12.0
    over = np.clip(_luma(out) - ceiling, 0, None)[..., None] * (ys < ROOF_NEAR) * (1.0 - near)
    out = out - over
    # 提亮後樓梯間門口那盞燈會爆白：200 以上壓成肩膀，白天的燈不該比天亮
    out = np.where(out > 200.0, 200.0 + (out - 200.0) * 0.35, out)
    _save(out, "rooftop_morning.webp")


URN_DIR = ROOT / "art/environment/scene_props/pawnshop_kitchen_contacts"
URN_GLAZE_BOTTOM = 770  # 圖集裡水缸缸身的下緣；再往下是木架（不動）


def quiet_urn() -> None:
    """廚房紅水缸退到和牆同一階（過場舞台專用的副本，原圖集不動）：只把缸身紅釉的彩度減半、亮度降一點，
    木架、銅龍頭、紙牌不動。法線圖照抄。"""
    image = Image.open(URN_DIR / "urn_atlas.png").convert("RGBA")
    hsv = np.asarray(image.convert("RGB").convert("HSV"), np.float32)
    hue, sat, val = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    glaze = (hue <= 32 / 360 * 255) & (sat > 0.35 * 255)
    ys = np.arange(hsv.shape[0])[:, None]
    fade = np.clip((URN_GLAZE_BOTTOM - ys) / 24.0, 0.0, 1.0)
    weight = glaze * fade
    hsv[..., 1] = sat * (1.0 - 0.5 * weight)
    hsv[..., 2] = val * (1.0 - 0.18 * weight)
    rgb = Image.fromarray(hsv.clip(0, 255).astype(np.uint8), "HSV").convert("RGB")
    rgb.putalpha(image.getchannel("A"))
    rgb.save(URN_DIR / "urn_atlas_quiet.png", optimize=True)
    Image.open(URN_DIR / "urn_atlas_n.png").save(URN_DIR / "urn_atlas_quiet_n.png", optimize=True)
    print((URN_DIR / "urn_atlas_quiet.png").relative_to(ROOT))


def main() -> int:
    quiet_urn()
    rooftop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
