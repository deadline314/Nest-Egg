"""阿南站著時的褲管和手（NE-567）：褲管放長到蓋住鞋口；張開的手去掉手環，手環只留前臂上那一條。

    python art_src/characters/thorn_mother/03_standing/build.py

從 textures 重建之後再跑一次。leg_lower_src.png 是放長之前的遊戲貼圖。
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
SKIN = HERE.parents[3] / "art/characters/thorn_mother"
INK, SHADE = (24, 29, 28), (108, 124, 118)
KEEP, HEM = 62, 148          # 這一列以上照舊；這一列以下是反摺的褲腳，整段往下移
LONGER = 90
HAND_FROM, WRIST = 24, (40, 28)  # 手環右邊才是手；手腕的摺痕、手腕中間
HAND_SCALE = 1.1             # 和前臂接得上的粗細
S = 4


def longer_leg() -> Image.Image:
    a = np.array(Image.open(HERE / "leg_lower_src.png").convert("RGBA"))
    r, g, b = (a[..., c].astype(int) for c in range(3))
    cloth = (a[..., 3] > 128) & (g >= r) & (g >= b) & (g > 95)
    low = np.array([np.flatnonzero(col)[-1] if col.any() else 0 for col in cloth.T])
    rows = np.arange(a.shape[0])[:, None]
    a[(rows > low + 3) & (rows > HEM), 3] = 0
    edge = (rows > low) & (rows <= low + 3) & (rows > HEM) & (a[..., 3] > 0)
    a[edge, :3] = INK
    leg = Image.fromarray(a)
    w, hem = leg.width, int(low.max()) + 4
    out = Image.new("RGBA", (w, hem + LONGER))
    out.paste(leg.crop((0, 0, w, KEEP)), (0, 0))
    out.paste(leg.crop((0, KEEP, w, HEM)).resize((w, HEM - KEEP + LONGER), Image.BICUBIC), (0, KEEP))
    out.paste(leg.crop((0, HEM, w, hem)), (0, HEM + LONGER))
    # 布堆在鞋面上：前面壓出兩道摺，後面一道
    big = Image.new("RGBA", (w * S, out.height * S))
    d = ImageDraw.Draw(big)
    y = HEM + LONGER
    for shape in ([(112, y - 30), (92, y - 22), (70, y - 20), (90, y - 15), (111, y - 20)], [(10, y - 44), (30, y - 34), (48, y - 32), (30, y - 27), (9, y - 33)]):
        d.polygon([(x * S, v * S) for x, v in shape], fill=(*SHADE, 255))
    for line in ([(114, y - 31), (92, y - 23), (69, y - 20)], [(9, y - 45), (30, y - 35), (49, y - 32)], [(112, y - 58), (98, y - 50), (84, y - 48)]):
        d.line([(x * S, v * S) for x, v in line], fill=(*INK, 230), width=5, joint="curve")
    folds = np.array(big.resize(out.size, Image.LANCZOS))
    folds[..., 3] = np.minimum(folds[..., 3], np.array(out)[..., 3])
    out.alpha_composite(Image.fromarray(folds))
    return out


def open_hand() -> tuple[Image.Image, list]:
    hand = Image.open(SKIN / "parts/hand_sit.png").convert("RGBA")
    hand = hand.crop((HAND_FROM, 0, *hand.size))
    size = (round(hand.width * HAND_SCALE), round(hand.height * HAND_SCALE))
    return hand.resize(size, Image.LANCZOS), [round((WRIST[0] - HAND_FROM) * HAND_SCALE, 2), round(WRIST[1] * HAND_SCALE, 2)]


def main() -> None:
    path = SKIN / "character.json"
    data = json.loads(path.read_text(encoding="utf-8"))
    parts = data["textures"]
    leg = longer_leg()
    leg.save(SKIN / "parts/leg_lower.png", optimize=True)
    parts["leg_lower"]["size"] = list(leg.size)
    hand, pivot = open_hand()
    hand.save(SKIN / "parts/hand_open.png", optimize=True)
    parts["hand_open"] = {"file": "parts/hand_open.png", "size": list(hand.size), "pivot": pivot, "note": "由 art_src/characters/thorn_mother/03_standing/build.py 從 hand_sit 切出"}
    for part in data["parts"]:
        if part["name"] in ("hand_front", "hand_back"):
            part["grip_texture"], part["grip_offset"] = "hand_open", [4.2, 1.5]
        if part["name"] in ("foot_front", "foot_back"):
            part["z"] = {"foot_front": 2, "foot_back": -6}[part["name"]]   # 褲腳在鞋子外面
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
