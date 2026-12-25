#!/usr/bin/env python3
"""第二章「鷺」劇本的產生器（ST-19）：作者來源 ch2_source.py → data/story/ch2_heron.json、劇情文件與交易資源。

用法：python3 tools/story/build_ch2_story.py
劇本檔、文件與交易資源都由這裡產生，不手改輸出檔；台詞的日文與英文在 tools/story/i18n/ch2_heron.json。
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/story"))

import ch2_source  # noqa: E402
import ch2_stages  # noqa: E402
import dinner_staging  # noqa: E402
import ch2_yong_hints  # noqa: E402
import towel_staging  # noqa: E402
from ch1_runtime_backend import DEATH_SEQUENCES  # noqa: E402
from chapter_compiler import ChapterSpec, CompileError, write_chapter, write_documents, write_transactions  # noqa: E402

OUT = ROOT / "data/story/ch2_heron.json"
ITEM_DIR = ROOT / "data/story_items"
TRANSACTION_DIR = ROOT / "data/story_transactions"
STAGE_DIR = ROOT / "data/cutscene/stages"


def spec() -> ChapterSpec:
    source = ch2_source.build_source()
    return ChapterSpec(
        chapter=dict(ch2_source.CHAPTER), source=source, prefix="ch2", dispatch=ch2_source.DISPATCH,
        quest_locations=ch2_source.QUEST_LOCATIONS,
        important_radio={"ch2_b_booth_b3", ch2_yong_hints.THIRD_LOSS},
        dismissible_radio={"ch2_t_s08_screen"},
        flag_defaults=source.flag_defaults,
        respawn_scenes=ch2_yong_hints.RESPAWN, cause_counters={ch2_yong_hints.CAUSE: ch2_yong_hints.LOSSES},
        completion_policies={
            "ch2_t_s05_gate": "main_terminal_results_v1",
            "ch2_t_s07_resume_soup": "main_terminal_results_v1",
            "ch2_t_s08_contract": "main_terminal_results_v1",
            "ch2_t_s08_collection": "main_terminal_results_v1",
            "ch2_t_s08_banyan": "main_terminal_results_v1",
            "ch2_t_s08_banyan_count": "main_terminal_results_v1",
            "ch2_t_s08_rumor": "main_terminal_results_v1",
            "ch2_t_s09_guard": "main_terminal_results_v1",
            "ch2_t_s09_lever": "main_terminal_results_v1",
            # 小委託（ST-65）：託付熱湯、放進寄放架、回去領謝禮。
            "ch2_t_sq8_ask": "main_terminal_results_v1",
            "ch2_t_sq8_deliver": "main_terminal_results_v1",
            "ch2_t_sq8_thanks": "main_terminal_results_v1",
        },
        death_sequences=DEATH_SEQUENCES,  # 一般死亡的畫面序列和第一章相同（錄音、燈、狀態列、記憶卡，之後縮短）
    )


def write_stages():
    """本章自己的過場舞台（帳房、電話亭、代收處）。格式同第一章的 write_stage：縮排 1、結尾換行。"""
    for stage in (*ch2_stages.STAGES, towel_staging.STAGE, dinner_staging.CH2_ALONE):
        path = STAGE_DIR / f"{stage.ident}.json"
        path.write_text(json.dumps(stage.definition(), ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")


def main():
    try:
        chapter = spec()
        write_documents(chapter.source, "ch2_heron", ITEM_DIR, 200)
        write_transactions(ch2_source.TRANSACTIONS, TRANSACTION_DIR, "ch2.")
        write_chapter(chapter, OUT)
        write_stages()
    except CompileError as error:
        print(str(error), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
