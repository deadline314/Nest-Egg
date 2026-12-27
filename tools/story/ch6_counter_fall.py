"""6.10 隔壁的（NE-571，過場規劃的 CH6-4）：照護完回到店裡，老K拿著抹布走向櫃台，扶著桌沿滑坐到地上，問凜是誰家的孩子。

分兩段：FALL 只有動作，看完或略過都接到 TALK 的同一段對答；TALK 看完或略過才寫 COUNTER_DONE。中途離開什麼都不寫，
老K還站在店裡，可以重來。寫了以後他坐在櫃台邊（關卡的 old_k_counter），只能談現在的狀況，不會再跌一次。
舞台就是關卡的店面（從那一區照下來），擺設讀地圖的位置；擋路的凳子搬開的位置和關卡一樣（prop_reactions.json 的 ch6_counter_stool）。

之後廚房砧板上的紅蘿蔔可以看，給的是老K的第六段記憶（M6）；第五章讀過他筆記上同一件事的，凜會認出來。
"""
from __future__ import annotations

import json

from build_ch1_story import cam, face, fade, letterbox, move, pose, sfx, stage, wait
from ch1_closure import Option, all_of, flag, negate, say, set_flag
from ch2_stages import ROOT, Stage
from ch5_anchor_record import CARROT_NOTE
from ch6_pawnshop_night import CARED, COUNTER_DONE, JACKET_HUNG, OLD_K_DRY
from level_set import LevelSet
import towel_staging as rag_art

FALL, TALK, NOW = "ch6_t_counter_fall", "ch6_t_counter_fall_talk", "ch6_t_counter_fall_now"
CARROT, CARROT_KNOWN = "ch6_t_carrot", "ch6_t_carrot_known"

STAGE_ID = "ch6_pawnshop_counter"
FLOOR, SCALE = 292, 2.0
COUNTER, STOOL_PROP = "pawnshop_front__counter_register", "radio_workbench__worn_stool_alone"
SET = LevelSet(STAGE_ID, floor=FLOOR, scale=SCALE, anchor=COUNTER, anchor_x=90.0)
PLATE_TOP = FLOOR - (20 * 16 - SET.plate["rect"][1]) * SCALE
STOOL_MOVE = json.loads((ROOT / "data/environment/prop_reactions.json").read_text(encoding="utf-8"))["ch6_counter_stool"]["move"]["offset"][0] * SCALE
STOOL, RAG = "counter_stool", "counter_rag"

EDGE = [297.0, 252.0]                    # 櫃台右端的桌沿
STOOL_X = SET.at(STOOL_PROP, 61)         # 凳子原本在工作桌前（圖的左緣）
STOOL_SCALE = 13.75 * SCALE / 165        # 凳子圖寬 165 像素、在關卡裡寬 13.75
STOOL_TOP = FLOOR - 21 * SCALE
STOOL_GRIP = [48, 8]                     # 提凳子的地方：坐墊左邊（凳子圖的像素）
STOOL_MASS = [82, 120]                   # 凳子的重心
K_START, K_EDGE, K_DOWN = 470.0, 319.0, 337.0      # 坐下時背剛好貼著櫃台右端
RIN_START, RIN_STOOL, RIN_KNEEL = 556.0, STOOL_X - 25.0, 393.0      # 凳子在她身前，不是在她身下
HAND_DOWN = [RIN_KNEEL - 10.0, 255.0]     # 跪下去時手撐著自己立起來的那個膝蓋；撐地板的話頭會碰到他
KNEE = [347.0, 258.5]                    # 他近側的膝蓋，布的前緣
RAG_SCALE = round(SCALE * 9.0 / rag_art.SOURCE[0], 4)
RAG_GRIP = rag_art.RIN_GRIP
RAG_FLOOR = [312.0, FLOOR + 1.0 - 132 * RAG_SCALE]     # 抹布掉在他手邊的地上
RAG_HAND = [K_START - 8.0, 228.0]       # 開場時抹布在他身前的位置
RAG_MASS = [240, 130]                    # 抹布從手裡垂下去的重心（來源圖像素）：走路時跟著手晃
RIN_PALM = [73, 40]
RIN_ON_KNEE = 2.45                       # 手掌朝下，貼著他膝蓋的弧度

SHOT_SHOP = dict(x=402.0, y=224.0, zoom=1.52)     # 牆上的霓虹招牌剛好在畫面外，切到一半會像沒關掉的介面
SHOT_DOWN = dict(x=380.0, y=226.0, zoom=1.8)
SHOT_TALK = dict(x=366.0, y=226.0, zoom=2.0)
SHOT_HAND = dict(x=316.0, y=275.0, zoom=6.5)       # 只有他的手、袖口和地上的抹布
FEET = 236.0
# 凜的外套（只有結尾用，tools/story/ch6_ending_shop.py）：四種樣子同一個比例，握點是圖上的像素
COAT_ART = "res://art/environment/scene_props/ch6_ending/rin_coat_%s.png"
COAT_SCALE = 0.0833                      # 外套身長約 30 單位（主角身高 116）
COAT_WIDTH = 680                          # 四張圖同一個畫布寬
COAT_CELLS = {"drop": [4, 4, 16], "put_on": [4, 4, 16], "fold": [4, 4, 16]}      # 落到他肩上、披著變成提著、摺起來的連續格子（tools/assets/build_ch6_coat.py）
COAT_GRIPS = {"default": [90, 30], "draped": [250, 40], "folded": [130, 90], "shared": [22, 40], "drop": [330, 50], "put_on": [330, 50], "fold": [330, 50]}
COAT_ON_BACK = [306.0, 237.0]            # 蓋在他肩上的位置：領口後面在他後頸
SIT_REASON = "站不住，扶著桌沿滑坐下來。"
SIT_SUPPORT = "坐在店裡的地板上，背靠櫃台右端。"


def _placed(layer: dict) -> dict:
    return {**layer, "id": STOOL} if str(layer.get("path", "")).endswith(STOOL_PROP + ".png") else layer


STAGE = Stage(
    ident=STAGE_ID, floor=FLOOR, scale=SCALE, shot=(SHOT_SHOP["x"], SHOT_SHOP["y"], SHOT_SHOP["zoom"]),
    layers=(
        {"kind": "gradient", "top": "#0c0a0a", "bottom": "#0c0a0a", "parallax": 0.0},
        *(_placed(layer) for layer in SET.layers(PLATE_TOP, walls=True)),
        dict(kind="sprite", id=RAG, path=rag_art.TOWEL, pos=[0, 0], scale=RAG_SCALE, source_width=rag_art.SOURCE[0],
             filter="linear", states=rag_art.STATES, depth="front",
             traces="老K手上的抹布；掉在他靠鏡頭這一側的地上", support="老K手上的抹布，之後掉在地上"),
        dict(kind="sprite", id="rin_coat", path=COAT_ART % "held", pos=[0, 0], scale=COAT_SCALE, source_width=COAT_WIDTH, filter="linear",
             states={**{state: {"path": COAT_ART % state} for state in ("draped", "folded", "shared")},
                     **{state: {"path": COAT_ART % state, "cells": cells} for state, cells in COAT_CELLS.items()}}, visible=False, depth="front",
             traces="凜的外套：先在她手上，再到老K身上和腿上", support="拿在手上、蓋在老K身上或放在他腿上"),
    ),
    furniture=(dict(id="counter_edge", kind="counter", rect=[90.0, EDGE[1], 210.0, FLOOR - EDGE[1]],
                    exempt="當舖矮櫃台的桌面；照關卡同一個大小（約 0.34H），上面還有收銀機和檯燈"),),
)


def _k(x: float, facing: int, **extra) -> dict:
    return dict(do="actor", id="k", kind=OLD_K_DRY, pos=[x, FLOOR], facing=facing, scale=SCALE, weapon="", speaker="old_k",
                hands_still=True, **extra)


def _rin(x: float, facing: int, **extra) -> dict:
    return dict(do="actor", id="rin", kind="rin", pos=[x, FLOOR], facing=facing, scale=SCALE, weapon="", hands_still=True,
                jacket_off_flag=JACKET_HUNG, **extra)


def _reach(who: str, to, time=0.5, **extra) -> dict:
    step = dict(do="reach", id=who, hand="front", to=[round(to[0], 1), round(to[1], 1)], time=time, wait=True, **extra)
    return {**step, "contact": RIN_PALM} if who == "rin" else step


def far_hand_tucked(time: float = 0.0) -> dict:
    """跪著時遠側的手撐在自己腿後面、整隻藏住，不然只露出一隻手掌。"""
    return dict(do="reach", id="rin", hand="back", to=[RIN_KNEEL - 2.0, 274.0], angle=RIN_ON_KNEE, time=time, wait=False)


def _let_go(who: str, time=0.3) -> dict:
    return dict(do="reach", id=who, hand="front", release=True, time=time, wait=True)


def _rag(state: str, to=None, time=0.0) -> tuple:
    steps = (dict(do="prop", id=RAG, state=state),)
    return steps if to is None else (*steps, dict(do="prop_move", id=RAG, to=[round(v, 1) for v in to], time=time, wait=time > 0))


def _stool(time=0.0) -> dict:
    return dict(do="prop_move", id=STOOL, to=[round(STOOL_X + STOOL_MOVE, 1), STOOL_TOP], time=time, wait=time > 0)


def fall_steps() -> tuple[dict, ...]:
    """他拿著抹布走到櫃台，扶住桌沿，腿軟，轉身背靠櫃台滑坐下來；她把擋路的凳子推開，跪到他跟前。"""
    return (
        fade(1.0, 0.0),
        stage(STAGE_ID, SHOT_SHOP["x"], SHOT_SHOP["y"], zoom=SHOT_SHOP["zoom"], fade_in=0.0, feet=FEET),
        _k(K_START, -1), _rin(RIN_START, -1),
        *_rag(rag_art.HANGING, [RAG_HAND[0] - RAG_GRIP[0] * RAG_SCALE, RAG_HAND[1] - RAG_GRIP[1] * RAG_SCALE]),
        dict(do="reach", id="k", hand="front", space="prop", prop=RAG, to=RAG_GRIP, angle=2.4, time=0.0, wait=True),
        dict(do="prop_hold", id=RAG, actor="k", hand="front", point=RAG_GRIP, hang=RAG_MASS),
        dict(do="reach", id="k", hand="front", space="carry", load=0.0, time=0.1, wait=True),
        letterbox(), fade(0.0, 0.8), wait(0.5),
        move("k", K_EDGE, FLOOR, t=3.0),
        wait(0.3), cam(**SHOT_DOWN, t=1.6, feet=FEET),
        pose("k", "half_squat", pose_reason="腿軟，還想撐住。", pose_support="兩腳踩著地板。"), wait(0.7),
        pose("k", "squat", pose_reason="腿軟，抓住櫃台的桌沿往下滑。", pose_support="兩腳踩著地板，一手抓著櫃台的桌沿。"), wait(0.35),
        _reach("k", EDGE, 0.35, angle=2.4), wait(0.7),
        dict(do="prop_release", id=RAG), *_rag(rag_art.USED, RAG_FLOOR, 0.3), sfx("brush_cloth", -20), wait(0.2),
        _let_go("k", 0.25), face("k", 1),
        dict(move("k", K_DOWN, FLOOR, t=0.6, pose_name="squat", then="slump", pose_reason=SIT_REASON, pose_support=SIT_SUPPORT), wait=False),
        wait(0.3), sfx("brush_cloth", -16), wait(0.5),
        # 她走過去，把擋路的凳子提到工作桌另一頭放下，才跪得到他跟前
        move("rin", RIN_STOOL, FLOOR, t=2.0), face("rin", 1), *_bend(),
        dict(do="reach", id="rin", hand="front", space="prop", prop=STOOL, to=STOOL_GRIP, angle=1.2, contact=RIN_PALM, time=0.3, wait=True),
        dict(do="prop_hold", id=STOOL, actor="rin", hand="front", point=STOOL_GRIP, hang=STOOL_MASS),
        pose("rin", "idle"),
        dict(do="reach", id="rin", hand="front", space="carry", load=0.55, contact=RIN_PALM, time=0.6, wait=True),
        move("rin", RIN_STOOL + STOOL_MOVE, FLOOR, t=1.7), _bend()[0],      # 邊蹲邊往前放，凳子才不會停在她身下
        _reach("rin", [STOOL_X + STOOL_MOVE + STOOL_GRIP[0] * STOOL_SCALE, STOOL_TOP + STOOL_GRIP[1] * STOOL_SCALE], 0.9, angle=1.2),
        dict(do="prop_release", id=STOOL), _stool(), sfx("felt_slide", -22), _let_go("rin"),
        pose("rin", "idle"), move("rin", RIN_KNEEL, FLOOR, t=1.6),
        *_kneel(), wait(0.4),
    )


def _bend() -> tuple:
    return pose("rin", "squat", pose_reason="蹲下來提凳子。", pose_support="兩腳踩著店裡的地板。"), wait(1.0)


def _kneel() -> tuple:
    return (
        face("rin", -1),
        # 先彎膝、一手撐著膝蓋，一邊膝蓋先著地，再把另一邊收過來坐到腳跟上
        pose("rin", "kneel", pose_reason="要跪到老K跟前，先單膝著地、一手撐著膝蓋。", pose_support="一腳踩著、一膝跪在店裡的地板上。"), wait(0.5),
        _reach("rin", HAND_DOWN, 0.4, angle=RIN_ON_KNEE), wait(0.25), dict(_let_go("rin", 0.6), wait=False),
        pose("rin", "kneel_both", pose_reason="跪到老K跟前，看著他。", pose_support="兩膝與腳背在店裡的地板上，臀部坐在腳跟上。"),
        far_hand_tucked(0.8), wait(1.0),
        _reach("rin", KNEE, 0.5, angle=RIN_ON_KNEE),
    )


def _look_up(who: str = "k") -> dict:
    return dict(do="gesture", id=who, name="look_up_slow")


def seated_steps(shot: dict) -> tuple[dict, ...]:
    """他靠著櫃台坐在地上，她跪在他跟前、手放在他膝上；凳子和抹布都在跌倒之後的位置。"""
    return (
        stage(STAGE_ID, shot["x"], shot["y"], zoom=shot["zoom"], fade_in=0.0, feet=FEET),
        _stool(), *_rag(rag_art.USED, RAG_FLOOR),
        _k(K_DOWN, 1, pose="slump", pose_reason=SIT_REASON, pose_support=SIT_SUPPORT),
        _rin(RIN_KNEEL, -1, pose="kneel_both", pose_reason="跪到老K跟前，看著他。", pose_support="兩膝與腳背在店裡的地板上，臀部坐在腳跟上。"),
        far_hand_tucked(), _reach("rin", KNEE, 0.0, angle=RIN_ON_KNEE),
        letterbox(),
    )


def talk_steps() -> tuple[dict, ...]:
    """三句對答，最後停在他摸索抹布的手。略過前一段的人從這裡開始看，所以每個人都先擺好。"""
    grope = [K_DOWN - 38.0, FLOOR - 8.0]      # 指尖碰到地板；抹布就在右邊，他沒有摸到
    return (
        *seated_steps(SHOT_TALK), wait(0.8),
        _look_up(), wait(1.2),
        say("old_k", "小朋友，妳是誰家的孩子啊？"), wait(1.0),
        say("rin", "……我住在隔壁，我常常來你這裡玩。"), wait(0.6),
        _look_up(), wait(0.4),
        say("old_k", "都這麼晚了，妳怎麼還在外面跑。帶傘了嗎？"), wait(0.8),
        cam(**SHOT_HAND, t=2.0, feet=FEET), wait(0.8),
        _reach("k", grope, 0.8, angle=1.4), wait(0.3),
        _reach("k", [grope[0] + 8.0, grope[1]], 0.5, angle=1.4), wait(0.2),
        _reach("k", [grope[0] + 1.0, grope[1]], 0.6, angle=1.4), wait(1.4),
        fade(1.0, 1.0),
    )


def add_counter_fall(source, dispatch) -> None:
    pending = all_of(flag(CARED), negate(flag(COUNTER_DONE)))
    source.add("ch6_t_counter_fall_offer", "6.10", (("label", "老K拿著抹布站在架子前面，同一格已經擦了兩次。"),), when=pending, options=(
        Option("look", "看看老K", FALL, "留在店裡陪他。"),
        Option("leave", "先忙別的", None, "等一下再回來看他。"),
    ), cancel_choice_on_back=True)
    source.add(FALL, "6.10", steps=fall_steps(), when=pending, mode="animated", next_scene=TALK, skip_then="play")
    source.add(TALK, "6.10", steps=talk_steps(), when=pending, mode="animated", completion=(set_flag(COUNTER_DONE),))
    dispatch["old_k_after"] = ["ch6_t_counter_fall_offer"]

    settled = flag(COUNTER_DONE)
    source.add(NOW, "6.10", (("old_k", "妳媽媽會不會在找妳？……妳要坐的話，記得不要坐太久。"),), when=settled, mode="animated")
    dispatch["old_k_counter"] = [NOW]

    memory = say("old_k", "我們家那個不吃紅蘿蔔喔。我都已經切得很細了，她還是可以全部挑出來。")
    source.add(CARROT_KNOWN, "6.10", steps=[memory, say("rin", "他本子上明明有寫下次不要買。")],
               when=all_of(settled, flag(CARROT_NOTE)), mode="animated")
    source.add(CARROT, "6.10", steps=[memory], when=settled, mode="animated")
    dispatch["carrot_board"] = [CARROT_KNOWN, CARROT]

