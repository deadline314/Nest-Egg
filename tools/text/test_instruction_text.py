"""NE-556：新寫或改過的說明文字違反說明文字規範就失敗（舊文字在基準檔裡，分批改寫後移出）。"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import instruction_text  # noqa: E402


class InstructionTextTest(unittest.TestCase):
    def test_rules_catch_the_examples(self):
        sample = instruction_text._entry("ui_copy", "x", "k", "左右調頻率、上下調細調，讓亮的波形疊上暗的那條；對準後穩住一下就收到了。")
        self.assertIn("semicolon", instruction_text.problems(sample))
        self.assertIn("too_long", instruction_text.problems(sample))
        self.assertIn("outcome", instruction_text.problems(sample))
        good = instruction_text._entry("ui_copy", "x", "k", "把兩條波形疊在一起，穩住。")
        self.assertEqual(instruction_text.problems(good), [])
        keyed = instruction_text._entry("ui_copy", "x", "k", "按 E 搭乘。")
        self.assertIn("key_in_sentence", instruction_text.problems(keyed))
        row = instruction_text._entry("ui_copy", "x", "k", "{ui_accept} 確認　{ui_cancel} 返回")
        self.assertEqual(instruction_text.problems(row), [])
        self.assertTrue(instruction_text._is_key_row("%s↑↓ 選擇　{confirm}　{ui_cancel} 離開"))
        self.assertFalse(instruction_text._is_key_row("先到泵室，再回來　按 A"))
        counted = instruction_text._entry("ui_copy", "x", "k", "{inventory_prev_tab}/{inventory_next_tab} 切換分頁，長按 %s 取消")
        self.assertNotIn("too_long", instruction_text.problems(counted))

    def test_every_player_text_source_is_read(self):
        # 每一種來源至少讀到一句：改掃描方式時漏掉整個來源（例如背包提示、頭目提示、教學看板）會在這裡失敗。
        sources = {e["source"] for e in instruction_text.collect()}
        for expected in ["data/ui/ui_hints.json", "data/bosses/yong.json", "data/encounters/ch5_stair_avoidance_text.json",
                         "data/weapons/melee/melee_dagger.tres", "data/melee/mono_dagger.json", "data/levels/ch1_street.tres",
                         "data/levels/ch1_prologue.tres", "data/challenges/ch2_loading_unseen.tres", "data/difficulty/assist.tres",
                         "data/minigames/ch2_pawnshop_appraisal.tres", "data/props/ch1_training_trainer.tres"]:
            self.assertIn(expected, sources)
        self.assertNotIn("data/levels/level_01.tres", {e["source"] for e in instruction_text.collect() if e["category"] == "tutorial"})

    def test_no_new_violations(self):
        bad = instruction_text.unexpected(instruction_text.scan())
        report = "\n".join("%s  %s  %s" % (",".join(e["problems"]), e["id"], e["zh"]) for e in bad)
        self.assertEqual(bad, [], "新的說明文字違反 design/20-campaign-experience/INSTRUCTION_TEXT.md：\n" + report)


if __name__ == "__main__":
    unittest.main()
