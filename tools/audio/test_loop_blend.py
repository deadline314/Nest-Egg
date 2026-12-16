"""迴圈接縫的等功率淡化（BG-127）：像雜訊的錄音接起來，接縫中段響度不掉；輸出接回開頭時波形連續。
執行：python tools/audio/test_loop_blend.py"""
import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_audio  # noqa: E402


def rms_db(x: np.ndarray) -> float:
    return float(20 * np.log10(np.sqrt(np.mean(x.astype(np.float64) ** 2))))


class PowerLoopBlendTest(unittest.TestCase):
    def setUp(self):
        self.sr = build_audio.lib.SR
        self.noise = np.random.default_rng(7).standard_normal(self.sr * 3).astype(np.float32)
        self.n = int(self.sr * 0.4)

    def test_noise_keeps_its_level_across_the_seam(self):
        y = build_audio.power_loop_blend(self.noise, 400.0)
        middle = y[self.n // 2 - 2000:self.n // 2 + 2000]
        self.assertLess(abs(rms_db(middle) - rms_db(self.noise)), 0.5)

    def test_the_end_runs_straight_into_the_start(self):
        y = build_audio.power_loop_blend(self.noise, 400.0)
        self.assertEqual(len(y), len(self.noise) - self.n)
        self.assertAlmostEqual(float(y[0]), float(self.noise[-self.n]), places=5)
        self.assertAlmostEqual(float(y[-1]), float(self.noise[-self.n - 1]), places=5)

    def test_stereo_and_too_short_inputs(self):
        stereo = np.stack([self.noise, self.noise[::-1]], axis=1)
        self.assertEqual(build_audio.power_loop_blend(stereo, 400.0).shape, (len(self.noise) - self.n, 2))
        short = self.noise[:3]
        self.assertTrue(np.array_equal(build_audio.power_loop_blend(short, 400.0), short))


if __name__ == "__main__":
    unittest.main()
