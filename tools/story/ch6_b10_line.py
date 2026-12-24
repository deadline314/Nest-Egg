"""6.12 廣播站外的電話亭（NE-572）：B10 接上港區線路，凜親自到亭子試話以後才算登記。

播出有結果、也陪老K坐過以後，凜走出當舖到廣場就知道線路通了：留線時由燈自己講，轉接時由廣播站的值班員轉達。
接通（CONNECTED）和登記（REGISTERED）分開存；沒去登記不影響主線，第六章的主線在 6.10 就結束了。
登記以後 B10 可以撥號備份，也能和電話亭巷那座互轉（兩邊各一個出入口，tools/level/ch6_b10_booth.py）。
拿話筒的動作和第五章那通電話同一套（ch5_booth_call.py），背景是廣播站前庭照下來的。
"""
from __future__ import annotations

from build_ch1_story import actor, cam, fade, letterbox, sfx, stage, wait
from ch1_closure import Quest, QuestStep, all_of, flag, negate, say, set_flag
from ch2_stages import Stage
from ch6_broadcast_result import SETTLED
from ch6_control_station_story import RELAYED
from ch6_b10_booth import CONNECTED, REGISTERED
from ch6_pawnshop_night import COUNTER_DONE
from level_set import LevelSet
import ch5_booth_call as booth

PHONE, BOARD, DELIVERY = "b10_phone", "b10_notice", "b10_delivery"
KEPT, FORWARDED, TEST = "ch6_t_b10_notice_kept", "ch6_t_b10_notice_forwarded", "ch6_t_b10_test"
NOTICE = "delivery_notice"
NOTICE_LINE = (NOTICE, "廣播站外的電話已接通。試打一通，就會登記進你的港區線路。")   # 公告欄用
CLERK = "relay_clerk"
# 氣泡一次最多 30 字
KEPT_LINES = (("lamp", "廣播站外面那支電話可以打了。"), ("lamp", "妳不用現在去啦，下次路過的時候打一通，我就幫妳登記。"))
FORWARDED_LINES = ((CLERK, "妳是港區來的那位吧？外面那支電話可以打了。"), (CLERK, "燈現在不方便打電話，他請我跟妳說一聲。"),
                   (CLERK, "妳路過的時候打一通，我就幫妳登記。"))

STAGE_ID = "ch6_b10_booth"
BOOTH_PROP = "anchor_phone_booth__phone_booth"
OFF_HOOK_ART = "res://art/environment/scene_props/ch5_call/ch5_call__b10_off_hook.png"
# 亭子放在和第五章同一個舞台位置，拿話筒、撥號、掛回去的動作才能整套共用
SET = LevelSet("ch6_broadcast_outside", floor=booth.FLOOR, scale=booth.SCALE, anchor=BOOTH_PROP, anchor_x=booth.BOOTH_POS[0],
               drawn_by_level=({"id": BOOTH_PROP, "x": 19, "dx": 3, "ground": True},))   # 存檔電話亭在第 19 欄（tools/level/ch6_b10_booth.py）
PLATE_TOP = booth.FLOOR - (320 - SET.plate["rect"][1]) * booth.SCALE
SHOT_AFTER = dict(x=200.0, y=176.0, zoom=1.15)     # 掛上以後退開一點，看得到整座亭子和頭上的告示燈


def _layer(layer: dict) -> dict:
    if not str(layer.get("path", "")).endswith(f"/{BOOTH_PROP}.png"):
        return layer
    return {**layer, "id": booth.BOOTH, "states": {"off_hook": {"path": OFF_HOOK_ART}}}


STAGE = Stage(
    ident=STAGE_ID, floor=booth.FLOOR, scale=booth.SCALE, shot=(SHOT_AFTER["x"], SHOT_AFTER["y"], SHOT_AFTER["zoom"]),
    layers=(
        {"kind": "gradient", "top": "#04050c", "bottom": "#000000", "parallax": 0.0},
        *(_layer(layer) for layer in SET.layers(PLATE_TOP)),
        booth.handset_layer(),
        {"kind": "rain", "depth": "front", "opacity": 0.38, "rain": 0.7, "floor": booth.FLOOR},
    ),
)


def _test_steps() -> tuple[dict, ...]:
    """拿起話筒，撥號，聽到回鈴；說完掛回去，退開看到整座亭子。"""
    return (
        stage(STAGE_ID, booth.SHOT_CALL["x"], booth.SHOT_CALL["y"], zoom=booth.SHOT_CALL["zoom"], fade_in=0.4, feet=booth.CALL_FEET),
        dict(actor("rin", "rin", booth.RIN_AT, booth.FLOOR, facing=-1, scale=booth.SCALE), hands_still=True),
        letterbox(), wait(0.4),
        *booth.pick_up(), *booth.dial(), wait(0.8),
        say("rin", "我有聽到。就是白燈下面這支，我記住了。"), wait(0.4),
        *booth.hang_up(),
        cam(**SHOT_AFTER, t=1.6, feet=booth.CALL_FEET), wait(1.6),
        fade(1.0, 0.8),
    )


def add_b10_line(source, dispatch) -> None:
    source.speakers[NOTICE] = {"name": "送達確認", "name_en": "Delivery Notice", "name_ja": "接続通知", "color": "#a9b4c8",
                               "portrait": "res://art/portraits/system.png", "formal": True}
    source.speakers[CLERK] = {"name": "值班員", "name_en": "Operator on Duty", "name_ja": "当直の人", "color": "#cfc8b8",
                              "portrait": "res://art/portraits/system.png"}
    settled = all_of(flag(SETTLED), flag(COUNTER_DONE), negate(flag(CONNECTED)))
    source.add(KEPT, "6.12", KEPT_LINES,
               when=all_of(settled, negate(flag(RELAYED))), mode="bubbles", completion=(set_flag(CONNECTED),))
    source.add(FORWARDED, "6.12", FORWARDED_LINES,
               when=all_of(settled, flag(RELAYED)), mode="bubbles", completion=(set_flag(CONNECTED),))

    dispatch[DELIVERY] = [KEPT, FORWARDED]

    source.add("ch6_t_b10_not_connected", "6.12", steps=(
        sfx("phone_pickup", -18), wait(0.3),
        say("rin", "……沒有聲音，這支電話還沒有接好。"), sfx("phone_hangup", -22),
        say("label", "電話亭巷的那一座可以打電話。從高架回港區廣場，再走樓梯下去。"),
    ), when=negate(flag(CONNECTED)), mode="animated")
    source.add(TEST, "6.12", steps=_test_steps(), when=all_of(flag(CONNECTED), negate(flag(REGISTERED))), mode="animated",
               completion=(set_flag(REGISTERED),))
    dispatch[PHONE] = [TEST, "ch6_t_b10_not_connected"]

    source.add("ch6_t_b10_board_connected", "6.12", (NOTICE_LINE,),
               when=all_of(flag(CONNECTED), negate(flag(REGISTERED))), mode="animated")
    source.add("ch6_t_b10_board_registered", "6.12", ((NOTICE, "廣播站外的電話亭已登記進你的港區線路。"),),
               when=flag(REGISTERED), mode="animated")
    dispatch[BOARD] = ["ch6_t_b10_board_registered", "ch6_t_b10_board_connected"]

    source.quests.append(Quest(
        "ch6_b10_register", "side", "廣播站外的電話亭",
        "廣播站外的電話亭有訊號了。", "", REGISTERED,
        (QuestStep("到廣播站外的 B10 電話亭試話、登記。", REGISTERED, PHONE),),
        visible_flags=(CONNECTED,), completion_requires_steps=True))
