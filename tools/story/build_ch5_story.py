#!/usr/bin/env python3
"""Compile Chapter Five from its scene modules."""

from pathlib import Path
import sys

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/level"))

from ch5_anchor_layout import POINTS as ANCHOR_POINTS  # noqa: E402
from ch5_anchor_agreement import install as install_agreement  # noqa: E402
from ch5_agreement_layout import OLD_K, POINTS as AGREEMENT_POINTS  # noqa: E402
from ch5_anchor_record import install as install_anchor_record  # noqa: E402

from ch5_offer_layout import POINTS as OFFER_POINTS  # noqa: E402
from ch5_pawnshop_offer import install as install_offer  # noqa: E402
import ch5_gray_wages as gray_wages  # noqa: E402
import ch5_ledger_call  # noqa: E402
import ch6_shen_call  # noqa: E402
from ch5_gray_route import POINTS as GRAY_ROUTE_POINTS  # noqa: E402
from build_ch5 import CHAPTER, LAMP_POINTS, POINTS  # noqa: E402
from ch5_pear_testimony import add_pear_testimony  # noqa: E402
from ch5_revival_route import PEAR  # noqa: E402
from ch1_closure import Binding, ProductionSource  # noqa: E402
from chapter_compiler import ChapterSpec, write_chapter, write_documents, write_transactions
import ch5_fee_story  # noqa: E402
import ch5_backup_trade  # noqa: E402
import ch5_flood_memory  # noqa: E402
import ch5_lantern  # noqa: E402
import ch5_payer_line  # noqa: E402
import ch5_lamp_search  # noqa: E402
import ch5_shop_search  # noqa: E402
import ch5_offer_counter  # noqa: E402
import ch6_home_papers  # noqa: E402
import ch5_booth_call  # noqa: E402
import json  # noqa: E402
import ch5_voice_lock  # noqa: E402
import ch5_bian_coat
from ch5_stair_layout import COAT_POINT
from ch5_alley_layout import POINT as VOICE_LOCK_POINT  # noqa: E402

CHAPTER_INFO = {
    "id": CHAPTER,
    "title": "第五章　付帳人",
    "subtitle": "空白標籤",
    "end_title": "第五章　付帳人　完",
    "teaser": "下一章　斷錨",
}
def build_spec():
    source = ProductionSource(flag_defaults={})
    dispatch = {}
    # CH5-1 調查現場（ST-71）：一進當舖的開場，老K下樓查滲水，凜翻抽屜、翻標籤；店裡接著跳電，移燈找痕跡在關卡裡做（NE-586）
    source.add("ch5_t_shop_search", "5.01", steps=ch5_shop_search.search_steps(), mode="animated", silence_music=True)
    ch5_lamp_search.install(source)
    ch5_fee_story.install(source, dispatch)
    source.bindings.update({
        name: Binding("object", CHAPTER, f"res://data/npcs/ch5_{name}.tres") for name in POINTS
    })
    add_pear_testimony(source, dispatch, CHAPTER)
    ch5_voice_lock.install(source, dispatch, CHAPTER)
    ch5_bian_coat.install(source, dispatch, CHAPTER)
    install_anchor_record(source, dispatch, CHAPTER)
    ch5_flood_memory.install(source, dispatch, CHAPTER)
    install_agreement(source, dispatch, CHAPTER)
    ch5_payer_line.install(source)
    ch5_lantern.install(source, dispatch, OLD_K)
    install_offer(source, dispatch, CHAPTER)
    gray_wages.install(source, dispatch, CHAPTER)
    ch6_home_papers.add_notice(source, dispatch, CHAPTER)   # 查驗通知（ST-79）
    ch5_ledger_call.install(source, dispatch, CHAPTER)
    # 第六章的來電（NE-569）：電話亭巷屬於第五章，目標在這一章也要看得到
    source.quests.extend(ch6_shen_call.guidance("ch5", ch5_ledger_call.BOOTH, ch6_shen_call.ALLEY_STAIRS))
    spec = ChapterSpec(CHAPTER_INFO, source, "ch5", dispatch,
                       {**POINTS, "pear": PEAR, ch5_voice_lock.SOURCE: VOICE_LOCK_POINT,
                        ch5_bian_coat.COAT: COAT_POINT}, derived_flags={**ch5_lamp_search.DERIVED, **ch5_flood_memory.DERIVED},
                       flag_defaults={**ch5_lamp_search.DEFAULTS, **ch5_flood_memory.DEFAULTS, **ch5_bian_coat.DEFAULTS, **ch5_payer_line.DEFAULTS, **ch5_lantern.DEFAULTS})
    spec.quest_locations.update(LAMP_POINTS)
    spec.quest_locations.update(ANCHOR_POINTS)
    spec.quest_locations.update(AGREEMENT_POINTS)
    spec.quest_locations.update(OFFER_POINTS)
    spec.quest_locations.update(GRAY_ROUTE_POINTS)
    spec.quest_locations.update(ch6_shen_call.ALLEY_POINTS)
    return spec


if __name__ == "__main__":
    spec = build_spec()
    write_documents(spec.source, CHAPTER, ROOT / "data/story_items", 500)
    write_transactions({gray_wages.TRANSACTION: ("ch5_gray_first_wage", -gray_wages.AMOUNT)},
                       ROOT / "data/story_transactions", "ch5.")
    missing = write_chapter(spec, ROOT / f"data/story/{CHAPTER}.json")
    for stage in (ch5_shop_search.STAGE, ch5_shop_search.INSERT, ch5_backup_trade.STAGE, ch5_backup_trade.INSERT,
                  ch5_flood_memory.STREET, ch5_flood_memory.CHAIR,
                  ch5_offer_counter.STAGE, ch5_offer_counter.INSERT, ch5_booth_call.STAGE, ch6_home_papers.NOTICE_STAGE):   # 本章自己的過場舞台（格式同第四章：縮排 1、結尾換行）
        (ROOT / f"data/cutscene/stages/{stage.ident}.json").write_text(
            json.dumps(stage.definition(), ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")
    raise SystemExit(int(bool(missing)))
