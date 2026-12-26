"""阿南的小腿與腳（NE-567）：小腿只畫到襪筒，腳和鞋只留在腳那一件，走路時不會有兩層腳；襪跟的米色補丁壓暗到接近襪子，遠看不像缺一塊。

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/thorn_mother/overrides/build.py

讀 07_refined/，寫 overrides/refined/ 的同名檔，之後從 textures 重建。坐姿的鞋由 02_seated/register.py 用同一個 dim_patch。
"""
from pathlib import Path

import numpy as np
from PIL import Image

WORK = Path(__file__).resolve().parents[1]
CUFF_END = 1096         # 襪筒在補丁上面結束的那一列
SOCK = (58, 64, 76)


def dim_patch(foot: np.ndarray) -> np.ndarray:
    """米色的毛線：比襪子亮一點，織紋留著。"""
    out = foot.astype(np.float32)
    red, blue = out[..., 0], out[..., 2]
    share = np.clip((red - blue - 4) / 14, 0, 1)[..., None]
    out[..., :3] = out[..., :3] * (1 - share) + (out[..., :3] * 0.4 + np.array(SOCK, np.float32) * 0.35) * share
    return np.clip(np.round(out), 0, 255).astype(np.uint8)


def main() -> None:
    out = WORK / "overrides/refined"
    out.mkdir(parents=True, exist_ok=True)
    leg = np.array(Image.open(WORK / "07_refined/leg_lower.png").convert("RGBA"))
    solid = np.flatnonzero(leg[CUFF_END - 8, :, 3] > 128)
    middle, half = (solid[0] + solid[-1]) / 2, (solid[-1] - solid[0]) / 2 + 1
    yy, xx = np.mgrid[0:leg.shape[0], 0:leg.shape[1]]
    bow = 8 * (1 - np.clip(np.abs(xx - middle) / half, 0, 1) ** 2)
    leg[yy > CUFF_END - 8 + bow, 3] = 0
    Image.fromarray(leg).save(out / "leg_lower.png", optimize=True)
    foot = np.array(Image.open(WORK / "07_refined/foot.png").convert("RGBA"))
    ankle = yy > CUFF_END - 30      # 褲腳與腳踝的膚色不動
    foot[ankle] = dim_patch(foot)[ankle]
    Image.fromarray(foot).save(out / "foot.png", optimize=True)


if __name__ == "__main__":
    main()
