#!/usr/bin/env python3
"""Compile the first playable Chapter Six route to the broadcast relay yard."""

from pathlib import Path
import sys

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/level"))

from build_ch6 import CHAPTER, POINTS, REQUEST, WITNESS  # noqa: E402
from build_ch1_story import sfx  # noqa: E402
from ch6_broadcast_result import BOARD_STAGE, ROOF, SHEET_STAGE, add_broadcast_result  # noqa: E402
from ch6_control_station_story import add_control_station  # noqa: E402
from ch6_relay_water_story import add_relay_water  # noqa: E402
from ch6_rain_route_story import add_rain_route  # noqa: E402
import ch6_b10_line  # noqa: E402
import ch6_bath_care  # noqa: E402
import ch6_counter_fall  # noqa: E402
import ch6_shen_call  # noqa: E402
from ch6_studio_trial import PEOPLE  # noqa: E402
from ch6_studio_trial_story import add_studio_trial  # noqa: E402
import ch6_plaza_speaker  # noqa: E402
from ch1_closure import Binding, Option, ProductionSource, Quest, QuestStep, all_of, flag, negate, say, set_flag  # noqa: E402
from chapter_compiler import ChapterSpec, write_chapter  # noqa: E402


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
        ("label", "廣場喇叭在待機。先用電話亭聯絡燈。"),
    ), when=negate(flag(REQUEST)))
    # CH6-1 念名單的聲音（ST-72）：廣場喇叭下的舞台；前四句是擴寫，後兩句是原本的台詞（tools/story/ch6_plaza_speaker.py）
    source.add(OFFER, "6.01", steps=ch6_plaza_speaker.offer_steps(
        say,
        names=(("su", "還在等回覆的名字，今天再念一次。"), ("su", "陳海生、周美蘭、林兆安。你們的家人來過。")),
        recognise=("rin", "是收音機裡那個人。"),
        lamp=("lamp", "老 K 今天在櫃檯後面睡著了。我在店裡看著。"),
        offer=(("su", "我是蘇，負責這裡的播報。妳到橋頭等白燈亮，我請人把高架放下來。"),
               ("rin", "原帳在我身上。哪些能播，到前庭再對。從貨梯過去嗎？")),
    ), when=ready, options=(
        Option("follow", "從貨梯上高架。", AGREEMENT, "打開廣場的維修貨梯。"),
        Option("leave", "先留在廣場。", None, "稍後可以再接入喇叭。"),
    ), cancel_choice_on_back=True)
    source.add(AGREEMENT, "6.01", steps=(
        say("su", "高架放下了。貨梯門上的白燈亮著。上面看得到線路，下面也走得到前庭。"),
        sfx("switch", -22.0),
    ), when=ready, mode="animated", completion=(set_flag(WITNESS),), cancel_on_skip=True)
    source.add("ch6_t_approach_revisit", "6.01", (
        ("su", "白燈還亮著。到前庭先看水位尺。"),
    ), when=flag(WITNESS), mode="animated")
    source.add("ch6_t_read_line_status", "6.01", (
        ("label", "前庭還沒送電。帶電的街側線路和備用中繼分開標著。"),
    ), mode="animated")
    source.add(GAUGE_READ, "6.01", (
        ("rin", "水已經淹過第一格，泵房的指示燈還沒亮。"),
    ), when=all_of(flag(WITNESS), negate(flag(GAUGE))), mode="animated",
        completion=(set_flag(GAUGE),), cancel_on_skip=True)
    source.add("ch6_t_yard_gauge_revisit", "6.01", (
        ("label", "刻針還在白線上。回程出口在高架坡道腳下。"),
    ), when=flag(GAUGE), mode="animated")
    source.quests.append(Quest(
        "ch6_approach_relay", "main", "從港區廣場到中繼站",
        "燈已轉告公開帳本的請託。蘇在廣場的喇叭等凜。",
        "已到中繼站前庭，確認水位。",
        GAUGE,
        (QuestStep("用廣場的喇叭向蘇確認維修路線。", WITNESS, "plaza_intercom"),
         QuestStep("從高架進前庭，查看水位尺。", GAUGE, "yard_gauge")),
        visible_flags=(REQUEST,), completion_requires_steps=True,
    ))
    add_relay_water(source, dispatch, GAUGE)
    add_studio_trial(source, dispatch, REQUEST)
    add_control_station(source, dispatch, REQUEST)
    add_rain_route(source, dispatch)
    add_broadcast_result(source, dispatch)
    ch6_shen_call.add_shen_call(source, dispatch, CHAPTER)
    ch6_bath_care.add_bath_care(source, dispatch)
    ch6_counter_fall.add_counter_fall(source, dispatch)
    ch6_b10_line.add_b10_line(source, dispatch)
    return ChapterSpec(CHAPTER_INFO, source, "ch6", dispatch, {**POINTS, **ch6_shen_call.POINTS},
                       flag_defaults={ROOF: False, **ch6_bath_care.FLAG_DEFAULTS}, derived_flags=ch6_bath_care.DERIVED)


if __name__ == "__main__":
    missing = write_chapter(build_spec(), ROOT / f"data/story/{CHAPTER}.json")
    import json
    for stage in (ch6_plaza_speaker.STAGE, BOARD_STAGE, SHEET_STAGE, ch6_bath_care.STAGE, ch6_counter_fall.STAGE, ch6_b10_line.STAGE):   # 本章自己的過場舞台（格式同第五章：縮排 1、結尾換行）
        (ROOT / f"data/cutscene/stages/{stage.ident}.json").write_text(
            json.dumps(stage.definition(), ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")
    raise SystemExit(int(bool(missing)))
