"""排隊的人撐的長柄傘（ST-92）：把第二章那把傘的傘柄拉長，手握在胸口、傘面還在頭頂上，臉才不會被手擋住。

只拉長傘面下緣到握把之間那一段直的傘柄，傘面、破洞和握把逐像素不變；法線圖一起拉。
  python tools/assets/build_long_umbrella.py
"""
from __future__ import annotations

from pathlib import Path

import cv2
import numpy as np

PROPS = Path(__file__).resolve().parents[2] / "art/environment/scene_props"
SOURCE, OUT = PROPS / "ch2_medic_transport/ch2_medic_transport__broken_umbrella", PROPS / "ch6_ending/long_umbrella"
SHAFT = (160, 206)          # 傘柄上只有直桿的那幾列：水滴已經結束，握把還沒開始
LONGER = 62                 # 多出幾列


def main() -> None:
    for tail in (".png", "_n.png"):
        image = cv2.imdecode(np.fromfile(f"{SOURCE}{tail}", np.uint8), cv2.IMREAD_UNCHANGED)
        top, end = SHAFT
        middle = cv2.resize(image[top:end], (image.shape[1], end - top + LONGER), interpolation=cv2.INTER_LINEAR)
        cv2.imencode(".png", np.vstack([image[:top], middle, image[end:]]), [cv2.IMWRITE_PNG_COMPRESSION, 9])[1].tofile(f"{OUT}{tail}")


if __name__ == "__main__":
    main()
