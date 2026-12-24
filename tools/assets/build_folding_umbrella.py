"""灰衣人收傘的中間幾格（NE-531）：傘骨長度不變、繞著傘頂往下收，由撐開的黑傘那張圖算出來，不另外畫。
用法：python tools/assets/build_folding_umbrella.py [輸出夾]"""
from pathlib import Path
import sys

import numpy as np
from PIL import Image

from qwen_matte import normal_map

PROPS = Path(__file__).resolve().parents[2] / 'art/environment/scene_props'
SOURCE = PROPS / 'suo_boat/suo_boat__boat_umbrella.png'
NAME = 'rooftop__folding_umbrella_%d'
FRAMES = (0.8, 0.52, 0.27)     # 傘面還剩多寬
APEX = (161.0, 20.0)           # 傘頂
RIB = 161.0                    # 傘骨長
SHAFT = slice(154, 170)
TIP = slice(152, 171)          # 傘尖那根頂針，不跟著傘布變窄
SHAFT_TOP, BOTTOM = 62, 188    # 傘柄從傘布下緣露出來的地方；以下是綁在船上的木樁，不要
HEIGHT = 256
SHAFT_END = 248                # 收起來時傘布垂到握把上方，傘柄要露出來才有地方握：用原本的傘柄往下接
CAP = 8                        # 傘柄最下面那圈收尾
HEM_X, HEM_Y = (4, 91, 161, 247, 322), (87, 66, 62, 68, 84)   # 外側傘布的下緣（內側那面收起來就看不到了）


def fold(source: np.ndarray, width: float) -> np.ndarray:
    """width：傘面剩下的寬度比例。每一欄從傘面上緣到下緣，離傘頂越遠的地方垂得越低。"""
    drop = RIB * np.sqrt(1.0 - width * width)
    out = np.zeros((HEIGHT, source.shape[1], 4))
    out[SHAFT_TOP:BOTTOM - CAP, SHAFT] = source[SHAFT_TOP:BOTTOM - CAP, SHAFT]
    out[BOTTOM - CAP:SHAFT_END - CAP, SHAFT] = source[BOTTOM - CAP - 4, SHAFT]
    out[SHAFT_END - CAP:SHAFT_END, SHAFT] = source[BOTTOM - CAP:BOTTOM, SHAFT]
    rows = np.arange(source.shape[0], dtype=float)
    for x in range(source.shape[1]):
        from_x = APEX[0] + (x - APEX[0]) / width
        if not HEM_X[0] <= from_x <= HEM_X[-1]:
            continue
        left = int(from_x)
        column = source[:, left] * (left + 1 - from_x) + source[:, left + 1] * (from_x - left)
        hem = np.interp(from_x, HEM_X, HEM_Y)
        solid = np.nonzero(column[:, 3] > 0.5)[0]
        top = max(float(solid[0]), APEX[1])
        if top >= hem:
            continue
        near = min(1.0, abs(from_x - APEX[0]) / RIB)
        lands = np.array([top + near * drop, hem + drop])
        y = np.arange(int(np.ceil(lands[0])), min(HEIGHT, int(lands[1]) + 1))
        back = np.interp(y, lands, [top, hem])
        cloth = np.stack([np.interp(back, rows, column[:, c]) for c in range(4)], axis=1)
        out[y, x] = cloth + out[y, x] * (1.0 - cloth[:, 3:])
    out[:int(APEX[1]) + 1, TIP] = source[:int(APEX[1]) + 1, TIP]
    out[..., :3] /= np.maximum(out[..., 3:], 1e-3)
    return out.clip(0.0, 1.0)


def main(folder: Path) -> None:
    source = np.array(Image.open(SOURCE).convert('RGBA')).astype(np.float32)[:BOTTOM] / 255.0
    source[..., :3] *= source[..., 3:]
    for i, width in enumerate(FRAMES, 1):
        frame = fold(source, width).astype(np.float32)
        for suffix, image in (('', frame), ('_n', normal_map(frame))):
            Image.fromarray((image * 255).round().astype('uint8')).save(folder / (NAME % i + suffix + '.png'))
    print('wrote', len(FRAMES), 'frames to', folder)


if __name__ == '__main__':
    main(Path(sys.argv[1]) if len(sys.argv) > 1 else PROPS / 'rooftop')
