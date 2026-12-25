"""Hip and thigh redraw (pose_redraw.cut): pixels cut off a drawing land where they were drawn. Offline, no model, no GPU.

    D:/ComfyUI/.venv/Scripts/python.exe tools/comfyui/test_pose_redraw.py
"""
import math
import sys
import tempfile
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from pose_redraw import cut, load, marked, premultiplied, torn  # noqa: E402


def main() -> None:
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        folder, target = root / "poses/kneel", root / "character"
        folder.mkdir(parents=True)
        (target / "parts").mkdir(parents=True)
        Image.new("RGBA", (20, 60), (90, 90, 90, 255)).save(target / "parts/leg.png")
        drawing = np.zeros((160, 160, 4), np.uint8)
        cv2.ellipse(drawing, (80, 70), (45, 28), 0, 0, 360, (40, 80, 120, 255), -1)
        cv2.circle(drawing, (100, 66), 6, (200, 30, 30, 255), -1)
        Image.fromarray(drawing).save(folder / "drawn.png")
        turn, zoom, scale = math.radians(-70), 2.0, 0.5
        bone = [[zoom * math.cos(turn), -zoom * math.sin(turn), 50.0], [zoom * math.sin(turn), zoom * math.cos(turn), 70.0]]
        character = {"texture_scale": scale, "parts": [{"name": "thigh", "texture": "leg", "bone": "thigh"}],
                     "textures": {"leg": {"file": "parts/leg.png", "size": [20, 60], "pivot": [10, 4]}}}
        everything = [[0, 0], [160, 0], [160, 160], [0, 160]]
        cut(folder, {"drawing": "drawn.png", "pieces": {"thigh": {"outline": everything}}, "bones": {"thigh": bone}}, target, character)

        entry = character["pose_parts"]["kneel"]["parts"][0]
        assert entry["rigid"] and entry["tint"] == 1.0, "a drawn piece must not be bent or darkened again"
        texture = character["textures"][entry["texture"]]
        piece = premultiplied(load(target / texture["file"]))
        px, py = texture["pivot"]
        place = np.vstack([bone, [0, 0, 1]]) @ np.array([[scale, 0, -px * scale], [0, scale, -py * scale], [0, 0, 1]])
        back = cv2.warpAffine(piece, place[:2], (160, 160), flags=cv2.INTER_LINEAR)
        inside = cv2.erode((drawing[..., 3] > 0).astype(np.uint8), np.ones((5, 5))) > 0
        assert np.abs(back[..., 3][inside] - 255).max() < 3, "a hole inside the piece"
        assert back[..., 3][cv2.dilate((drawing[..., 3] > 0).astype(np.uint8), np.ones((5, 5))) == 0].max() < 3, "paint outside the drawing"
        assert abs(back[66, 100, 0] - 200) < 12 and abs(back[70, 60, 2] - 120) < 6, "the picture moved"

        try:
            cut(folder, {"drawing": "drawn.png", "pieces": {"thigh": {"outline": [[110, 60], [120, 60], [120, 75]]}}, "bones": {"thigh": bone}}, target, character)
        except ValueError as error:
            assert "thigh" in str(error)
        else:
            raise AssertionError("a piece that misses its joint must be refused")
        whole = np.full((60, 20, 4), (60, 45, 54, 255), np.float32)
        ripped = whole.copy()
        ripped[20:40, 6:14, :3] = (240, 170, 140)
        piece = np.zeros((80, 40, 4), np.float32)
        piece[5:75, 5:35] = (50, 40, 46, 255)
        made = torn(piece, np.array([20.0, 14.0]), whole, ripped, np.array([10.0, 4.0]))
        assert made[40, 20, 0] > 235 and made[10, 20, 0] == 50 and (made[..., 3] == piece[..., 3]).all(), "the tears belong at the same place on the bone"
        emptied = marked(drawing, [{"clear": [[0, 0], [160, 0], [160, 50], [0, 50]]}])
        assert emptied[45, 80, 3] == 0 and emptied[70, 80, 3] == 255
    print("test_pose_redraw: ok")


if __name__ == "__main__":
    main()
