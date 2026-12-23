"""文字登記檢查的自我測試（BG-139）：新圖、改過的圖、缺說明、沒用到的假字圖被放進關卡，都要被指出來；沒有照固定倍率讀過的圖不能登記。"""
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from text_review import ROOT, SHEET, digest, in_use, placed_text, problems, read_well, record, reviewed, scan_scale, tiles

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

    def test_picture_borrowed_by_a_placed_prop_counts_as_used(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            for name, text in (("data/levels/one.json", '{"id": "sluice__locker"}'),
                               ("data/environment/scene_props/sluice/sluice__locker.tres", 'path="res://art/environment/scene_props/room/room__locker.png"'),
                               ("data/environment/scene_props/room/room__lamp.tres", 'path="res://art/environment/scene_props/room/room__lamp.png"')):
                file = Path(folder, name)
                file.parent.mkdir(parents=True, exist_ok=True)
                file.write_text(text, encoding="utf-8")
            placed = placed_text(Path(folder))
        self.assertTrue(in_use("art/environment/scene_props/room/room__locker.png", placed))
        self.assertFalse(in_use("art/environment/scene_props/room/room__lamp.png", placed))

    def test_every_registered_lamp_counts_as_used(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "data/environment").mkdir(parents=True)
            (root / "data/environment/lamp_fixtures.json").write_text('{"fixtures": {"tube": {}}}', encoding="utf-8")
            with patch("text_review.PLACES", ()):
                self.assertTrue(in_use("art/environment/scene_props/lamps/lamps__tube.png", placed_text(root)))

    def test_enlargement_does_not_depend_on_the_sheet(self) -> None:
        self.assertEqual(scan_scale(540, 600, 180), 3.0)
        self.assertGreaterEqual(scan_scale(2000, 1100, 100), 1.5)
        for box, scale in (((0, 0, 1536, 864), 2.0), ((10, 20, 60, 50), 8)):
            parts = tiles(box, scale)
            self.assertTrue(all((right - left) * scale <= SHEET and (bottom - top) * scale <= SHEET for left, top, right, bottom in parts))
            covered = {(x, y) for left, top, right, bottom in parts for x in range(left, right) for y in range(top, bottom)}
            self.assertEqual(len(covered), (box[2] - box[0]) * (box[3] - box[1]))

    def test_only_enlarged_pictures_can_be_recorded(self) -> None:
        self.assertTrue(read_well({"verdict": "none", "read": "whole"}))
        for row in ({"verdict": "none"}, {"verdict": "lines", "read": "whole"}, {"verdict": "ok", "read": "whole", "text": "申請"}):
            self.assertFalse(read_well(row))
        name = "art/environment/scene_props/pawnshop_front/pawnshop_front__tag_wall.png"
        for read in ({}, {name: {"sha": digest(name), "read": "whole"}}, {name: {"sha": "older", "read": "marks"}}):
            with self.assertRaisesRegex(SystemExit, "not enlarged"):
                record(str(ROOT / name), "lines", "", read)

    def test_reading_again_keeps_the_reason_why_a_picture_is_not_used(self) -> None:
        name = "art/environment/scene_props/pawnshop_front/pawnshop_front__tag_wall.png"
        read = {name: {"sha": digest(name), "read": "marks"}}
        for verdict, kept in (("unused", True), ("pending", False)):
            register = {"images": {name: {"sha": "older", "verdict": "unused", "text": "假字", "name_only": "drawn by code"}}}
            with patch("text_review.load", return_value=register), patch("text_review.save") as save:
                record(str(ROOT / name), verdict, "假字", read)
            self.assertEqual("name_only" in save.call_args[0][0]["images"][name], kept)


if __name__ == "__main__":
    unittest.main()
