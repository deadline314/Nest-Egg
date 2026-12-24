"""NE-556：新寫或改過的說明文字違反說明文字規範就失敗（舊文字在基準檔裡，分批改寫後移出）。"""
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import instruction_text  # noqa: E402
import player_text  # noqa: E402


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
        # ST-91：裝備與設定的說明可以分句寫數值，其他類別還是一句一件事。
        numbers = "三段斬擊，第三段傷害加倍。長按後放開：衝刺斬。"
        self.assertEqual(instruction_text.problems(instruction_text._entry("equipment", "x", "k", numbers)), [])
        self.assertIn("multi_sentence", instruction_text.problems(instruction_text._entry("ui_copy", "x", "k", numbers)))
        self.assertIn("multi_sentence", instruction_text.problems(instruction_text._entry("equipment", "x", "k", numbers * 2)))
        self.assertIn("too_long", instruction_text.problems(instruction_text._entry("equipment", "x", "k", "攻" * 31)))
        counted = instruction_text._entry("ui_copy", "x", "k", "{inventory_prev_tab}/{inventory_next_tab} 切換分頁，長按 %s 取消")
        self.assertNotIn("too_long", instruction_text.problems(counted))

    def test_every_player_text_source_is_read(self):
        # 每一種來源至少讀到一句：改掃描方式時漏掉整個來源（例如背包提示、頭目提示、教學看板）會在這裡失敗。
        sources = {e["source"] for e in instruction_text.collect()}
        for expected in ["data/ui/ui_hints.json", "data/bosses/yong.json", "data/encounters/ch5_stair_avoidance_text.json",
                         "data/weapons/melee/melee_dagger.tres", "data/melee/mono_dagger.json", "data/parts/spread/spread_dragon.tres", "data/levels/ch1_street.tres",
                         "data/levels/ch1_prologue.tres", "data/difficulty/assist.tres",
                         "data/minigames/ch2_pawnshop_appraisal.tres", "data/props/ch1_training_trainer.tres"]:
            self.assertIn(expected, sources)
        self.assertNotIn("data/levels/level_01.tres", {e["source"] for e in instruction_text.collect() if e["category"] == "tutorial"})

    def test_old_k_is_written_without_spaces(self):
        # 「老K」前後都不留空格；同一個名字兩種寫法會出現在同一個畫面上。
        root = Path(__file__).resolve().parents[2]
        spaced = re.compile(r"老 +K|老K +[\u3400-\u9fff，。、！？：；「」]")
        self.assertTrue(spaced.search("找老 K 說話") and spaced.search("和老K 說話") and not spaced.search("找老K說話"))
        bad = []
        for folder in ("data", "ui", "game", "autoload", "core", "tools/story", "tools/level", "tools/assets"):
            for path in sorted((root / folder).rglob("*")):
                if path.suffix in (".json", ".tres", ".gd", ".tscn", ".py", ".tsv", ".csv"):
                    for number, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
                        if spaced.search(line):
                            bad.append(f"{path.relative_to(root).as_posix()}:{number}  {line.strip()[:80]}")
        self.assertEqual(bad, [], "「老K」中間和後面不留空格：\n" + "\n".join(bad))

    def test_every_chinese_text_has_a_category_and_no_old_wording(self):
        # ST-82：新來源沒歸類會漏看；「等門」「差事」這類詞沒有人會講（tools/text/old_wording.json 可加有理由的例外）。
        entries, unknown = player_text.collect()
        self.assertEqual(unknown, [], "在 tools/text/player_text.py 的 VISIBLE 或 HIDDEN 歸類：\n" + "\n".join(unknown))
        self.assertEqual({e["category"] for e in entries}, set(player_text.CATEGORIES))
        bad = player_text.old_wording(entries)
        self.assertEqual(bad, [], "平常不會這樣講的詞：\n" + "\n".join(bad))
        caught = player_text.old_wording([{"category": "dialogue", "source": "x", "zh": "麵不用了。家裡有人等門。"}])
        self.assertEqual(len(caught), 1)

    def test_no_new_violations(self):
        bad = instruction_text.unexpected(instruction_text.scan())
        report = "\n".join("%s  %s  %s" % (",".join(e["problems"]), e["id"], e["zh"]) for e in bad)
        self.assertEqual(bad, [], "新的說明文字違反 design/20-campaign-experience/INSTRUCTION_TEXT.md：\n" + report)


if __name__ == "__main__":
    unittest.main()
