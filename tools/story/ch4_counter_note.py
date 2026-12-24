"""CH4-1 留言條（ST-70，NE-575 改演在關卡的店面；設計 CUTSCENE_PLAN CH4-1）：第四章一進當舖時的開場，約 35 秒。

星期日早上，老K不在櫃台。凜剛進門，站在傘桶旁邊，走到櫃台前拿起那張便條：「今天下雨，帶傘了嗎？」
下面又寫了一次，字更歪。她把便條摺好放進櫃台上那個開著的防水袋。耳機響，鷺說她在病房外面的櫃檯。
她看了一眼門邊的傘桶，沒有拿。之後老K包袋子的那段（ch4_t_wrap）照劇本留在關卡上跟他說話。

便條就是關卡櫃台上的那一張（ch4_note__counter），位置讀地圖。櫃台只到大腿，她彎腰拿、彎腰收。
便條特寫是同一個舞台上蓋在最前面的兩張圖（只有第一行／兩行都有），用燈光狀態淡入淡出，
換鏡頭時演員與道具不用重新擺。圖由 tools/assets/build_ch4_note_insert.py 畫。
"""
from __future__ import annotations

from build_ch1_story import actor, cam, face, fade, letterbox, move, pose, sfx, stage, wait
from ch1_closure import say
from shop_level import COUNTER_TOP, FEET, FLOOR, SCALE, lean_on_counter, off_counter, shop_layers, shop_stage

STAGE_ID = "ch4_counter_note"
NOTE, SLEEVE = "counter_note", "waterproof_sleeve"
CARD_FIRST, CARD_FULL = "note_card_first", "note_card_full"
ART = "res://art/environment/scene_props/%s.png"

DOOR_X = 684.0                          # 剛進門，傘桶（x 634～664）在她左手邊
NOTE_TEX, SLEEVE_TEX = (140, 120), (180, 120)
SLEEVE_X = 286.0                        # 櫃面右端，檯燈的右邊
SLEEVE_SCALE = 17.0 / SLEEVE_TEX[0]     # 透明文件袋約 25 公分寬
SHOT_DOOR = dict(x=545.0, y=214.0, zoom=1.5)
SHOT_COUNTER = dict(x=300.0, y=214.0, zoom=1.5)
SHOT_SHOP = dict(x=400.0, y=176.0, zoom=1.0)    # 櫃台和傘桶都看得到
RIN_PALM = [73, 40]


def _card(ident: str, art: str) -> dict:
    """特寫卡：剛好蓋滿 SHOT_COUNTER 的畫面，畫在演員前面，平常透明。"""
    zoom = SHOT_COUNTER["zoom"]
    return {"kind": "sprite", "id": ident, "path": ART % f"ch4_note/{art}", "source_width": 1280, "filter": "linear",
            "pos": [round(SHOT_COUNTER["x"] - 320.0 / zoom, 2), round(SHOT_COUNTER["y"] - 180.0 / zoom, 2)], "scale": round(0.5 / zoom, 4),
            "lighting": "baked", "depth": "front"}


SET, _SHOP = shop_layers("ch4_pawnshop_counter", replace={"ch4_note__counter": {"id": NOTE, "pivot": [70.0, 60.0], "depth": "front"}})
NOTE_LAYER = next(layer for layer in _SHOP if layer.get("id") == NOTE)
NOTE_POS = [round(NOTE_LAYER["pos"][0] + 70.0 * NOTE_LAYER["scale"], 1), round(NOTE_LAYER["pos"][1] + 60.0 * NOTE_LAYER["scale"], 1)]
NOTE_LAYER["pos"] = NOTE_POS            # 有 pivot 的圖層用中心擺
# 凜站在櫃台前面：紙還躺著時畫在她後面，手抓到的那一刻才換成拿在手上的那一層
NOTE_ON_COUNTER = "counter_note_resting"
_SHOP = tuple(part for layer in _SHOP for part in (
    ({**NOTE_LAYER, "id": NOTE_ON_COUNTER, "depth": "back"}, {**NOTE_LAYER, "visible": False}) if layer is NOTE_LAYER else (layer,)))
RIN_X = NOTE_POS[0] + 5.0               # 站在便條正前方；再往右，彎腰時前臂會橫過臉（可站 +2～+8）
NOTE_CORNER = [98.0, 100.0]             # 捏著紙的下緣，兩行字都露出來
NOTE_AT_CHEST = [-18.0, -84.0]          # 拿到胸前看（手相對她腳底）
NOTE_LOW = [-20.0, -70.0]               # 彎腰前先放低，紙不擋臉
SLEEVE_POS = [SLEEVE_X, COUNTER_TOP]
NOTE_INTO_SLEEVE = [SLEEVE_X + 7.0, COUNTER_TOP - 8.0]
SLEEVE_RIN_X = SLEEVE_X + 19.0
EARPIECE = [SLEEVE_RIN_X + 0.0, FLOOR - 103.0]     # 手心貼著耳朵下緣，不蓋住臉

STAGE = shop_stage(STAGE_ID, (
    *_SHOP,
    {"kind": "sprite", "id": SLEEVE, "path": ART % "ch4_note/ch4_note__sleeve", "pos": SLEEVE_POS, "scale": round(SLEEVE_SCALE, 4),
     "pivot": [90.0, 119.0], "source_width": SLEEVE_TEX[0], "filter": "linear", "support": "立在櫃面右端"},
    _card(CARD_FIRST, "ch4_note__close_first"),
    _card(CARD_FULL, "ch4_note__close_full"),
), SHOT_DOOR, light_states=(
    ("counter", {"layers": {CARD_FIRST: 0.0, CARD_FULL: 0.0}}),
    ("first", {"layers": {CARD_FIRST: 1.0, CARD_FULL: 0.0}}),
    ("full", {"layers": {CARD_FIRST: 1.0, CARD_FULL: 1.0}}),
))


def _lights(state: str, time: float) -> dict:
    return {"do": "fx", "kind": "lights", "state": state, "time": time}


def _reach(to, time=0.5, prop=None, wait_for=True) -> dict:
    step = dict(do="reach", id="rin", hand="front", to=list(to), time=time, wait=wait_for, contact=RIN_PALM)
    if prop:
        step.update(space="prop", prop=prop)
    return step


def _pinch(to, time, **more) -> dict:
    """捏著便條的手移過去；紙跟著手走。"""
    return dict(do="reach", id="rin", hand="front", to=list(to), time=time, wait=True, angle=3.0, grip=True, **more)


def _let_go(time=0.3) -> dict:
    return dict(do="reach", id="rin", hand="front", release=True, time=time, wait=True)


RIN_READS = "這張寫了兩次一樣的話。"   # 畫面看不出來的只有這件事：是誰寫的。其餘交給特寫


def _stoop(reason: str, x: float, lean: float = -1.0) -> tuple:
    return (pose("rin", "stoop", pose_reason=reason, pose_support="兩腳踩著店裡的地板，空著的手撐在櫃面上。"), wait(0.3),
            lean_on_counter("rin", x + lean), wait(0.5))


def _straighten() -> tuple:
    return off_counter("rin"), pose("rin", "idle")


def note_steps():
    """進門 → 走到櫃台 → 彎腰拿起便條 → 特寫第一行（凜認出是老K的字）→ 下面那行淡入，不說話 → 收進防水袋 → 鷺來電 →
    看了傘桶一眼，沒有拿。"""
    return (
        fade(1.0, 0.0),
        stage(STAGE_ID, SHOT_DOOR["x"], SHOT_DOOR["y"], zoom=SHOT_DOOR["zoom"], fade_in=0.0, feet=FEET),
        _lights("counter", 0.0),
        dict(actor("rin", "rin", DOOR_X, FLOOR, facing=1, scale=SCALE), hands_still=True),
        letterbox(), fade(0.0, 1.4),
        wait(1.6),
        face("rin", -1), wait(0.4),
        dict(cam(**SHOT_COUNTER, t=3.4, feet=FEET), wait=False),
        move("rin", RIN_X, FLOOR, t=3.4),
        wait(0.6),
        # 彎腰拿起便條
        *_stoop("彎下來拿櫃台上的便條。", RIN_X),
        _pinch(NOTE_CORNER, 0.45, space="prop", prop=NOTE),
        {"do": "prop_visible", "id": NOTE_ON_COUNTER, "visible": False}, {"do": "prop_visible", "id": NOTE, "visible": True},
        dict(do="prop_hold", id=NOTE, actor="rin", hand="front", point=NOTE_CORNER, follow_rotation=False),
        *_straighten(), _pinch(NOTE_AT_CHEST, 0.8, space="actor"), wait(0.5),
        # 特寫：先讀到第一行，往下又是同一句，字更歪
        _lights("first", 0.6), wait(1.6),
        say("rin", RIN_READS), wait(0.8),
        _lights("full", 1.2), wait(4.2),
        _lights("counter", 0.6), wait(0.4),
        # 摺好，放進櫃面右端的防水袋
        sfx("foley_paper", -12),
        move("rin", SLEEVE_RIN_X, FLOOR, t=0.9), face("rin", -1),
        _pinch(NOTE_LOW, 0.3, space="actor"),
        dict(_pinch([NOTE_INTO_SLEEVE[0] + 2.0, NOTE_INTO_SLEEVE[1] - 6.0], 0.7), wait=False),  # 手跟著身體一起下去，紙不擋臉
        *_stoop("彎下來把便條放進防水袋。", SLEEVE_RIN_X, lean=-9.0),
        _pinch(NOTE_INTO_SLEEVE, 0.5), wait(0.2),
        _pinch([NOTE_INTO_SLEEVE[0], NOTE_INTO_SLEEVE[1] + 2.0], 0.3), dict(do="prop_release", id=NOTE), {"do": "prop_visible", "id": NOTE, "visible": False},
        _let_go(0.3), *_straighten(), wait(0.6),
        # 鷺來電
        sfx("phone_ring", -16), wait(0.6),
        _reach(EARPIECE, time=0.5), wait(0.2),   # 按著耳機聽
        say("egret", "妳起床了嗎？我已經在病房外面的櫃檯了。……沒關係，妳慢慢過來就好。"),
        _let_go(0.5), wait(0.4),
        # 看一眼門邊的傘桶，沒有拿
        dict(cam(**SHOT_SHOP, t=1.4, feet=FEET), wait=False),
        face("rin", 1), wait(2.4),
        face("rin", -1), wait(1.0),
        fade(1.0, 1.2),
    )
