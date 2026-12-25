"""python tools/assets/test_wall_plate.py：重畫的圖整張放大或挪動幾個像素時，推得回原位；真的移掉的推不回來。"""
import sys
import unittest
from pathlib import Path

import cv2
import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
import wall_plate


def windows() -> np.ndarray:
    picture = np.full((832, 1280, 3), 70, np.uint8)
    for x in range(60, 1240, 170):
        for y in range(50, 800, 190):
            cv2.rectangle(picture, (x, y), (x + 70 + x % 23, y + 110), (20, 24, 30), -1)
    return picture


class Align(unittest.TestCase):
    wall = windows()
    area = np.ones(wall.shape[:2], bool)

    def moved(self, matrix) -> np.ndarray:
        return cv2.warpAffine(self.wall, np.float32(matrix), self.wall.shape[1::-1], borderMode=cv2.BORDER_REPLICATE)

    def test_pushes_a_small_shift_and_stretch_back(self):
        new = self.moved([[1.006, 0, 2], [0, 0.994, -4]])
        self.assertGreater(wall_plate.drift(self.wall, new, self.area), 4)
        self.assertLess(wall_plate.drift(self.wall, wall_plate.align(self.wall, new, self.area), self.area), 1.5)

    def test_leaves_a_true_picture_alone(self):
        self.assertLess(wall_plate.drift(self.wall, wall_plate.align(self.wall, self.wall, self.area), self.area), 0.5)

    def test_half_the_wall_somewhere_else_is_still_refused(self):
        new = self.wall.copy()
        new[416:] = np.roll(self.wall[416:], 30, 1)
        self.assertGreater(wall_plate.drift(self.wall, wall_plate.align(self.wall, new, self.area), self.area), wall_plate.DRIFT)


if __name__ == "__main__":
    unittest.main()
