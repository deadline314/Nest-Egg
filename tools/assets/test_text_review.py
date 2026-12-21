"""文字登記檢查的自我測試（BG-139）：新圖、改過的圖、缺說明、沒用到的假字圖被放進關卡，都要被指出來。"""
import unittest

from text_review import problems, reviewed

PATH = "art/environment/scene_props/shop/shop__sign.png"


def found(row: dict | None, placed: str = "") -> list[str]:
    return problems({} if row is None else {PATH: row}, {PATH: "aa"}, placed)


class TextReviewTest(unittest.TestCase):
    def test_registered_picture_passes(self) -> None:
        for row in ({"sha": "aa", "verdict": "none"}, {"sha": "aa", "verdict": "lines"}, {"sha": "aa", "verdict": "ok", "text": "申請"},
                    {"sha": "aa", "verdict": "pending", "text": "招牌假字"}):
            self.assertEqual(found(row), [])

    def test_every_gap_names_the_picture(self) -> None:
        for row, reason in ((None, "not registered"), ({"sha": "bb", "verdict": "none"}, "changed"), ({"sha": "aa", "verdict": "fine"}, "unknown verdict"),
                            ({"sha": "aa", "verdict": "ok"}, "what the text is")):
            lines = found(row)
            self.assertEqual(len(lines), 1)
            self.assertIn(PATH, lines[0])
            self.assertIn(reason, lines[0])

    def test_unused_picture_with_made_up_text_cannot_enter_a_level(self) -> None:
        row = {"sha": "aa", "verdict": "unused", "text": "整塊假字"}
        self.assertEqual(found(row, '{"id": "shop__sign_big"}'), [])
        self.assertIn("placed in a level", found(row, '{"id": "shop__sign"}')[0])
        self.assertIn("placed in a level", found(row, '"path": "res://art/environment/scene_props/shop/shop__sign.png"')[0])
        self.assertEqual(found({**row, "name_only": "drawn by code"}, '{"id": "shop__sign"}'), [])

    def test_derived_maps_and_guides_are_left_out(self) -> None:
        self.assertTrue(reviewed(PATH))
        for path in ("art/a_n.png", "art/a_glow.png", "art/guides/a.png", "art/a.png.import", "art/a.tres"):
            self.assertFalse(reviewed(path))


if __name__ == "__main__":
    unittest.main()
