"""第六章結尾第一段（ST-92）：外面變了什麼——排隊的人聽到名字，離開申請機，到廣場的大螢幕前面找。

只講這一件事。開頭申請機叫「下一位」，有人往前走；最後再叫一次，前面已經沒有人了。
隊伍那邊沿用 ch6_plaza_speaker 的舞台；螢幕這邊是同一個關卡的右半邊，擺設照地圖的位置。
名單念完就三頁都亮，沒念完只亮第一頁（和關卡裡的螢幕同一個旗標）；阿梨接到了就撐著傘站在人群裡，她不說話。
"""
from __future__ import annotations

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
FINDER_X = 258.0                                 # 站在第一頁左邊；手抬到第一列最高，只有離 10～16 單位時伸得到
FIRST_LINE, MIDDLE, LAST_LINE = [272.0, 195.0], [272.0, 213.0], [272.0, 231.0]   # 第一頁三列編號的左邊，肩膀到腰的高度
# 後面來的人：站在螢幕前面各看各的，不排成一直線。（誰, 站哪裡, 面向）
CROWD = (("queue_worker", 338.0, 1), (NURSE, 196.0, 1), ("queue_last", 404.0, -1), ("queue_umbrella", 140.0, 1))
ALI_X = 466.0
SPEAKERS = {NURSE: WOMAN, HAWKER: HAWKER}


def _named(steps: list[dict]) -> list[dict]:
    """有台詞的人掛上名牌；凜不在場，她在店裡。"""
    return [{**step, "speaker": SPEAKERS[step["id"]]} if step["do"] == "actor" and step["id"] in SPEAKERS else step
            for step in steps if step.get("id") != "rin"]


def _queue(shot: dict, leaving: tuple = ()) -> list[dict]:
    return [step for step in _named(plaza._shot(shot, 0.0)) if step.get("id") not in leaving and step.get("actor") not in leaving]


def _touch(point: list, time: float) -> dict:
    return dict(do="reach", id=HAWKER, hand="front", to=point, time=time, wait=True, angle=-0.6)


def _screen(shot: dict) -> list[dict]:
    """螢幕這邊；名單念完了，後兩頁也亮著。"""
    return [stage(STAGE_ID, shot["x"], shot["y"], zoom=shot["zoom"], fade_in=0.0, feet=FLOOR),
            dict(do="branch", when=flag(COMPLETE), steps=[dict(do="prop_visible", id=ident, visible=True) for ident in LATER.values()])]


def _hawker(x: float, facing: int) -> dict:
    return {**actor(HAWKER, "ch2_hawker", x, FLOOR, facing=facing, scale=SCALE, speaker=HAWKER), "layer": 2, "hands_still": True}


def _standing(who: str, x: float, facing: int, layer: int) -> list[dict]:
    """排隊時的那個人換個地方站；手上的東西先搬到他手邊，面向另一邊時手也跟著換邊。"""
    person = next(p for p in plaza.QUEUE if p["ident"] == who)
    steps = plaza._person(layer, {**{k: v for k, v in person.items() if k not in ("pose", "pose_reason", "pose_support", "loop")},
                                  "x": x, "hands": {} if who == NURSE else person.get("hands", {})})
    steps = _named([{**step, "facing": facing} if step["do"] == "actor" else
                    {**step, "to": [step["to"][0] * -facing, step["to"][1]]} if step.get("space") == "actor" else step for step in steps])
    if "holds" not in person:
        return steps
    prop, grip, hand = person["holds"]
    scale = PROP_SCALES[prop]
    at = [round(x - facing * hand[0] - grip[0] * scale, 1), round(FLOOR + hand[1] - grip[1] * scale, 1)]
    return [steps[0], dict(do="prop_move", id=prop, to=at, time=0), dict(do="prop_visible", id=prop, visible=True), *steps[1:]]


def plaza_steps() -> tuple[dict, ...]:
    return (
        # 一樣的隊伍，一樣的機器
        fade(1.0, 0.0), *_queue(plaza.SHOT_WIDE), letterbox(), fade(0.0, 1.2), wait(1.6),
        *_queue(SHOT_QUEUE), wait(0.6),
        say(MACHINE, "下一位。"),
        move("queue_worker", 38.0, FLOOR, t=0.9), sfx("ch2_radio_static", -26.0), wait(0.5),
        # 喇叭在念名字；小販聽到，走出隊伍
        sfx("phone_voice", -16.0), wait(0.4), face(HAWKER, 1), wait(0.9),
        dict(move(HAWKER, 330.0, FLOOR + 4, t=2.6), layer=3), wait(0.2),
        # 他用手指從第一行往下找
        *_screen(SHOT_FIND), _hawker(150.0, 1), sfx("phone_voice", -22.0), move(HAWKER, FINDER_X, FLOOR, t=1.3),
        _touch(FIRST_LINE, 0.5), wait(0.3),
        dict(do="branch", when=flag(COMPLETE),
             steps=[_touch(MIDDLE, 1.6), wait(0.9), say(HAWKER, "有，我太太在這裡。")],
             else_steps=[_touch(LAST_LINE, 2.4), wait(0.9), say(HAWKER, "後面兩頁還沒有念。我在這裡等。")]),
        wait(0.4), dict(do="reach", id=HAWKER, hand="front", release=True, time=0.4, wait=True),
        face(HAWKER, -1), wait(0.4),
        say(HAWKER, "妳先生叫什麼名字？我幫妳找。"), wait(0.3),
        # 女人站起來走過去，後面的人一個跟著一個
        *_queue(SHOT_QUEUE, leaving=(HAWKER,)),
        wait(0.5), face(NURSE, 1), wait(0.4),
        *(dict(do="reach", id=NURSE, hand=hand, release=True, time=0.4, wait=False) for hand in ("front", "back")),
        pose(NURSE, "idle"), wait(0.9),
        dict(move(NURSE, 360.0, FLOOR + 4, t=2.6), wait=False), wait(0.8),
        face("queue_worker", 1), wait(0.3), move("queue_worker", 330.0, FLOOR + 4, t=3.0),
        # 螢幕前面都是人
        *_screen(SHOT_CROWD), _hawker(FINDER_X, 1),
        *(step for index, (who, x, facing) in enumerate(CROWD) for step in _standing(who, x, facing, index)),
        dict(do="branch", when=all_of(flag(RELAYED), flag(ON_TIME)), steps=[
            {**actor("ali", "ali", ALI_X, FLOOR, facing=-1, scale=SCALE), "layer": 1, "hands_still": True}]),
        wait(2.6),
        # 申請機前面沒有人了
        stage(plaza.STAGE_ID, SHOT_QUEUE["x"], SHOT_QUEUE["y"], zoom=SHOT_QUEUE["zoom"], fade_in=0.0, feet=FLOOR), wait(0.8),
        say(MACHINE, "下一位。"), wait(2.2), fade(1.0, 1.2),
    )
