"""CH4-1 留言條（ST-70；設計 CUTSCENE_PLAN CH4-1）：第四章一進當舖時的開場，約 35 秒。

星期日早上，老 K 不在櫃台。凜在店門邊看了一下外面的雨，走到櫃台前拿起壓在櫃台邊的便條：「今天下雨，帶傘了嗎？」
下面又寫了一次，字更歪。她把便條摺好放進櫃台上那個開著的防水袋。耳機響，鷺說今天週日、病房外櫃檯見。
她看了一眼門邊的傘桶，沒有拿。之後老 K 包袋子的那段（ch4_t_wrap）照劇本留在關卡上跟他說話。

便條特寫是同一個舞台上蓋在最前面的兩張圖（只有第一行／兩行都有），用燈光狀態淡入淡出，
換鏡頭時演員與道具不用重新擺。圖由 tools/assets/build_ch4_note_insert.py 畫。
"""
from __future__ import annotations

from dataclasses import replace

from build_ch1_story import actor, face, fade, letterbox, move, sfx, stage, wait
from ch1_closure import say
from ch2_stages import PAWNSHOP

STAGE_ID = "ch4_counter_note"
FLOOR = PAWNSHOP.floor
SCALE = PAWNSHOP.scale
NOTE, SLEEVE = "counter_note", "waterproof_sleeve"
CARD_FIRST, CARD_FULL = "note_card_first", "note_card_full"
ART = "res://art/environment/scene_props/%s.png"

DOOR_X = 600.0            # 店門與傘桶那一側，看得到窗外的雨
RIN_X = 332.0             # 櫃台前，便條在她左手邊
NOTE_POS = [316.0, 214.0]       # 貼在櫃台前緣（面向鏡頭），櫃面 y207 下面一點
NOTE_READ = [318.0, 196.0]      # 拿到胸前看
SLEEVE_POS = [294.0, 207.0]     # 立在櫃面上，靠著後面的帳本盒
NOTE_INTO_SLEEVE = [294.0, 196.0]
EARPIECE = [346.0, 162.0]       # 近鏡頭那一側的耳朵（頭的中線往後一點）
NOTE_TEX, SLEEVE_TEX = (140, 120), (180, 120)
NOTE_SCALE = 9.0 / NOTE_TEX[0]          # 便利貼約 7.6 公分：凜 1.7 公尺高 58×3.5 像素
SLEEVE_SCALE = 30.0 / SLEEVE_TEX[0]     # 透明文件袋約 25 公分寬
SHOT_WIDE = dict(x=300.0, y=291.5, zoom=0.88)   # 第二章櫃台的遠景；y 是腳底留在對話框之上的最低位置（clamp_camera_y）
# 凜 3.5 倍：鏡頭再推近，頭就進上黑邊、腳就掉到對話框下面，所以整場用遠景；推近交給便條特寫
SHOT_COUNTER = SHOT_WIDE

RIN_PALM = [73, 40]


def _card(ident: str, art: str) -> dict:
    """特寫卡：剛好蓋滿 SHOT_COUNTER 的畫面，畫在演員前面，平常透明。"""
    zoom = SHOT_COUNTER["zoom"]
    return {"kind": "sprite", "id": ident, "path": ART % f"ch4_note/{art}", "source_width": 1280, "filter": "linear",
            "pos": [SHOT_COUNTER["x"] - 320.0 / zoom, SHOT_COUNTER["y"] - 180.0 / zoom], "scale": 0.5 / zoom,
            "lighting": "baked", "depth": "front"}


def _layers() -> tuple[dict, ...]:
    base = tuple(layer for layer in PAWNSHOP.layers if layer.get("id") != "towel")   # 毛巾是第二章那天早上的
    return base + (
        # 店門右邊的玻璃窗：外面在下雨
        {"kind": "window_rain", "windows": [[606.0, 70.0, 90.0, 250.0]], "inside": True},
        {"kind": "sprite", "id": SLEEVE, "path": ART % "ch4_note/ch4_note__sleeve", "pos": SLEEVE_POS, "scale": round(SLEEVE_SCALE, 4),
         "pivot": [90.0, 119.0], "source_width": SLEEVE_TEX[0], "filter": "linear", "support": "立在櫃面上，靠著後面的帳本盒"},
        {"kind": "sprite", "id": NOTE, "path": ART % "ch4_note/ch4_note__counter", "pos": NOTE_POS, "scale": round(NOTE_SCALE, 4),
         "pivot": [70.0, 60.0], "source_width": NOTE_TEX[0], "filter": "linear", "depth": "front", "support": "貼在櫃台前緣，之後拿在凜手上"},   # 櫃台前緣那一層會蓋住它
        _card(CARD_FIRST, "ch4_note__close_first"),
        _card(CARD_FULL, "ch4_note__close_full"),
    )


STAGE = replace(PAWNSHOP, ident=STAGE_ID, layers=_layers(), light_states=(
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


def _let_go(time=0.3) -> dict:
    return dict(do="reach", id="rin", hand="front", release=True, time=time, wait=True)


def _prop_to(prop: str, to, time: float, wait_for=True) -> dict:
    return dict(do="prop_move", id=prop, to=list(to), time=time, wait=wait_for)


def note_steps(note_lines: tuple[str, str]):
    """門邊看雨 → 走到櫃台 → 拿起便條 → 特寫第一行、第二行 → 收進防水袋 → 鷺來電 → 看了傘桶一眼，沒有拿。"""
    first, second = note_lines
    return (
        fade(1.0, 0.0),
        stage(STAGE_ID, SHOT_WIDE["x"], SHOT_WIDE["y"], zoom=SHOT_WIDE["zoom"], fade_in=0.0, feet=FLOOR),
        _lights("counter", 0.0),
        dict(actor("rin", "rin", DOOR_X, FLOOR, facing=1, scale=SCALE), layer=2, hands_still=True),
        letterbox(), fade(0.0, 1.4),
        wait(1.6),
        face("rin", -1), wait(0.4),
        move("rin", RIN_X, FLOOR, t=2.4),
        wait(0.6),
        # 拿起便條
        _reach(NOTE_POS, time=0.6), _reach([74.0, 60.0], time=0.2, prop=NOTE),
        _prop_to(NOTE, NOTE_READ, 0.7), wait(0.5),
        # 特寫：先讀到第一行，往下又是同一句，字更歪
        _lights("first", 0.6), wait(0.8),
        say("label", first), wait(0.6),
        _lights("full", 0.9), wait(1.2),
        say("label", second), wait(1.4),
        _lights("counter", 0.6), wait(0.4),
        # 摺好，放進防水袋
        sfx("foley_paper", -12), _prop_to(NOTE, NOTE_INTO_SLEEVE, 0.6), wait(0.2),
        _prop_to(NOTE, [NOTE_INTO_SLEEVE[0], NOTE_INTO_SLEEVE[1] + 8.0], 0.4), {"do": "prop_visible", "id": NOTE, "visible": False},
        _let_go(0.4), wait(0.6),
        # 鷺來電
        sfx("phone_ring", -16), wait(0.6),
        _reach(EARPIECE, time=0.5), wait(0.2),   # 按著耳機聽
        say("egret", "今天週日。病房外櫃檯見。"),
        _let_go(0.5), wait(0.4),
        # 看一眼門邊的傘桶，沒有拿
        face("rin", 1), wait(2.2),
        face("rin", -1), wait(1.0),
        fade(1.0, 1.2),
    )
