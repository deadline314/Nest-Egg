"""spec.neck_trim (cut_layers.trim_neck): offline, no model, no GPU.

    D:/ComfyUI/.venv/Scripts/python.exe tools/comfyui/test_neck_trim.py
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from cut_layers import trim_neck  # noqa: E402


def layer(*boxes) -> np.ndarray:
    out = np.zeros((200, 200, 4), np.uint8)
    for x0, y0, x1, y1 in boxes:
        out[y0:y1, x0:x1] = (180, 140, 120, 255)
    return out


def main() -> None:
    head = layer((60, 20, 150, 100))
    neck = (85, 100, 115, 130)
    collar = (70, 130, 130, 200)
    disc = (65, 60, 145, 100)  # what refine.underlap paints under the head: reaches past the throat (x 114) and the nape (x 85)
    base, torso = layer((60, 20, 150, 100), neck, collar), layer(disc, neck, collar)
    joints = {"neck": [100, 100], "head_top": [100, 20]}
    out = np.array(trim_neck(Image.fromarray(torso), Image.fromarray(head), Image.fromarray(base), joints))
    assert (out[100:] == torso[100:]).all(), "pixels that show at rest must not change"
    assert (out[62:100, 86:114, 3] == 255).all(), "the neck itself must stay under the head"
    assert not out[60:100, 132:, 3].any(), "the disc in front of the throat must go"
    assert not out[60:100, :80, 3].any(), "the disc behind the nape must go"

    # "nape": the hair ends at y 80 and leaves the neck open below it; nothing of the disc is painted between y 70 and 80
    head = layer((60, 20, 150, 80), (100, 80, 150, 100))
    disc = (75, 55, 115, 70)
    base, torso = layer((60, 20, 150, 80), (85, 80, 115, 130), collar), layer(disc, (85, 80, 115, 130), collar)
    out = np.array(trim_neck(Image.fromarray(torso), Image.fromarray(head), Image.fromarray(base), joints, True))
    assert (out[80:, :100] == torso[80:, :100]).all(), "pixels that show at rest must not change"
    assert not out[:80, :85, 3].any() and not out[74, 85, 3], "no corner behind the nape"
    assert (out[78, 88:114, 3] == 255).all(), "a nod must open onto neck"
    print("neck trim OK")


if __name__ == "__main__":
    main()
