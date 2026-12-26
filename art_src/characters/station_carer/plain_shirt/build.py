"""把 generate.py 畫好的素面上衣換進軀幹與骨盆（NE-567）：遠側的袖子不再畫死在身上，近側手臂抬開時看不到舊袖口與切齊的深色塊。

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/station_carer/plain_shirt/build.py

讀 07_refined/torso.png、pelvis.png 與 shirt_s2701.png，寫 overrides/refined/ 的同名檔；遮罩外逐像素不變，之後從 textures 重建。
"""
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
WORK = HERE.parent
SHIRT = "shirt_s2701.png"
NECK_ROW = 214      # 這一列以上是脖子，照原本的


def main() -> None:
    shirt = np.array(Image.open(HERE / SHIRT).convert("RGBA"))
    area = np.array(Image.open(HERE / "mask.png")) > 127
    area[:NECK_ROW] = False
    out = WORK / "overrides/refined"
    out.mkdir(parents=True, exist_ok=True)
    (WORK / "overrides/.gdignore").touch()
    for name in ("torso", "pelvis"):
        part = np.array(Image.open(WORK / f"07_refined/{name}.png").convert("RGBA"))
        rows = np.flatnonzero(part[..., 3].any(axis=1))
        here = area.copy()
        here[:rows[0]] = here[rows[-1] + 1:] = False
        if name == "pelvis":
            here &= np.arange(part.shape[0])[:, None] < 548     # 下襬的墨線與褲子照原本的
        part[here] = shirt[here]
        part[here & (shirt[..., 3] < 128), 3] = 0
        Image.fromarray(part).save(out / f"{name}.png", optimize=True)
        print(f"{name}: {int(here.sum())} px")


if __name__ == "__main__":
    main()
