"""臀部是一個完整的圓弧、在大腿根收進去，再接大腿下緣微微往下的弧（待看 77）。把曲線寫進 redraw.json 的 retouch 與 pieces，再跑 pose_redraw.py cut。

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/rin_field/poses/crouch/seat.py [--preview=<png>]
可以重跑：自己寫的筆畫都有 "by": "seat"，會先拿掉再寫。
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.interpolate import CubicSpline

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[4] / "tools/comfyui"))
INK = [13, 12, 18]


def curve(points: list, step: float = 2.5) -> list:
    p = np.array(points, float)
    t = np.concatenate([[0], np.cumsum(np.sqrt(np.hypot(*np.diff(p, axis=0).T)))])  # 向心參數，轉急彎時不會甩出去
    n = max(8, int(np.hypot(*np.diff(p, axis=0).T).sum() / step))
    return CubicSpline(t, p)(np.linspace(0, t[-1], n)).round(1).tolist()


# 後腰一路順下來的圓弧，最低點在後面；大腿根只收進去四、五個像素，摺痕淺、過渡長，才不會像掛著一顆球
SEAT = curve([[53.8, 118], [48.5, 137], [45, 155], [45, 171], [49.5, 185], [58, 196.5], [70, 204], [84, 207.5], [98, 207.8], [112, 205.8], [126, 203]])
# 摺線往前上方淺淺地收進大腿裡
CREASE = curve([[117, 204.6], [127, 201], [138, 195.5], [148, 191.5]])
# 近的大腿下緣：從摺線出來微微往下鼓，再往膝窩收
THIGH = curve([[126, 203], [142, 203.4], [160, 204.8], [180, 204.5], [200, 200.5], [220, 193.5], [238, 185], [256, 175]])
# 遠的大腿下緣，從近的大腿後面露出來
FAR = curve([[134, 202], [148, 206.5], [166, 211.5], [188, 215.8], [214, 218.6], [243, 219]])


def marks() -> list:
    low = curve([[45, 176], [58, 190], [80, 199], [104, 197], [126, 194]])  # 原圖在這條線以下是平的，重新上色
    return [
        {"poly": low + SEAT[::-1][:-14], "color": [50, 38, 45], "soft": 5},
        {"poly": curve([[131, 188], [160, 193], [200, 190], [250, 172]]) + THIGH[::-1], "color": [52, 39, 47], "soft": 4},
        {"poly": curve([[44, 160], [52, 180], [68, 198], [90, 200], [112, 197], [126, 194]]) + SEAT[::-1][:-10], "factor": 0.8, "soft": 6},  # 臀下緣的暗面
        {"poly": curve([[45, 176], [55, 194], [70, 200], [90, 203.5], [110, 201.5], [124, 198]]) + SEAT[::-1][:-14], "factor": 0.76, "soft": 3.5},
        {"poly": curve([[131, 191], [160, 197], [190, 196], [220, 187], [254, 171]]) + THIGH[::-1], "factor": 0.74, "soft": 3.5},
        {"poly": curve([[116, 202], [132, 193], [150, 186]]) + curve([[156, 190], [142, 197], [128, 202]]), "factor": 0.86, "soft": 5},  # 摺線前面的影子
        {"poly": THIGH + [[243, 200], [243, 219]] + FAR[::-1], "color": [30, 24, 32], "soft": 1.2},   # 遠的大腿在影子裡
        {"clear": [[30, 120]] + SEAT[:-6] + [[120, 205]] + FAR[1:] + [[216, 222], [196, 238], [170, 250], [30, 250]]},
        {"line": FAR, "width": 2, "color": INK},
        {"line": THIGH, "width": 2, "color": INK},
        {"line": SEAT, "width": 2, "color": INK},
        {"line": CREASE[:-3], "width": 1.2, "color": [24, 19, 26]},
    ]


def is_old_underside(mark: dict) -> bool:
    """這支腳本取代的舊筆畫：平的臀下緣、遠的大腿下緣。"""
    points = next(iter(mark[k] for k in ("poly", "line", "clear") if k in mark))
    return points[0] in ([45.0, 183.0], [120.0, 206.5], [36, 170], [116.0, 206.8], [53.8, 118.0])


def main() -> None:
    path = HERE / "redraw.json"
    recipe = json.loads(path.read_text(encoding="utf8"))
    kept = [m for m in recipe["retouch"] if m.get("by") != "seat" and not is_old_underside(m)]
    recipe["retouch"] = kept + [dict(m, by="seat") for m in marks()]
    recipe["pieces"]["armor_thigh"]["outline"] = [[36, 140], [50, 115], [70, 88], [92, 70], [125, 66], [145, 78], [161, 95], [195, 84], [275, 70], [340, 60], [390, 60], [390, 100],
                                                  [339, 163], [300, 162]] + [[x + 0.6, y + 1.6] for x, y in THIGH[::-1][:-2]] + [[x, y + 1.6] for x, y in SEAT[::-1][3:-12]] + [[40, 176]]
    recipe["pieces"]["leg_back_upper"]["outline"] = [[126, 200], [136, 202]] + [[x, y + 1.6] for x, y in FAR[4:]] + [[300, 240], [330, 227], [351, 217], [375, 206], [375, 178], [340, 160],
                                                     [256, 166], [200, 110], [120, 90], [85, 110], [70, 150], [80, 185]]
    path.write_text(json.dumps(recipe, ensure_ascii=False, indent=1) + "\n", encoding="utf8", newline="\n")
    shown = [a.split("=", 1)[1] for a in sys.argv if a.startswith("--preview=")]
    if shown:
        from pose_redraw import picture, straight
        Image.fromarray(straight(picture(HERE, recipe))).save(shown[0])


if __name__ == "__main__":
    main()
