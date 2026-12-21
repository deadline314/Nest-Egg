"""6.08 亭裡不是平常那個聲音（NE-569）：播出結算後電話亭響了，接起來是沈望。

兩種播出結果（留線、轉接）接到的是同一通電話。響鈴與話機上的小燈在關卡裡（prop_reactions.json 的 ch6_booth_ring）。
拿起話筒先聽到接線提示，再選「接聽來電」；整通聽完才寫入 ANSWERED，提早掛斷什麼都不寫，電話繼續響。
畫面沿用第五章那通電話的舞台與拿話筒的動作（ch5_booth_call.py）。接過之後只有回讀，不會再寫一次。
"""
from __future__ import annotations

from build_ch1_story import cam, fade, wait
from ch1_closure import Binding, Option, Quest, QuestStep, all_of, flag, negate, say, set_flag
from ch2_source import SPEAKERS as CH2_SPEAKERS
from ch6_broadcast_result import SETTLED
import ch5_booth_call as booth

ANSWERED = "ch6_shen_call_answered"    # 沈望的來電已接（整通聽完）
HOME = "ch6_home_visited"              # 回到當舖並開始做事（ch6_bath_care.py 推得）：「回當舖」的目標做到這裡為止
PHONE = "booth_call"
OFFER, CALL, REVISIT = "ch6_t_shen_call_offer", "ch6_t_shen_call", "ch6_t_shen_call_revisit"
NOTICE = "line_notice"
NOTICE_LINE = (NOTICE, "來話署名是沈望。這通電話由舊線轉入。")
SHEN_LINE = ("shen", "來找我。")
CHEST = [booth.RIN_AT - 14.0, 212.0]    # 聽完把話筒從耳邊放下，拿在胸前
SHOT_AFTER = dict(x=196.0, y=184.0, zoom=1.5)   # 掛上以後退開一點，她和亮著暖燈的亭子

# 任務目標只看玩家所在區域屬於哪一章；電話亭巷是第五章的區域、廣場是第六章的，所以兩章各放一份，地點用各自走得到的那一端。
PLAZA_STAIRS, SHOP = "plaza_stairs", "old_k_shop"      # 回當舖要找的是老 K（build_ch6.POINTS）
POINTS = {PLAZA_STAIRS: ("harbor_plaza", 4, 19)}
ALLEY_STAIRS = "alley_plaza_stairs"
ALLEY_POINTS = {ALLEY_STAIRS: ("phone_alley", 53, 19)}


def _offer_steps() -> tuple[dict, ...]:
    return (*booth.at_the_phone(booth.SHOT_CALL), wait(0.3), *booth.pick_up(), wait(0.6), say(*NOTICE_LINE))


def _call_steps() -> tuple[dict, ...]:
    """接通：她聽著 → 沈望只說一句 → 她把話筒放下來，說完掛回去 → 退開看到亭子的暖燈。"""
    return (
        *booth.at_the_phone(booth.SHOT_CALL, fade_in=0.0), *booth.holding(), wait(1.4),
        say(*SHEN_LINE), cam(**booth.SHOT_PUSH, t=2.0, feet=booth.CALL_FEET), wait(1.6),
        booth.move_hand(CHEST, 0.7), wait(0.5),
        say("rin", "我知道她聽到了。我要先回當舖。"), wait(0.4),
        cam(**booth.SHOT_CALL, t=0.0, feet=booth.CALL_FEET), *booth.hang_up(),
        cam(**SHOT_AFTER, t=1.6, feet=booth.CALL_FEET), dict(do="face", id="rin", dir=1), wait(1.8),
        fade(1.0, 0.8),
    )


def guidance(prefix: str, phone: str, way_home: str) -> tuple[Quest, Quest]:
    return (
        Quest(f"{prefix}_booth_call", "main", "接聽電話亭的來電",
              "播出的結果出來後，電話亭巷的電話響了。", "沈望的來電已接聽。", ANSWERED,
              (QuestStep("在電話亭接聽沈望的來電，再回當舖。", ANSWERED, phone),),
              visible_flags=(SETTLED,), completion_requires_steps=True),
        Quest(f"{prefix}_go_home", "main", "回當舖",
              "沈望的電話接完了，凜要先回當舖。", "凜已回到當舖。", HOME,
              (QuestStep("從港區廣場回當舖。", HOME, way_home),),
              visible_flags=(ANSWERED,), completion_requires_steps=True),
    )


def add_shen_call(source, dispatch, chapter):
    source.speakers["shen"] = {**CH2_SPEAKERS["shen"], "name_en": "Shen Wang", "name_ja": "沈望"}
    source.speakers[NOTICE] = {"name": "接線提示", "name_en": "Line Notice", "name_ja": "回線案内", "color": "#a9b4c8",
                               "portrait": "res://art/portraits/system.png", "formal": True}
    source.bindings[PHONE] = Binding("object", chapter, "res://data/npcs/ch5_paymaster_phone.tres")
    waiting = all_of(flag(SETTLED), negate(flag(ANSWERED)))
    source.add(OFFER, "6.08", steps=_offer_steps(), when=waiting, options=(
        Option("answer", "接聽來電。", CALL, "把電話接進來。"),
        Option("leave", "先掛上。", None, "電話會繼續響，可以再回來接。"),
    ), cancel_choice_on_back=True)
    source.add(CALL, "6.08", steps=_call_steps(), when=waiting, mode="animated",
               completion=(set_flag(ANSWERED),), cancel_on_skip=True)
    source.add(REVISIT, "6.08", (("label", "這是上一通來電的紀錄。"), NOTICE_LINE, SHEN_LINE),
               when=flag(ANSWERED), mode="animated")
    dispatch[PHONE] = [REVISIT, OFFER]
    source.quests.extend(guidance("ch6", PLAZA_STAIRS, SHOP))
