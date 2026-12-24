"""第六章的結尾（ST-86）：陪老K坐過之後由關卡接著播（LevelData.outro_scene），播完出章末畫面，再回到店裡。

三段都照玩家做過的事換句子，不加新的事件：廣場上的隊伍（名單有沒有念完）、燈的控制室（電話有沒有轉給凜、趕上阿梨沒有）、
當舖（她今天去了哪裡、屋頂怎麼結束）。最後兩個人一起看著前門：老K在等「我們家那個」，凜留下來。
這一場只演，不寫旗標；看過沒有由關卡記。屋頂用講的：棘的母親還沒有定案的外觀（NE-566）。
"""
from __future__ import annotations

from build_ch1_story import cam, face, fade, letterbox, sfx, wait
from ch1_closure import flag, say
import ch6_counter_fall as counter
import ch6_plaza_speaker as plaza
from ch6_broadcast_result import COMPLETE, NURSE, SHOT_ASK, WOMAN
from ch6_control_station import STAGE as LAMP_ROOM
from ch6_control_station_story import CONSOLE, RELAYED, ROOM
from ch6_pawnshop_night import COUNTER_DONE
from ch6_rain_route import ON_TIME
from ch6_roof_story import END

ENDING = "ch6_t_ending"
SHOP = "ch6_t_ending_shop"
HAWKER = "queue_hawker"
LAMP_PROPS = {"relay_dim": {"visible": False}, "relay_active": {"visible": True},
              "noisy_display": {"visible": False}, "clear_display": {"visible": True}}
ROOF_ANSWER = {
    "cut_before": "有，他早就來了，就坐在她旁邊。",
    "cut_after": "有，他就坐在她旁邊。可是她還在問他，她兒子什麼時候下班。",
    "refused": "有。他把自己的機器按掉，坐在她旁邊。可是她還在等他下班。",
}


def _if(condition: dict, steps, otherwise=()) -> dict:
    """照旗標換句子；每一種開口前都先停一下。"""
    beat = wait(0.3)
    return {"do": "branch", "when": condition, "steps": [beat, *steps], **({"else_steps": [beat, *otherwise]} if otherwise else {})}


def _queue(shot: dict, fade_in: float) -> list[dict]:
    """廣場的隊伍，凜不在場：她在店裡。"""
    voices = {NURSE: WOMAN, HAWKER: HAWKER}
    return [{**step, "speaker": voices[step["id"]]} if step["do"] == "actor" and step["id"] in voices else step
            for step in plaza._shot(shot, fade_in) if step.get("id") != "rin"]


def _plaza_steps() -> tuple[dict, ...]:
    return (
        fade(1.0, 0.0), *_queue(plaza.SHOT_WIDE, 0.0), letterbox(), fade(0.0, 1.2), wait(2.0),
        *_queue(SHOT_ASK, 0.6), wait(0.6), face(HAWKER, 1), wait(0.3),
        _if(flag(COMPLETE), (
            say(HAWKER, "剛剛有念到我太太欸。"),
            say(WOMAN, "那你怎麼還在這裡排？"),
            say(HAWKER, "名字有念到，人又還沒有還給我。"),
        ), (
            say(HAWKER, "後面兩頁什麼時候才要念？我太太還沒有念到。"),
            say(WOMAN, "她說會再找時間。你要不要先回家等？"),
            say(HAWKER, "我在這裡等就好，反正都要排。"),
        )),
        face(HAWKER, -1), wait(1.4), fade(1.0, 1.0),
    )


def _lamp_shot(shot: tuple) -> dict:
    x, y, zoom = shot
    return dict(do="scene", id=LAMP_ROOM, props=LAMP_PROPS, pos=[x, y], zoom=zoom, fade=0.0)


def _lamp_steps() -> tuple[dict, ...]:
    return (
        _lamp_shot(ROOM), fade(0.0, 1.0), wait(1.2),
        dict(do="camera", pos=list(CONSOLE[:2]), zoom=CONSOLE[2], time=2.4, wait=True), wait(0.4),
        _if(flag(RELAYED), (_if(flag(ON_TIME), (
            say("ali", "燈，我還在路口這邊。這裡比較亮，我想再坐一下。"),
            say("lamp", "好啊，線我幫妳開著。妳想講話再叫我。"),
        ), (
            say("lamp", "阿梨，我是燈。凜有去找妳，妳的傘先放在鄰居那裡。"),
            say("lamp", "妳現在不想講話也沒關係，線我幫妳開著。"),
        )),), (
            say("lamp", "阿梨，我是燈。那時候線只有一條，我留給蘇了，沒有幫妳轉給凜。"),
            say("lamp", "對不起。妳聽到的話再打給我，幾點都可以。"),
        )),
        wait(1.4), fade(1.0, 1.0),
    )


def _shop_steps() -> tuple[dict, ...]:
    return (
        *counter.seated_steps(counter.SHOT_TALK), fade(0.0, 1.2), wait(1.4),
        say("old_k", "妳今天都跑去哪裡玩？"), wait(0.6),
        _if(flag(RELAYED), (_if(flag(ON_TIME),
            (say("rin", "我去陪一個朋友走路。她家外面有人，她會怕。"),),
            (say("rin", "我去找一個朋友，可是我到的時候她已經出門了。"),)),),
            (say("rin", "我去聽人家念名字，念了三頁。"),)),
        wait(0.6),
        say("rin", "後來我在屋頂上遇到一個阿姨，她在等她兒子下班。"),
        say("old_k", "那她兒子來了沒有？"), wait(0.8),
        *(_if(flag(END, end), (say("rin", words),)) for end, words in ROOF_ANSWER.items()),
        wait(0.8),
        say("old_k", "那就陪她等一下啊。"), wait(1.2),
        # 他一直看著前門；她收回手，轉過去跟他看同一邊
        cam(**counter.SHOT_SHOP, t=2.6, feet=counter.FEET), wait(1.6),
        say("old_k", "門妳先不要鎖喔。我們家那個還沒有回來。"), wait(1.0),
        counter._let_go("rin"), face("rin", 1), wait(0.8),
        say("rin", "好，我不鎖。"),
        wait(3.2), fade(1.0, 1.8), sfx("amb_drip", -24), wait(0.4),
    )


def add_ending(source) -> None:
    source.speakers[HAWKER] = {"name": "排隊的小販", "name_en": "Vendor in Line", "name_ja": "列に並ぶ屋台の人", "color": "#c8b090",
                               "portrait": "res://art/portraits/ch2_hawker.png"}
    source.add(ENDING, "6.10", steps=(*_plaza_steps(), *_lamp_steps()), when=flag(COUNTER_DONE), mode="animated", next_scene=SHOP)
    source.add(SHOP, "6.10", steps=(fade(1.0, 0.0), *_shop_steps()), when=flag(COUNTER_DONE), mode="animated")
