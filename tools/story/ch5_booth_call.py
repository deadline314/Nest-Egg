"""CH5-4 公開帳本（ST-71；設計 CUTSCENE_PLAN CH5-4）：第五章章末，凜在雨裡的電話亭巷打給燈，約 30 秒。

她不再一個人扛：拒絕了要約以後，她走進雨裡的巷子，拿起話筒、撥號，把查到的事告訴燈，最後只說「公開帳本。」掛上。
現有台詞照用。舞台沿用第二章的電話亭巷（BG-121 同一張），亭子換成暖燈那一版；第二章那一場鷺的袋子和傘拿掉。
話筒從亭子的貼圖裡剪出來（tools/assets/build_ch5_booth_handset.py）：拿起時亭子換成摘下話筒的那一張，掛回去再換回來。
"""
from __future__ import annotations

from dataclasses import replace

from build_ch1_story import actor, cam, fade, letterbox, move, sfx, stage, wait
from ch2_stages import derived

STAGE_ID = "ch5_booth_call"
FLOOR = 292
SCALE = 2.0                       # 同第二章這個舞台
BOOTH_ART = "res://art/environment/scene_props/anchor_phone_booth/anchor_phone_booth__phone_booth_warm.png"
OFF_HOOK_ART = "res://art/environment/scene_props/ch5_call/ch5_call__booth_off_hook.png"
HANDSET_ART = "res://art/environment/scene_props/ch5_call/ch5_call__handset.png"
BOOTH_POS, BOOTH_SCALE = (150.0, 142.0), 0.2492
HANDSET_BOX = (54, 190)           # 話筒在亭子貼圖裡的左上角（build_ch5_booth_handset.HANDSET_BOX）
HANDSET_PIVOT = [9.0, 4.0]        # 聽筒那一端
HANDSET_HOME = [BOOTH_POS[0] + (HANDSET_BOX[0] + HANDSET_PIVOT[0]) * BOOTH_SCALE,
                BOOTH_POS[1] + (HANDSET_BOX[1] + HANDSET_PIVOT[1]) * BOOTH_SCALE]
HANDSET_GRIP = [9.0, 24.0]        # 握在話筒中間
DIAL = [BOOTH_POS[0] + 90 * BOOTH_SCALE, BOOTH_POS[1] + 212 * BOOTH_SCALE]   # 撥號盤
HANDSET = "booth_handset"
BOOTH = "booth_phone"
EGRET_PROPS = ("egret_equipment_bag", "egret_closed_umbrella")

RIN_START, RIN_AT = 360.0, 182.0  # 從巷子右邊走過來，停在亭子前、面向話機（話筒在手臂內）
RIN_PALM = [73, 40]
EAR = [RIN_AT + 3.0, 189.0]       # 手在耳後、下顎線後面，聽筒貼著耳朵；鏡頭這一側的臉（嘴、眼睛）不被擋（面向左）

SHOT_WIDE = dict(x=270.0, y=196.0, zoom=1.15)
SHOT_CALL = dict(x=196.0, y=196.0, zoom=2.4)     # 她和話機：頭、話筒、撥號盤
CALL_FEET = 236.0
SHOT_PUSH = dict(x=186.0, y=196.0, zoom=2.8)     # 「公開帳本。」時慢慢推近（再近的話，對話框會把鏡頭推到她旁邊）


def _layers(base: tuple[dict, ...]) -> tuple[dict, ...]:
    """第二章的電話亭巷：亭子換成暖燈的版本並可以摘下話筒；拿掉鷺的袋子和傘；多一支話筒。"""
    layers = []
    for layer in base:
        if layer.get("id") in EGRET_PROPS:
            continue
        if str(layer.get("path", "")).endswith("anchor_phone_booth__phone_booth.png"):
            layer = {**layer, "id": BOOTH, "path": BOOTH_ART, "states": {"off_hook": {"path": OFF_HOOK_ART}}}
        layers.append(layer)
    layers.append({"kind": "sprite", "id": HANDSET, "path": HANDSET_ART, "pos": list(HANDSET_HOME), "scale": BOOTH_SCALE,
                   "pivot": HANDSET_PIVOT, "source_width": 19, "filter": "linear",
                   "support": "掛在話機左邊的掛鉤上；拿起來貼在耳邊"})
    return tuple(layers)


STAGE = derived(STAGE_ID, "ch2_phone_booth", (), scale=SCALE, shot=(SHOT_WIDE["x"], SHOT_WIDE["y"], SHOT_WIDE["zoom"]))
STAGE = replace(STAGE, layers=_layers(STAGE.layers))


def _reach(to, time=0.5, prop=None, hand="front", wait_for=True) -> dict:
    step = dict(do="reach", id="rin", hand=hand, to=list(to), time=time, wait=wait_for, contact=RIN_PALM)
    if prop:
        step.update(space="prop", prop=prop)
    return step


def _let_go(hand="front", time=0.3) -> dict:
    return dict(do="reach", id="rin", hand=hand, release=True, time=time, wait=True)


def call_steps(say, lines) -> tuple:
    (rin1_who, rin1), (lamp_who, lamp), (rin2_who, rin2) = lines
    return (
        fade(1.0, 0.0),
        stage(STAGE_ID, SHOT_WIDE["x"], SHOT_WIDE["y"], zoom=SHOT_WIDE["zoom"], fade_in=0.0, feet=FLOOR),
        dict(actor("rin", "rin", RIN_START, FLOOR, facing=-1, scale=SCALE), hands_still=True),
        letterbox(), fade(0.0, 1.4),
        # 雨裡走到亭子前
        move("rin", RIN_AT, FLOOR, t=3.2),
        wait(0.5),
        # 拿起話筒、貼到耳邊；另一隻手撥號
        cam(**SHOT_CALL, t=0.0, feet=CALL_FEET),
        _reach(HANDSET_GRIP, time=0.5, prop=HANDSET),
        dict(do="prop_hold", id=HANDSET, actor="rin", hand="front", point=HANDSET_GRIP, follow_rotation=False),
        dict(do="prop", id=BOOTH, state="off_hook"),
        sfx("phone_pickup", -18),
        _reach(EAR, time=0.6),
        _reach(DIAL, time=0.4, hand="back"),
        sfx("phone_dial", -24), wait(1.6),
        _let_go("back", 0.4),
        wait(0.8),
        say(rin1_who, rin1),
        say(lamp_who, lamp),
        cam(**SHOT_PUSH, t=2.4, feet=CALL_FEET),
        wait(0.8),
        say(rin2_who, rin2),
        wait(0.8),
        # 掛回去
        cam(**SHOT_CALL, t=0.0, feet=CALL_FEET),
        _reach([HANDSET_HOME[0], HANDSET_HOME[1] + (HANDSET_GRIP[1] - HANDSET_PIVOT[1]) * BOOTH_SCALE], time=0.6),
        dict(do="prop_release", id=HANDSET),
        dict(do="prop_move", id=HANDSET, to=list(HANDSET_HOME), time=0),
        dict(do="prop", id=BOOTH, state="default"),
        sfx("phone_hangup", -22),
        _let_go("front", 0.4),
        # 拉遠：她站在雨裡的亭子旁
        cam(**SHOT_WIDE, t=2.6, feet=FLOOR),
        wait(2.8),
        fade(1.0, 1.4),
    )
