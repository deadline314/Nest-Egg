#!/usr/bin/env python3
"""第三章「晴岸」劇本的產生器（ST-21）：作者來源 ch3_source.py → data/story/ch3_clearwater.json、劇情文件與交易資源。

用法：python3 tools/story/build_ch3_story.py
劇本檔、文件、交易資源與本章的過場舞台都由這裡產生，不手改輸出檔；台詞的日文與英文在 tools/story/i18n/ch3_clearwater.json。
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/story"))

import ch3_kitchen  # noqa: E402
import ch3_source  # noqa: E402
import morning_stages  # noqa: E402
import showroom_stamp_staging  # noqa: E402
import showroom_late_window  # noqa: E402
from ch1_runtime_backend import DEATH_SEQUENCES  # noqa: E402
from chapter_compiler import ChapterSpec, CompileError, write_chapter, write_documents, write_transactions  # noqa: E402

OUT = ROOT / "data/story/ch3_clearwater.json"
STAGE_DIR = ROOT / "data/cutscene/stages"
ITEM_DIR = ROOT / "data/story_items"
TRANSACTION_DIR = ROOT / "data/story_transactions"


def spec() -> ChapterSpec:
    source = ch3_source.build_source()
    return ChapterSpec(
        chapter=dict(ch3_source.CHAPTER), source=source, prefix="ch3", dispatch=ch3_source.DISPATCH,
        quest_locations=ch3_source.QUEST_LOCATIONS,
        important_radio={"ch3_c11_defeat_hint"},
        flag_defaults=source.flag_defaults,
        death_sequences=DEATH_SEQUENCES,  # 一般死亡的畫面序列和前兩章相同
    )


def write_stages():
    """本章自己的過場舞台。格式同第一章的 write_stage：縮排 1、結尾換行。"""
    for stage_id, stage in (
        (ch3_source.MORNING_STAGE, ch3_source.morning_window_stage()),
        # 週日早飯的廚房（BG-118）：第一章廚房的格局與物件，窗外換成早上的天光
        (ch3_kitchen.MORNING_STAGE, morning_stages.stage(json.loads((STAGE_DIR / f"{ch3_kitchen.STAGE}.json").read_text(encoding="utf-8")))),
        (showroom_late_window.STAGE, showroom_late_window.definition()),
        (showroom_stamp_staging.STAGE, showroom_stamp_staging.definition()),
        (ch3_source.OFFICE_STAGE, ch3_source.office_stage()),
        (ch3_source.OFFICE_HAND_STAGE, ch3_source.office_hand_stage()),
        (ch3_source.CLINIC_STAGE, ch3_source.clinic_stage()),
    ):
        path = STAGE_DIR / f"{stage_id}.json"
        path.write_text(json.dumps(stage, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")


def main():
    try:
        write_stages()
        chapter = spec()
        write_documents(chapter.source, "ch3_clearwater", ITEM_DIR, 300)
        write_transactions(ch3_source.TRANSACTIONS, TRANSACTION_DIR, "ch3.")
        write_chapter(chapter, OUT)
    except CompileError as error:
        print(str(error), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
