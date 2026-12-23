#!/usr/bin/env python3
"""Compile the first playable Chapter Six route to the broadcast relay yard."""

from pathlib import Path
import sys

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/level"))

from build_ch6 import CHAPTER, POINTS, REQUEST, WITNESS  # noqa: E402
from build_ch1_story import sfx  # noqa: E402
from ch6_broadcast_result import BOARD_STAGE, SHEET_STAGE, add_broadcast_result  # noqa: E402
from ch6_control_station_story import add_control_station  # noqa: E402
from ch6_relay_water_story import add_relay_water  # noqa: E402
from ch6_rain_route_story import add_rain_route  # noqa: E402
import ch6_b10_line  # noqa: E402
import ch6_bath_care  # noqa: E402
import ch6_counter_fall  # noqa: E402
import ch6_home_papers  # noqa: E402
import ch6_lamp_bed  # noqa: E402
import ch6_shen_call  # noqa: E402
from ch6_studio_trial import PEOPLE  # noqa: E402
from ch6_studio_trial_story import add_studio_trial  # noqa: E402
import ch6_plaza_speaker  # noqa: E402
import ch6_roof_story  # noqa: E402
from ch1_closure import Binding, Option, ProductionSource, Quest, QuestStep, all_of, flag, negate, say, set_flag  # noqa: E402
from chapter_compiler import ChapterSpec, write_chapter, write_documents, write_transactions  # noqa: E402


CHAPTER_INFO = {
    "id": CHAPTER,
    "title": "第六章　斷錨",
    "subtitle": "港區・廣播站",
    "end_title": "第六章　斷錨　完",
    "teaser": "下一章　日照",
}
GAUGE = "ch6_yard_gauge_read"
OFFER = "ch6_t_offer_approach"
AGREEMENT = "ch6_t_confirm_approach"
GAUGE_READ = "ch6_t_read_yard_gauge"


def build_spec():
    source = ProductionSource(flag_defaults={})
    source.speakers["su"] = {"name": "蘇", "name_en": "Wake", "name_ja": "蘇", "color": "#a9d4cf",
                             "portrait": "res://art/portraits/su.png", "formal": True}
    source.bindings.update({
        name: Binding("npc" if name in PEOPLE else "object", CHAPTER, f"res://data/npcs/ch6_{name}.tres") for name in POINTS
    })
    dispatch = {
        "plaza_intercom": ["ch6_t_approach_revisit", OFFER, "ch6_t_wait_for_request"],
        "relay_signal": ["ch6_t_read_line_status"],
        "yard_gauge": ["ch6_t_yard_gauge_revisit", GAUGE_READ],
    }
    ready = all_of(flag(REQUEST), negate(flag(WITNESS)))
    source.add("ch6_t_wait_for_request", "6.01", (
        ("label", "廣場的喇叭現在沒在播。先去電話亭打給燈。"),
    ), when=negate(flag(REQUEST)))
    # CH6-1 念名單的聲音（ST-72）：廣場喇叭下的舞台；前四句是擴寫，後兩句是原本的台詞（tools/story/ch6_plaza_speaker.py）
    source.add(OFFER, "6.01", steps=ch6_plaza_speaker.offer_steps(
        say,
        names=(("su", "這些是還沒有回覆的名字，今天再念一次。"), ("su", "陳海生、周美蘭、林兆安。你們的家人來過。")),
        recognise=("rin", "……是收音機那個人。"),
        lamp=(("lamp", "之前有人在打聽帳本，就是她。妳說要給大家看，我就回她了。"),
              ("lamp", "店裡的線我一直聽著。老K在打呼，妳放心。")),
        offer=(("su", "我是蘇，現在水位四公分，風向偏東。到橋頭等白燈，高架會放下來。"),
               ("rin", "帳本我帶在身上。……我們要從貨梯上去？")),
    ), when=ready, options=(
        Option("follow", "從貨梯上高架。", AGREEMENT, "打開廣場的維修貨梯。"),
        Option("leave", "先留在廣場。", None, "之後可以再回喇叭這邊。"),
    ), cancel_choice_on_back=True)
    source.add(AGREEMENT, "6.01", steps=(
        say("su", "高架放下來了，貨梯門上的白燈亮著。走上面看得到線路，走下面也到得了前庭。"),
        sfx("switch", -22.0),
    ), when=ready, mode="animated", completion=(set_flag(WITNESS),), cancel_on_skip=True)
    source.add("ch6_t_approach_revisit", "6.01", (
        ("su", "白燈還亮著。到了前庭要先看水位尺。"),
    ), when=flag(WITNESS), mode="animated")
    source.add("ch6_t_read_line_status", "6.01", (
        ("label", "前庭還沒有電。街邊那條線有電，備用中繼是另外一條。"),
    ), mode="animated")
    source.add(GAUGE_READ, "6.01", (
        ("rin", "水都淹過第一格了。……泵房沒有在動。"),
    ), when=all_of(flag(WITNESS), negate(flag(GAUGE))), mode="animated",
        completion=(set_flag(GAUGE),), cancel_on_skip=True)
    source.add("ch6_t_yard_gauge_revisit", "6.01", (
        ("label", "水還在白線上面。要回去的話，出口在高架坡道下面。"),
    ), when=flag(GAUGE), mode="animated")
    source.quests.append(Quest(
        "ch6_approach_relay", "main", "從港區廣場到中繼站",
        "公開帳本的事，燈已經跟蘇說了。蘇在廣場的喇叭那頭等你。",
        "到了中繼站前庭，看過水位。",
        GAUGE,
        (QuestStep("用廣場的喇叭問蘇怎麼走。", WITNESS, "plaza_intercom"),
         QuestStep("從高架進前庭，看水位尺。", GAUGE, "yard_gauge")),
        visible_flags=(REQUEST,), completion_requires_steps=True,
    ))
    add_relay_water(source, dispatch, GAUGE)
    add_studio_trial(source, dispatch, REQUEST)
    add_control_station(source, dispatch, REQUEST)
    add_rain_route(source, dispatch)
    ch6_roof_story.add_roof(source, dispatch)
    add_broadcast_result(source, dispatch)
    ch6_shen_call.add_shen_call(source, dispatch, CHAPTER)
    ch6_bath_care.add_bath_care(source, dispatch)
    ch6_counter_fall.add_counter_fall(source, dispatch)
    ch6_home_papers.add_notebook(source, dispatch)   # 老K的筆記本（ST-78）
    ch6_home_papers.add_seal(source, dispatch)       # 地下室的封條（ST-79）
    ch6_b10_line.add_b10_line(source, dispatch)
    ch6_lamp_bed.add_lamp_bed(source, dispatch)
    return ChapterSpec(CHAPTER_INFO, source, "ch6", dispatch, {**POINTS, **ch6_shen_call.POINTS},
                       flag_defaults={**ch6_roof_story.FLAG_DEFAULTS, **ch6_bath_care.FLAG_DEFAULTS, **ch6_home_papers.FLAG_DEFAULTS},
                       derived_flags={**ch6_roof_story.DERIVED, **ch6_bath_care.DERIVED, **ch6_home_papers.DERIVED},
                       restoration_counter=ch6_home_papers.DEATHS)


if __name__ == "__main__":
    spec = build_spec()
    write_documents(spec.source, CHAPTER, ROOT / "data/story_items", 600)
    write_transactions({ch6_lamp_bed.TRANSACTION: (ch6_lamp_bed.TRANSACTION_FILE, -ch6_lamp_bed.PRICE)}, ROOT / "data/story_transactions", "ch6.")
    missing = write_chapter(spec, ROOT / f"data/story/{CHAPTER}.json")
    import json
    for stage in (ch6_plaza_speaker.STAGE, BOARD_STAGE, SHEET_STAGE, ch6_bath_care.STAGE, ch6_counter_fall.STAGE, ch6_b10_line.STAGE, ch6_home_papers.BOOK):   # 本章自己的過場舞台（格式同第五章：縮排 1、結尾換行）
        (ROOT / f"data/cutscene/stages/{stage.ident}.json").write_text(
            json.dumps(stage.definition(), ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")
    raise SystemExit(int(bool(missing)))
