"""CH5-4 公開帳本（ST-71；設計 CUTSCENE_PLAN CH5-4）：第五章章末，凜在雨裡的電話亭巷打給燈，約 30 秒。

她不再一個人扛：拒絕了要約以後，她走進雨裡的巷子，拿起話筒、撥號，把查到的事告訴燈，最後只說「公開帳本。」掛上。
現有台詞照用。舞台就是關卡的電話亭巷（NE-575）：背景從那一區照下來，路燈、亭子、報架和腳踏車照關卡的位置。
掛上話筒後亭門那盞壁燈亮起來，和關卡一樣（地圖的 lamp_fixtures：ch5_ledger_broadcast_requested 成立後一直亮著）。
話筒從亭子的貼圖裡剪出來（tools/assets/build_ch5_booth_handset.py）：拿起時亭子換成摘下話筒的那一張，掛回去再換回來。
"""
from __future__ import annotations

from build_ch1_story import actor, cam, fade, letterbox, move, sfx, stage, wait
from ch2_stages import Stage, prop_layer
from level_set import LevelSet

STAGE_ID = "ch5_booth_call"
FLOOR = 292
SCALE = 2.0                       # 演員縮放，也是關卡像素 → 舞台的倍率
BOOTH_PROP = "anchor_phone_booth__phone_booth_warm"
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
SET = LevelSet("ch5_phone_alley", floor=FLOOR, scale=SCALE, anchor=BOOTH_PROP, anchor_x=BOOTH_POS[0])
PLATE_TOP = FLOOR - (320 - SET.plate["rect"][1]) * SCALE      # 關卡的地面在 y 320
# 亭門上的壁燈：關卡第 29 欄第 16 列那一盞，光從燈罩中間出來
WALL_LAMP = (SET.x(29 * 16 + 8), FLOOR - (320 - 257) * SCALE)
LAMP_OFF, LAMP_ON = "booth_lamp_off", "booth_lamp_on"
LAMP_LIGHT = ("booth_lamp_glow", "booth_lamp_spill")

RIN_START, RIN_AT = 360.0, 182.0  # 從巷子右邊走過來，停在亭子前、面向話機（話筒在手臂內）
RIN_PALM = [73, 40]
EAR = [RIN_AT + 3.0, 189.0]       # 手在耳後、下顎線後面，聽筒貼著耳朵；鏡頭這一側的臉（嘴、眼睛）不被擋（面向左）

SHOT_WIDE = dict(x=182.0, y=164.0, zoom=0.64)     # 整條巷子：左邊路燈、中間亭子、右邊報架和腳踏車，矮房子上面是夜空
WIDE_FEET = 231.0                 # 全景沒有台詞，地面可以低一點，多露出夜空
SHOT_CALL = dict(x=196.0, y=196.0, zoom=2.4)     # 她和話機：頭、話筒、撥號盤
CALL_FEET = 236.0
SHOT_PUSH = dict(x=186.0, y=196.0, zoom=2.6)     # 「公開帳本。」時慢慢推近（再近，背景會比人糊）


def _booth(layer: dict) -> dict:
    """關卡那座亭子；話筒拿起來時換成摘下話筒的那一張。"""
    if not str(layer.get("path", "")).endswith(f"/{BOOTH_PROP}.png"):
        return layer
    return {**layer, "id": BOOTH, "states": {"off_hook": {"path": OFF_HOOK_ART}}}


def _wall_lamp(ident: str, **extra) -> dict:
    layer = prop_layer("lamps", "lamps__bulkhead_wall", 0, 0, SCALE)
    return {**layer, "id": ident, "pos": [round(WALL_LAMP[0] - 6.9, 1), round(WALL_LAMP[1] - 13.5, 1)],
            "support": "鎖在亭門上，和關卡同一盞", **extra}


def handset_layer() -> dict:
    """拿在手上的話筒：掛著的時候是亭子圖上畫好的那支，拿起來才換成這一支。"""
    return {"kind": "sprite", "id": HANDSET, "path": HANDSET_ART, "pos": list(HANDSET_HOME), "scale": BOOTH_SCALE,
            "pivot": HANDSET_PIVOT, "source_width": 19, "filter": "linear", "support": "掛在話機左邊的掛鉤上；拿起來貼在耳邊",
            "visible": False}


STAGE = Stage(
    ident=STAGE_ID, floor=FLOOR, scale=SCALE, shot=(SHOT_WIDE["x"], SHOT_WIDE["y"], SHOT_WIDE["zoom"]),
    layers=(
        {"kind": "gradient", "top": "#02021a", "bottom": "#000000", "parallax": 0.0},
        *(_booth(layer) for layer in SET.layers(PLATE_TOP)),
        _wall_lamp(LAMP_OFF, modulate="#5c5e6c"),      # 熄著：和關卡一樣是暗的燈罩
        _wall_lamp(LAMP_ON, glow=True, lighting="baked"),
        {"kind": "glow", "id": LAMP_LIGHT[0], "pos": list(WALL_LAMP), "radius": 75, "color": "#ffb468", "intensity": 0.7, "additive": True},
        {"kind": "glow", "id": LAMP_LIGHT[1], "pos": [WALL_LAMP[0], FLOOR + 3], "radius": 90, "stretch": [1.8, 0.2], "color": "#ffb468",
         "intensity": 0.6, "additive": True},
        handset_layer(),
        {"kind": "rain", "depth": "front", "opacity": 0.38, "rain": 0.7, "floor": FLOOR},
    ),
    light_states=(
        ("before", {"lights": [1.0, 1.0, 0.0], "layers": {LAMP_ON: 0.0, LAMP_LIGHT[0]: 0.0, LAMP_LIGHT[1]: 0.0}}),
        ("lamp_on", {"lights": [1.0, 1.0, 1.0], "layers": {LAMP_ON: 1.0, LAMP_LIGHT[0]: 0.35, LAMP_LIGHT[1]: 0.25}}),
    ),
)


def _lights(state: str, time: float) -> dict:
    return dict(do="fx", kind="lights", state=state, time=time)


def _reach(to, time=0.5, prop=None, hand="front", wait_for=True) -> dict:
    step = dict(do="reach", id="rin", hand=hand, to=list(to), time=time, wait=wait_for, contact=RIN_PALM)
    if prop:
        step.update(space="prop", prop=prop)
    return step


def _let_go(hand="front", time=0.3) -> dict:
    return dict(do="reach", id="rin", hand=hand, release=True, time=time, wait=True)


def pick_up() -> tuple:
    """從掛鉤上拿起話筒，貼到耳邊。"""
    return (
        _reach(HANDSET_GRIP, time=0.5, prop=HANDSET),
        dict(do="prop_visible", id=HANDSET, visible=True),
        dict(do="prop_hold", id=HANDSET, actor="rin", hand="front", point=HANDSET_GRIP, follow_rotation=False),
        dict(do="prop", id=BOOTH, state="off_hook"),
        sfx("phone_pickup", -18),
        _reach(EAR, time=0.6),
    )


def dial() -> tuple:
    """話筒貼在耳邊，另一隻手撥號。"""
    return (
        _reach(DIAL, time=0.4, hand="back"),
        sfx("phone_dial", -24), wait(1.6),
        _let_go("back", 0.4),
    )


def holding() -> tuple:
    """話筒已經拿在耳邊（接著上一段）。"""
    return (
        dict(do="prop", id=BOOTH, state="off_hook"),
        _reach(HANDSET_GRIP, time=0.0, prop=HANDSET),
        dict(do="prop_visible", id=HANDSET, visible=True),
        dict(do="prop_hold", id=HANDSET, actor="rin", hand="front", point=HANDSET_GRIP, follow_rotation=False),
        _reach(EAR, time=0.0),
    )


def move_hand(to, time: float) -> dict:
    """拿著話筒的手移到舞台上的一點。"""
    return _reach(to, time=time)


def hang_up() -> tuple:
    """把話筒掛回去，手放下。"""
    return (
        _reach([HANDSET_HOME[0], HANDSET_HOME[1] + (HANDSET_GRIP[1] - HANDSET_PIVOT[1]) * BOOTH_SCALE], time=0.6),
        dict(do="prop_release", id=HANDSET),
        dict(do="prop_visible", id=HANDSET, visible=False),
        dict(do="prop_move", id=HANDSET, to=list(HANDSET_HOME), time=0),
        dict(do="prop", id=BOOTH, state="default"),
        sfx("phone_hangup", -22),
        _let_go("front", 0.4),
    )


def at_the_phone(shot: dict, fade_in: float = 0.4) -> tuple:
    """凜已經站在話機前（第六章的來電，NE-569）：同一座亭子、同一個站位，亭門的壁燈從第五章起一直亮著。"""
    return (
        stage(STAGE_ID, shot["x"], shot["y"], zoom=shot["zoom"], fade_in=fade_in, feet=CALL_FEET),
        _lights("lamp_on", 0.0),
        dict(actor("rin", "rin", RIN_AT, FLOOR, facing=-1, scale=SCALE), hands_still=True),
        letterbox(),
    )


def call_steps(say, lines) -> tuple:
    (rin1_who, rin1), (lamp_who, lamp), (rin2_who, rin2) = lines
    return (
        fade(1.0, 0.0),
        stage(STAGE_ID, SHOT_WIDE["x"], SHOT_WIDE["y"], zoom=SHOT_WIDE["zoom"], fade_in=0.0, feet=WIDE_FEET),
        _lights("before", 0.0),
        dict(actor("rin", "rin", RIN_START, FLOOR, facing=-1, scale=SCALE), hands_still=True),
        letterbox(), fade(0.0, 1.4),
        # 雨裡走到亭子前
        move("rin", RIN_AT, FLOOR, t=3.2),
        wait(0.5),
        # 拿起話筒、貼到耳邊；另一隻手撥號
        cam(**SHOT_CALL, t=0.0, feet=CALL_FEET),
        *pick_up(),
        *dial(),
        wait(0.8),
        say(rin1_who, rin1),
        say(lamp_who, lamp),
        cam(**SHOT_PUSH, t=2.4, feet=CALL_FEET),
        wait(0.8),
        say(rin2_who, rin2),
        wait(0.8),
        # 掛回去
        cam(**SHOT_CALL, t=0.0, feet=CALL_FEET),
        *hang_up(),
        # 拉遠：她站在雨裡的亭子旁，亭門上的壁燈亮起來
        cam(**SHOT_WIDE, t=2.6, feet=WIDE_FEET),
        wait(0.6),
        _lights("lamp_on", 0.5),
        wait(2.8),
        fade(1.0, 1.4),
    )
