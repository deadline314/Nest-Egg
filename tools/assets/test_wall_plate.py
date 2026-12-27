"""python tools/assets/test_wall_plate.py：重畫的圖整張放大或挪動幾個像素時，推得回原位；真的移掉的推不回來。"""
import sys
import unittest
from pathlib import Path

import cv2
import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
import wall_damage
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

    def test_a_neighbour_that_only_peeps_in_is_not_described(self):
        mood = {"walls": [[0, 200, "left house"], [200, 400, "right house"], [400, 420, "gap"]]}
        self.assertEqual(wall_plate.walls_in(mood, 170, 490), "right house gap ")

    def test_a_wall_squeezed_upwards_does_not_agree(self):
        squeezed = self.moved([[1, 0, 0], [0, 0.8, 0]])
        self.assertLess(wall_plate.agree(self.wall, squeezed, self.area)[0], 0.5)
        self.assertGreater(wall_plate.agree(self.wall, self.moved([[1, 0, 1], [0, 1, 0]]), self.area)[0], 0.9)

    def test_bare_bricks_laid_anew_are_not_judged(self):
        def bricks(shift: int) -> np.ndarray:
            picture = np.full((832, 1280, 3), 70, np.uint8)
            for y in range(0, 832, 8):
                picture[y:y + 2], picture[y + 4:y + 6] = 45, 60
                for x in range(shift + y // 8 % 2 * 12, 1280, 24):
                    picture[y:y + 8, x:x + 2] = 60
            return picture
        self.assertEqual(wall_plate.agree(bricks(0), bricks(7), self.area), (1.0, 0.0))

    def test_water_runs_down_from_the_joints_only(self):
        wall = np.full((640, 640, 4), 60, np.uint8)
        wall[..., 3] = 255
        wall[200:204, :, :3] = 90
        marks = wall_plate.water_marks(wall, 4, 1)
        rough = lambda part: np.abs(np.diff(part, axis=1)).mean()  # noqa: E731  水痕是細的直條，深淺是慢慢變的
        self.assertGreater(rough(marks[206:240]), rough(marks[150:198]) * 3)

    def test_the_flood_line_darkens_only_what_was_under_water(self):
        wall = np.full((640, 960, 4), 60, np.uint8)
        wall[..., 3] = 255
        wall[600:, 100:860, 3] = 0  # 牆到 600 為止，兩邊的柱子伸到底
        marks = wall_plate.flood_line(wall, 4, 24, 1)
        self.assertLess(marks[560:590, 300:600].max(), 0.9)
        self.assertGreater(marks[:460, 300:600].min(), 0.99)

    def test_sheets_change_shade_at_the_joints(self):
        wall = np.full((640, 640, 4), 60, np.uint8)
        wall[..., 3] = 255
        wall[:, 300:304, :3] = 90
        shade = wall_plate.sheets(wall, 4, 1)
        self.assertEqual(np.unique(shade[:, 310:]).size, 1)
        self.assertNotEqual(shade[0, 0], shade[0, 639])

    def test_bricks_are_not_taken_for_sheets(self):
        wall = np.full((160, 640, 4), 60, np.uint8)
        wall[..., 3] = 255
        wall[:, 20::24, :3] = 90
        self.assertEqual(np.unique(wall_plate.sheets(wall, 4, 1)).size, 1)

    def test_a_dark_wall_painted_pale_is_refused(self):
        self.assertGreater(wall_plate.tone(self.wall // 3, self.wall, self.area), wall_plate.TONE)
        self.assertLess(wall_plate.tone(self.wall, self.wall, self.area), 0.01)

    def test_a_brown_house_painted_blue_is_refused(self):
        brown = np.full((64, 64, 3), (52, 46, 40), np.uint8)
        area = np.ones((64, 64), bool)
        self.assertGreater(wall_plate.hue(brown, np.full_like(brown, (44, 52, 60)), area), wall_plate.HUE)
        self.assertLess(wall_plate.hue(brown, np.full_like(brown, (60, 54, 47)), area), wall_plate.HUE)

    def test_one_house_that_changed_colour_is_noticed(self):
        """一塊裡有兩棟，只有一棟變色：整塊平均看不出來。"""
        brown = np.full((832, 1280, 3), (62, 52, 50), np.uint8)
        painted, area = brown.copy(), np.ones(brown.shape[:2], bool)
        self.assertLess(wall_plate.patch_hue(brown, painted, area), 0.01)
        painted[:, :384] = (44, 52, 64)
        self.assertLess(wall_plate.hue(brown, painted, area), wall_plate.HUE)
        self.assertGreater(wall_plate.patch_hue(brown, painted, area), wall_plate.PATCH_HUE)

    def test_loose_bricks_are_cut_apart_instead_of_mixed(self):
        old, new = np.full((300, 400, 3), 40, np.uint8), np.full((300, 400, 3), 200, np.uint8)
        weight = np.tile(np.clip(np.arange(400) / wall_plate.OVERLAP, 0, 1).astype(np.float32), (300, 1))
        cut = wall_plate.cut_seam(old, new, weight, np.ones((300, 400), bool))
        self.assertLess(float(((cut > 0.05) & (cut < 0.95)).sum(1).max()), 8)
        self.assertTrue((cut[:, 0] == 0).all() and (cut[:, wall_plate.OVERLAP:] == 1).all())
        self.assertTrue((wall_plate.cut_seam(old, new, weight, np.zeros((300, 400), bool)) == weight).all())
        wide = np.roll(weight, 120, axis=1)  # 重疊比平常寬：前面整段都是舊的
        wide[:, :120] = 0
        moved = wall_plate.cut_seam(old, new, wide, np.ones((300, 400), bool))
        self.assertTrue((moved[:, :121] == 0).all() and (moved[:, 120 + wall_plate.OVERLAP:] == 1).all())

    def test_a_window_turned_into_a_door_is_put_back(self):
        new = self.wall.copy()
        new[300:440, 500:600] = 250
        mended, share = wall_plate.mend(self.wall, new, self.area)
        self.assertGreater(share, 0)
        self.assertLess(np.abs(mended[310:430, 510:590].astype(int) - self.wall[310:430, 510:590]).max(), 12)
        self.assertEqual(wall_plate.mend(self.wall, self.wall, self.area)[1], 0)

    def test_repeated_cracks_are_taken_off_the_slabs_but_not_the_posts(self):
        tile = np.full((64, 64, 3), 100, np.uint8)
        tile[:4], tile[:, :4] = 30, 30
        cracked = tile.copy()
        cracked[30:32, 20:50] = 10
        wall = np.dstack([np.tile(cracked, (3, 4, 1)), np.full((192, 256), 255, np.uint8)])
        wall[:, 100:110, :3] = 20  # 柱子
        wall[:, 110:116, :3] = (wall[:, 110:116, :3] * 0.65).astype(np.uint8)  # 柱子的影子
        gain = wall_damage.slab_columns(wall, cracked)
        out = wall_damage.swap_tile(wall, wall_damage.clean_tile(cracked, [[0, 0, 64, 64]]), gain)
        self.assertTrue((out[:, 100:110] == wall[:, 100:110]).all())
        self.assertGreater(out[94:96, 84:98, :3].min(), 95)
        self.assertGreater(out[94:96, 111:114, :3].min(), 60)

    def test_damage_stays_on_the_slabs_and_every_seed_looks_different(self):
        plain = np.full((400, 400, 4), 200, np.uint8)
        area = np.ones((400, 400), bool)
        area[:, 200:] = False
        spot = lambda seed: wall_damage.apply(plain, [{"kind": "spall", "at": [45, 40], "size": [30, 20], "seed": seed}, {"kind": "crack", "from": [40, 30], "to": [60, 80], "seed": seed}], area, 4)  # noqa: E731
        one, two = spot(1), spot(2)
        self.assertTrue((one[:, 200:] == 200).all())
        self.assertGreater((one[:, :200, 0] < 150).sum(), 400)
        self.assertGreater((one != two).any(2).sum(), 400)

    def test_window_light_reaches_the_wall_but_not_the_sky(self):
        art = "art/environment/facades/street_flat_b2_glow.png"
        info = {"px": 4, "lights": [{"rect": [96, 40, 64, 40], "texture": "res://" + art}]}
        wall = np.full((128 * 4, 256 * 4, 4), 120, np.uint8)
        wall[..., 3] = 255
        wall[:32 * 4, :, 3] = 0
        seen = wall_plate.halo(info, wall).max(2)
        self.assertEqual(seen.shape, (32, 64))
        self.assertEqual(seen[:8].max(), 0)  # the sky above the roof line
        self.assertGreater(seen[10:20, 20:24].max(), 0)  # beside the window's own module
        self.assertEqual(seen[:, 0].max(), 0)  # far away

    def test_the_house_in_front_shades_the_one_behind(self):
        wall = np.full((80, 400, 4), 100, np.uint8)
        wall[:20, 200:, 3] = 0  # the left house is taller: only sky beside its top
        wall_plate.house_corners(wall, [50, -25], 4)
        self.assertLess(wall[40, 201, 0], 60)
        self.assertGreater(wall[40, 198, 0], 120)
        self.assertEqual(wall[40, 260, 0], 100)
        self.assertEqual(wall[10, 198, 0], 100)
        self.assertLess(wall[40, 98, 0], 60)  # the right house in front
        self.assertGreater(wall[40, 101, 0], 120)


if __name__ == "__main__":
    unittest.main()
