#!/usr/bin/env python3
"""vo_script 的語氣標記檢查（NE-541）：改字後列為待重看、錯的值被指出、對不到的音檔名被指出、推定的句型。

  python tools/story/test_vo_script.py
"""
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import vo_script  # noqa: E402


class ToneTagTest(unittest.TestCase):
    def setUp(self):
        self.rows, _, _ = vo_script.build("ch1_kasa")
        self.first = self.rows[0]
        self.saved = vo_script.TONE_DIR
        self.tmp = tempfile.TemporaryDirectory()
        vo_script.TONE_DIR = Path(self.tmp.name)

    def tearDown(self):
        vo_script.TONE_DIR = self.saved
        self.tmp.cleanup()

    def _build_with(self, tags):
        (vo_script.TONE_DIR / "ch1_kasa.json").write_text(json.dumps(tags, ensure_ascii=False), encoding="utf-8")
        rows, _, errors = vo_script.build("ch1_kasa")
        return {row["audio"]: row for row in rows}, errors

    def test_matching_tag_is_used(self):
        rows, errors = self._build_with({self.first["audio"]: {"text": self.first["text"], "emotion": "angry", "intensity": 3}})
        self.assertEqual(errors, [])
        self.assertEqual(rows[self.first["audio"]]["source"], "tagged")
        self.assertEqual(rows[self.first["audio"]]["tone"]["emotion"], "angry")

    def test_rewritten_line_needs_a_second_look(self):
        rows, errors = self._build_with({self.first["audio"]: {"text": "舊的台詞。", "emotion": "angry"}})
        self.assertEqual(errors, [])
        row = rows[self.first["audio"]]
        self.assertEqual(row["source"], "stale")
        self.assertNotEqual(row["tone"]["emotion"], "angry", "a stale tag must not be applied to the new line")

    def test_invalid_values_are_named(self):
        _, errors = self._build_with({self.first["audio"]: {"text": self.first["text"], "emotion": "joy", "intensity": 9, "mood": 1},
                                      "ch1_no_such_line_01": {"text": "x"}})
        text = "\n".join(errors)
        for word in ("joy", "intensity", "mood", "ch1_no_such_line_01"):
            self.assertIn(word, text)

    def test_inferred_contours(self):
        self.assertEqual(vo_script.infer_tone("對話", None, "你要去碼頭嗎？", "")["contour"], "question")
        self.assertEqual(vo_script.infer_tone("對話", None, "還要我再講一次啊？", "")["contour"], "rhetorical")
        self.assertEqual(vo_script.infer_tone("對話", None, "以前的聲音……", "")["contour"], "trailing")
        shout = vo_script.infer_tone("戰鬥喊話", None, "快跑！", "")
        self.assertEqual((shout["contour"], shout["volume"], shout["pace"]), ("exclaim", "shout", "fast"))
        self.assertEqual(vo_script.infer_tone("對話", "她壓低聲音說", "走。", "")["volume"], "soft")


if __name__ == "__main__":
    unittest.main()
