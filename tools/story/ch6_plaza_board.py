"""第六章結尾第一段（ST-92）：外面變了什麼——排隊的人聽到名字，離開申請機，到廣場的大螢幕前面找。

只講這一件事。開頭申請機叫「下一位」，有人往前走；最後再叫一次，前面已經沒有人了。
隊伍那邊沿用 ch6_plaza_speaker 的舞台；螢幕這邊是同一個關卡的右半邊，擺設照地圖的位置。
名單念完就三頁都亮，沒念完只亮第一頁（和關卡裡的螢幕同一個旗標）；阿梨接到了就撐著傘站在人群裡，她不說話。
"""
from __future__ import annotations

from math import pi

from build_ch1_story import actor, face, fade, letterbox, move, pose, sfx, stage, wait
from ch1_closure import all_of, flag, negate, say
from ch2_stages import Stage
import ch6_plaza_speaker as plaza
from ch6_broadcast_result import COMPLETE, NURSE, WOMAN
from ch6_control_station_story import RELAYED
from ch6_rain_route import ON_TIME
from level_set import LevelSet

STAGE_ID = "ch6_plaza_board"
FLOOR, SCALE = plaza.FLOOR, plaza.SCALE
SCREEN = "harbor_plaza__plaza_screen"
LATER = {"harbor_plaza__screen_pages_2_3.png": "screen_later_pages", "harbor_plaza__notice_pages_2_3.png": "notice_later_pages"}   # 名單念完才有的後兩頁
SET = LevelSet(STAGE_ID, floor=FLOOR, scale=SCALE, anchor=SCREEN, anchor_x=240.0)
HAWKER, MACHINE = "queue_hawker", "plaza_kiosk"
UMBRELLA = plaza.UMBRELLA
HOLDER, LAST, WORKER = "queue_umbrella", "queue_last", "queue_worker"
PROP_SCALES = {plaza.UMBRELLA: plaza.UMBRELLA_SCALE, plaza.COAT: plaza.COAT_SCALE}


def _placed(layer: dict) -> dict:
    ident = LATER.get(str(layer.get("path", "")).rsplit("/", 1)[-1])
    return {**layer, "id": ident, "visible": False} if ident else layer


SHOT_CROWD = dict(x=350, y=238, zoom=0.95)       # 整面螢幕和前面的人
SHOT_FIND = dict(x=292, y=232, zoom=1.75)        # 他的手指和第一頁
STAGE = Stage(
    STAGE_ID, floor=FLOOR, scale=SCALE, shot=(SHOT_CROWD["x"], SHOT_CROWD["y"], SHOT_CROWD["zoom"]),
    layers=({"kind": "gradient", "top": "#04041a", "bottom": "#000000", "parallax": 0.0},
            *(_placed(layer) for layer in SET.layers(-36.0)),
            *(layer for layer in plaza.STAGE.layers if layer.get("id") in (plaza.UMBRELLA, plaza.COAT)),
            {"kind": "rain", "depth": "front", "opacity": 0.38, "rain": 0.95, "wind": 0.3, "floor": FLOOR}))

SHOT_QUEUE = dict(x=196, y=237, zoom=1.35)       # 申請機、隊頭到蹲著的女人
OUT_LEFT, OUT_RIGHT = 92.0, 482.0                # 畫面外
SHOULDER_Y = 210.0                               # 她肩膀的高度：指上面那列手往上、指下面那列往下
FINDER_X = 249.0                                 # 站在螢幕左邊的框旁邊，手往前伸到第一頁，身體不擋住要指的那一列
FIRST_LINE, MIDDLE, LAST_LINE = [273.0, 203.0], [273.0, 221.0], [273.0, 239.0]   # 第一頁三列編號的左邊
# 這天晚上的隊伍，從申請機往後排。先走的人在隊尾，後面沒有人，誰都不用從別人身上穿過去。
# 撐傘的人轉過身來替蹲著的女人遮雨，兩個人面對面。每個人有自己的等法（art/rigs/npc_animations.json 的 wait_*），間距也不一樣。
# （誰, 站哪裡, 面向, 等的時候在做什麼）
LINE = ((WORKER, 80.0, -1, "wait_shift"), (LAST, 126.0, -1, "wait_peek"), (HOLDER, 182.0, 1, "wait_cold"),
        (NURSE, 238.0, -1, "wait_squat"), (HAWKER, 292.0, -1, "wait_rub_hands"))
AT_MACHINE = 64.0                                # 輪到的人站在機器旁邊，臉離機器一個頭寬
MACHINE_SLOT = [28.0, 211.0]                     # 他手伸出去碰得到的地方：機器右邊那一排
ASK_X = 338.0                                    # 小販走回隊伍旁邊問她的地方
# 後面來的人：站在螢幕前面各看各的，不排成一直線。
CROWD = ((WORKER, 338.0, 1, "wait_shift"), (NURSE, 196.0, 1, None), (LAST, 404.0, -1, "wait_peek"), (HOLDER, 140.0, 1, "wait_cold"))
UMBRELLA_UP = [29.0, -78.0]                     # 她站起來時傘往上讓
ALI_X = 466.0
SPEAKERS = {NURSE: WOMAN, HAWKER: HAWKER}


def _named(steps: list[dict]) -> list[dict]:
    """有台詞的人掛上名牌；凜不在場，她在店裡。"""
    return [{**step, "speaker": SPEAKERS[step["id"]]} if step["do"] == "actor" and step["id"] in SPEAKERS else step
            for step in steps if step.get("id") != "rin"]


def _plaza(shot: dict) -> list[dict]:
    """隊伍那邊的舞台，人身上的光亮一點。"""
    return [stage(plaza.STAGE_ID, shot["x"], shot["y"], zoom=shot["zoom"], fade_in=0.0, feet=FLOOR),
            dict(do="prop_visible", id=plaza.BARRIERS, visible=False),
            dict(do="fx", kind="lights", state="queue", time=0.0)]


def _queue(shot: dict, moved: dict | None = None) -> list[dict]:
    """隊伍那邊的一個鏡頭；moved 是已經不在原來位置的人。"""
    at = moved or {}
    return [*_plaza(shot), *(step for index, (who, x, facing, loop) in enumerate(LINE)
                             for step in _standing(who, at.get(who, x), facing, index % 3, loop, squat=who == NURSE))]


def _touch(point: list, time: float) -> dict:
    """食指的指尖停在這一列編號的左邊；她的 grip 是伸出食指的手。"""
    return dict(do="reach", id=HAWKER, hand="front", to=point, time=time, wait=True, angle=round((point[1] - SHOULDER_Y) / 60.0, 2), grip=True)


def _screen(shot: dict) -> list[dict]:
    """螢幕這邊；名單念完了，後兩頁也亮著。"""
    return [stage(STAGE_ID, shot["x"], shot["y"], zoom=shot["zoom"], fade_in=0.0, feet=FLOOR),
            dict(do="branch", when=flag(COMPLETE), steps=[dict(do="prop_visible", id=ident, visible=True) for ident in LATER.values()])]


def _hawker(x: float, facing: int, loop: str | None = None) -> dict:
    return {**actor(HAWKER, "ch2_hawker", x, FLOOR, facing=facing, scale=SCALE, speaker=HAWKER, loop=loop), "layer": 2, "hands_still": True}


def _standing(who: str, x: float, facing: int, layer: int, loop: str | None = None, squat: bool = False) -> list[dict]:
    """這個人站在哪裡、怎麼等；手上的東西先搬到他手邊，面向另一邊時手也跟著換邊。"""
    person = next(p for p in plaza.QUEUE if p["ident"] == who)
    away = ("loop", "hands") if who == NURSE else ("loop",)      # 蹲著時手自己會放在膝蓋上，站起來的時候才撐得住
    if not squat:
        away += ("pose", "pose_reason", "pose_support")
    kept = {k: v for k, v in person.items() if k not in away}
    if squat:
        kept["pose_support"] = "兩腳踩在廣場地磚上，對面的人把傘撐在她頭上。"
    steps = plaza._person(layer, {**kept, "x": x, **({"loop": loop} if loop else {})})
    steps = _named([{**step, "facing": facing} if step["do"] == "actor" else
                    {**step, "to": [step["to"][0] * -facing, step["to"][1]]} if step.get("space") == "actor" else step for step in steps])
    if "holds" not in person:
        return steps
    prop, grip, hand = person["holds"]
    scale = PROP_SCALES[prop]
    at = [round(x - facing * hand[0] - grip[0] * scale, 1), round(FLOOR + hand[1] - grip[1] * scale, 1)]
    return [steps[0], dict(do="prop_move", id=prop, to=at, time=0), dict(do="prop_visible", id=prop, visible=True), *steps[1:]]


def _grip(who: str, to: list, time: float) -> dict:
    """手上拿著的東西換個高度（相對這個人）。"""
    return dict(do="reach", id=who, hand="front", space="actor", to=to, angle=pi / 2, contact=plaza.PALM, time=time, wait=False)


def _carry(facing: int, lift: float = 0.0, time: float = 0.35) -> list[dict]:
    """兩隻手抱著外套；轉身時手跟著換到身體前面。"""
    front, back = ([at[0] * -facing, at[1] - lift] for at in (plaza.COAT_HAND, plaza.COAT_FAR_HAND))
    return [_grip(LAST, front, time), dict(do="reach", id=LAST, hand="back", space="actor", to=back, time=time, wait=False)]


def _leave(who: str, time: float) -> list[dict]:
    """往大螢幕那邊走，走出畫面。"""
    return [dict(move(who, OUT_RIGHT, FLOOR, t=time), wait=False)]


def _get_up() -> list[dict]:
    """她扶著膝蓋、身體往前，再站直；撐傘的人把傘往上讓。"""
    return [pose(NURSE, "half_squat", loop="", pose_reason="蹲久了，手撐著膝蓋站起來。", pose_support="兩腳踩在廣場地磚上，兩手撐著膝蓋。"),
            wait(0.35), _grip(HOLDER, UMBRELLA_UP, 0.9), wait(0.85),
            pose(NURSE, "idle"), wait(1.35)]


def plaza_steps() -> tuple[dict, ...]:
    return (
        # 一樣的隊伍，一樣的機器
        fade(1.0, 0.0), *_queue(plaza.SHOT_WIDE), letterbox(), fade(0.0, 1.2), wait(1.6),
        *_queue(SHOT_QUEUE), wait(0.6),
        say(MACHINE, "下一位。"),
        dict(move(WORKER, AT_MACHINE, FLOOR, t=0.8), wait=False), sfx("ch2_radio_static", -26.0), wait(0.5),
        pose(WORKER, "idle", loop=""), dict(do="reach", id=WORKER, hand="front", to=MACHINE_SLOT, angle=2.8, contact=plaza.PALM, time=0.7, wait=False),
        *_carry(-1, lift=7.0), wait(0.45), *_carry(-1, time=0.6), wait(0.3),      # 抱著的外套往下滑，隊伍裡那個人把它往上托一下
        # 喇叭在念名字；小販聽到，走出隊伍
        sfx("phone_voice", -16.0), wait(0.4), pose(HAWKER, "idle", loop=""), face(HAWKER, 1), wait(0.9),
        *_leave(HAWKER, 3.6), wait(2.7),
        # 他用手指從第一行往下找
        *_screen(SHOT_FIND), _hawker(OUT_LEFT, 1), sfx("phone_voice", -22.0), move(HAWKER, FINDER_X, FLOOR, t=2.5),
        _touch(FIRST_LINE, 0.7), wait(0.3),
        dict(do="branch", when=flag(COMPLETE),
             steps=[_touch(MIDDLE, 1.6), wait(0.9), say(HAWKER, "有，我太太在這裡。")],
             else_steps=[_touch(LAST_LINE, 2.4), wait(0.9), say(HAWKER, "後面兩頁還沒有念。我在這裡等。")]),
        wait(0.3), dict(do="reach", id=HAWKER, hand="front", release=True, time=0.6, wait=True), wait(0.15),
        face(HAWKER, -1), wait(0.8),
        # 他走回來問蹲著的女人；她抬頭看他，站起來，兩個人一起過去，後面的人一個跟著一個
        *_queue(SHOT_QUEUE, moved={WORKER: AT_MACHINE, HAWKER: OUT_RIGHT - 60.0}), pose(HAWKER, "idle", loop=""),
        move(HAWKER, ASK_X, FLOOR, t=1.3), wait(0.2), face(NURSE, 1), dict(do="gesture", id=NURSE, name="chin_up"), wait(0.4),
        say(HAWKER, "妳先生叫什麼名字？我幫妳找。"), wait(0.4),
        *_get_up(), face(HAWKER, 1), wait(0.2), *_leave(HAWKER, 2.6), wait(0.5),
        *_leave(NURSE, 4.2), wait(0.7), pose(HOLDER, "idle", loop=""), _grip(HOLDER, [-plaza.UMBRELLA_HAND[0], plaza.UMBRELLA_HAND[1]], 1.4), *_leave(HOLDER, 4.8), wait(0.8),
        pose(LAST, "idle", loop=""), face(LAST, 1), *_carry(1), wait(0.5),
        *_leave(LAST, 5.6), wait(0.6),
        pose(WORKER, "idle", loop=""), face(WORKER, 1), wait(0.5), *_leave(WORKER, 6.4), wait(2.2),
        # 螢幕前面都是人
        *_screen(SHOT_CROWD), _hawker(FINDER_X + 14.0, 1),
        *(step for index, (who, x, facing, loop) in enumerate(CROWD) for step in _standing(who, x, facing, index, loop)),
        dict(do="branch", when=all_of(flag(RELAYED), flag(ON_TIME)), steps=[
            {**actor("ali", "ali", ALI_X, FLOOR, facing=-1, scale=SCALE), "layer": 1, "hands_still": True}]),
        wait(2.6),
        # 申請機前面沒有人了
        *_plaza(SHOT_QUEUE), wait(0.8),
        say(MACHINE, "下一位。"), wait(2.2), fade(1.0, 1.2),
    )
