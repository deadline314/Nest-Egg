"""第五章電話亭的暖燈版本（BG-123）：同一座亭子，青色的亭燈與玻璃改成琥珀暖光。

第一、二章的電話亭維持青色，所以另存一份 anchor_phone_booth__phone_booth_warm（貼圖、發光圖、法線），
擺設資料只差燈色。只動偏青的像素：色相轉到琥珀、保留原本的明暗，其他部位（門框、話機、頂蓋）不變。

用法：python tools/assets/build_warm_phone_booth.py
"""
import pathlib

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2]
ART = ROOT / "art/environment/scene_props/anchor_phone_booth"
SRC = "anchor_phone_booth__phone_booth"
DST = "anchor_phone_booth__phone_booth_warm"
WARM = np.array([1.0, 0.72, 0.4])  # 琥珀暖燈（和亭門後那盞壁燈 #ffb468 同一族）


def warm(path: pathlib.Path, out: pathlib.Path) -> int:
    rgba = np.asarray(Image.open(path).convert("RGBA")).astype(float)
    rgb = rgba[..., :3]
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    # 偏青＝綠、藍都明顯比紅高；越青轉得越多，邊緣自然過渡
    cyan = np.clip((np.minimum(g, b) - r - 20.0) / 60.0, 0.0, 1.0)
    value = rgb.max(axis=-1, keepdims=True)
    shifted = value * WARM
    rgba[..., :3] = rgb * (1 - cyan[..., None]) + shifted * cyan[..., None]
    Image.fromarray(rgba.round().clip(0, 255).astype(np.uint8), "RGBA").save(out)
    return int((cyan > 0.5).sum())


def main() -> int:
    for suffix in ("", "_glow"):
        moved = warm(ART / f"{SRC}{suffix}.png", ART / f"{DST}{suffix}.png")
        print(f"{DST}{suffix}.png: {moved} 個偏青像素轉成暖色")
    (ART / f"{DST}_n.png").write_bytes((ART / f"{SRC}_n.png").read_bytes())
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
