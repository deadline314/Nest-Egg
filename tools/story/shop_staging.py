"""當舖店面三場戲的走位（NE-500，故事線 ST-68 的舞台需求 CH01_STAGING_REQUESTS.md；NE-575 改演在關卡的店面）。

序章 PRO-1「雨裡的燈」、第一章 CH1-1「帶傘了嗎」、CH1-3「水燒乾了」的結尾都在當舖店面，擺設和位置照第一章的關卡：
前門在右邊、傘桶在門和工作桌之間、地下室的鐵門在櫃台左邊。前兩場是晚上，最後一場是天亮（同一間店，兩張背景）。
圖層：老K第 0 組、櫃台和檯面上的東西第 1 組、凜第 2 組、門板第 3 組（人走進門洞、門關上時被門擋住）。
"""
from __future__ import annotations

from shop_level import COUNTER, FLOOR as SHOP_FLOOR, SCALE as SHOP_SCALE, shop_layers, shop_stage
from stage_model import standing_shot

SP = "res://art/environment/scene_props/"
NIGHT_STAGE, DAWN_STAGE = "ch1_pawnshop_shop", "ch1_pawnshop_shop_dawn"
STAND = "harbor_street__umbrella_stand"
IRON_DOOR = "basement_door__locked_iron_door"

# 前門：關卡的出入口（第 74 欄，32×68），門框和門板是同兩張圖（data/environment/door_looks.json 的 wood）。
FRONT_DOOR_X = 810.0
_FRAME_W, _FRAME_H = 32 * SHOP_SCALE, 68 * SHOP_SCALE
_OPENING = (0.1437, 0.1118, 0.8438, 0.9529)


def _front_door() -> list[dict]:
    left, top = FRONT_DOOR_X - _FRAME_W / 2, SHOP_FLOOR - _FRAME_H
    leaf_scale = _FRAME_W * (_OPENING[2] - _OPENING[0]) / 224
    return [
        {"kind": "sprite", "id": "front_door_frame", "path": SP + "door_parts/door_parts__wood_frame.png", "pos": [round(left, 1), round(top, 1)],
         "scale": round(_FRAME_W / 320, 4), "source_width": 320, "filter": "linear", "support": "店的前門，和關卡同一個位置"},
        {"kind": "sprite", "id": "front_door", "path": SP + "door_parts/door_parts__wood_leaf.png",
         "pos": [round(left + _FRAME_W * _OPENING[0], 1), round(top + _FRAME_H * _OPENING[1], 1)],
         "scale": round(leaf_scale, 4), "source_width": 224, "filter": "linear", "actor_slot": 3, "support": "前門的門板"},
    ]


# 傘桶裡有一把收起的黑傘歪著，老K伸手扶正。
SHOP_LEANING_UMBRELLA = {
    "kind": "sprite", "id": "shop_leaning_umbrella", "path": SP + "ch2_medic_transport/ch2_medic_transport__closed_umbrella.png",
    "pivot": [51.0, 322.0], "pos": [646, 282.6], "scale": round(27.58 * SHOP_SCALE / 331.0, 5), "source_width": 109,
    "filter": "linear", "support": "傘尖插在傘桶裡",
}
SHOP_UMBRELLA_LEAN = -0.26
SHOP_UMBRELLA_HANDLE = [54.0, 50.0]
# 凜的本子：黑色硬皮、角被水泡過。拿在手上（closed）、翻開寫字（open）。
RIN_NOTEBOOK = {
    "kind": "sprite", "id": "rin_notebook", "path": SP + "rin_notebook/rin_notebook__closed.png",
    "pos": [0, 0], "scale": 0.1, "source_width": 120, "filter": "linear", "visible": False, "depth": "front",
    "states": {"open": {"path": SP + "rin_notebook/rin_notebook__open.png"}},
    "support": "凜手上",
}
RIN_NOTEBOOK_GRIP = [60.0, 42.0]

SHOT_DOOR = standing_shot(SHOP_FLOOR, 650, 1.4)  # 前門和凜
SHOT_COUNTER = standing_shot(SHOP_FLOOR, 262, 1.5)  # 櫃台兩邊的兩個人
SHOT_LEAVING = standing_shot(SHOP_FLOOR, 602, 1.36)  # 櫃台右端到前門
SHOT_STAND = standing_shot(SHOP_FLOOR, 640, 1.55)  # 老K和傘桶
SHOT_BASEMENT = standing_shot(SHOP_FLOOR, -60, 1.4)  # 鐵門和店裡
SHOT_LAST = standing_shot(SHOP_FLOOR, -84, 1.55)  # 凜的臉與門縫
K_COUNTER_X, K_PEEK_X = 200, 236  # 櫃台後面
RIN_COUNTER_X = 318               # 櫃台右端前面
K_SEES_OFF_X = 398                # 櫃台和工作桌之間
K_STAND_X = 622                   # 傘桶左邊
RIN_WATCH_X = -90                 # 地下室門的右邊


def _shop(plate: str, ident: str, shot: tuple[float, float, float]):
    level, base = shop_layers(plate, replace=_ON_COUNTER[plate])
    layers = []
    for layer in base:
        if STAND in str(layer.get("path", "")):
            layers.append(SHOP_LEANING_UMBRELLA)   # 插在桶子裡：畫在桶子後面
        layers.append(layer)
    if plate == "ch1_pawnshop_shop":
        layers += _front_door()
    return shop_stage(ident, (*layers, RIN_NOTEBOOK), dict(x=shot[0], y=shot[1], zoom=shot[2]))


_COUNTER_SLOT = {COUNTER: {"id": "shop_counter", "actor_slot": 1}, "pawnshop_front__locked_ledger_box": {"actor_slot": 1}}
_ON_COUNTER = {
    "ch1_pawnshop_shop": _COUNTER_SLOT,
    "ch1_dawn_shop": {**_COUNTER_SLOT, IRON_DOOR: {
        "id": "basement_door", "level_prop": IRON_DOOR, "path": SP + "basement_door/basement_door__locked_iron_door_unlit.png", "glow": False, "actor_slot": 3,
        "states": {"lit": {"path": SP + "basement_door/basement_door__locked_iron_door.png"},
                   "open": {"path": SP + "basement_door/basement_door__iron_doorway_open.png"}}}},
}
STAGES = (_shop("ch1_pawnshop_shop", NIGHT_STAGE, SHOT_DOOR), _shop("ch1_dawn_shop", DAWN_STAGE, SHOT_BASEMENT))


def _stage(fade, props, shot, ident=NIGHT_STAGE):
    return {"do": "scene", "id": ident, "pos": [shot[0], shot[1]], "zoom": shot[2], "fade": fade, "props": props}


def _actor(ident, kind, x, facing, layer, **extra):
    step = {"do": "actor", "id": ident, "kind": kind, "pos": [x, SHOP_FLOOR], "facing": facing,
            "scale": SHOP_SCALE, "weapon": "", "layer": layer}
    step.update(extra)
    return step


def _move(ident, x, time, wait=True):
    return {"do": "move", "id": ident, "to": [x, SHOP_FLOOR], "time": time, "wait": wait, "pose": "walk", "then": "idle"}


def _cam(shot, time):
    return {"do": "camera", "pos": [shot[0], shot[1]], "zoom": shot[2], "time": time, "wait": False}


def _reach(ident, to, *, hand="front", prop=None, time=0.4, angle=0.0):
    step = {"do": "reach", "id": ident, "hand": hand, "to": list(to), "time": time, "wait": True, "angle": angle}
    if prop:
        step.update(space="prop", prop=prop)
    return step


def _release(ident, hand="front", time=0.35):
    return {"do": "reach", "id": ident, "hand": hand, "release": True, "time": time, "wait": True}


# 凜拿本子：遠側的手在胸前拿著本子，近側的手在本子上寫（面向左；位置相對於她站的地方）。
NOTEBOOK_AT_CHEST = (-18.0, -78.0)   # 離身體近一點手肘就會翹到背後
PEN_STROKES = ((-19.8, -80.4), (-21.5, -78.9))
IN_POCKET = (9.0, 6.0)


def _by_rin(x, point):
    return (round(x + point[0], 2), round(SHOP_FLOOR + point[1], 2))


def take_out_notebook(x):
    at = _by_rin(x, NOTEBOOK_AT_CHEST)
    s = RIN_NOTEBOOK["scale"]
    pos = [round(at[0] - RIN_NOTEBOOK_GRIP[0] * s, 2), round(at[1] - RIN_NOTEBOOK_GRIP[1] * s, 2)]
    return [
        {"do": "prop_move", "id": "rin_notebook", "to": pos, "time": 0},
        _reach("rin", (at[0] + IN_POCKET[0], at[1] + IN_POCKET[1]), hand="back", time=0.35),  # 手伸進外套內袋
        {"do": "prop_visible", "id": "rin_notebook", "visible": True},
        _reach("rin", RIN_NOTEBOOK_GRIP, hand="back", prop="rin_notebook", time=0.35),
        {"do": "prop_hold", "id": "rin_notebook", "actor": "rin", "hand": "back", "point": RIN_NOTEBOOK_GRIP, "follow_rotation": False},
        {"do": "prop", "id": "rin_notebook", "state": "open"},
    ]


def write_in_notebook(x, strokes=PEN_STROKES):
    return [_reach("rin", _by_rin(x, point), time=0.24) for point in strokes]


def put_away_notebook(x):
    at = _by_rin(x, NOTEBOOK_AT_CHEST)
    return [
        _release("rin", time=0.25),
        {"do": "prop", "id": "rin_notebook", "state": "default"},
        _reach("rin", (at[0] + IN_POCKET[0], at[1] + IN_POCKET[1]), hand="back", time=0.35),
        {"do": "prop_release", "id": "rin_notebook"},
        {"do": "prop_visible", "id": "rin_notebook", "visible": False},
        _release("rin", hand="back"),
    ]


def prologue_shop(say, wait, fade):
    """PRO-1 雨裡的燈：凜進門甩雨、回頭看門扣；走到櫃台前掏本子寫數字；老K在櫃台後擦手、探頭看本子；「保單」那句之後他擦手的動作停住。"""
    return [
        _stage(1.0, {"shop_leaning_umbrella": {"angle": SHOP_UMBRELLA_LEAN}}, SHOT_DOOR),
        _actor("k", "old_k", K_COUNTER_X, 1, 0, speaker="old_k", loop="wipe_hands"),
        _actor("rin", "rin", 770, -1, 2, speaker="rin", pose="idle"),
        {"do": "sfx", "id": "door_wood_close", "volume": -10},
        {"do": "gesture", "id": "rin", "name": "hair_sweep"},  # 進門甩雨
        wait(0.6),
        say("old_k", "把門關上，鞋子擦一擦。巢蛋當舖不收雨水喔。"),
        {"do": "face", "id": "rin", "dir": 1},  # 回頭看門
        say("rin", "你那個門扣又鬆了。"),
        {"do": "face", "id": "rin", "dir": -1},
        _cam(SHOT_COUNTER, 3.4),
        _move("rin", RIN_COUNTER_X, 3.4),
        wait(0.3),
        *take_out_notebook(RIN_COUNTER_X),
        *write_in_notebook(RIN_COUNTER_X),
        {"do": "pose", "id": "k", "pose": "idle", "loop": ""},
        _move("k", K_PEEK_X, 0.6),  # 櫃台後探頭看本子
        {"do": "face", "id": "k", "dir": 1},
        {"do": "pose", "id": "k", "pose": "idle", "loop": "wipe_hands"},
        say("old_k", "妳又在算晴岸那間房子的錢喔。那麼遠，電梯就要換兩次。"),
        *write_in_notebook(RIN_COUNTER_X, PEN_STROKES[::-1]),
        say("rin", "要四十八萬，我已經存了兩萬七千四。那裡下午有太陽，你衣服才會乾。"),
        say("old_k", "我在這裡住得很好啊，衣服多晾幾天就乾了。"),
        *write_in_notebook(RIN_COUNTER_X),
        say("rin", "你有多久沒曬到太陽了？……那一成我會照樣給你，你不要把我的保單停掉。"),
        # 擦手停住：全作第一個伏筆。兩手停在櫃台上方擦到一半的位置約 0.9 秒，不加特寫與音效，再接著擦。
        dict(_reach("k", (K_PEEK_X + 8.2, SHOP_FLOOR - 89.4), time=0.12), wait=False),
        _reach("k", (K_PEEK_X + 4.1, SHOP_FLOOR - 87.6), hand="back", time=0.12),
        wait(0.9),
        dict(_release("k", time=0.3), wait=False),
        _release("k", hand="back", time=0.3),
        say("old_k", "後面剛收了一批靶，妳去試試看，試完再來吃飯。"),
        *put_away_notebook(RIN_COUNTER_X),
        fade(1.0, 0.8),
    ]


def _handle_at(angle):
    """收起的黑傘轉 angle 時，傘柄在舞台上的位置（支點是插在傘桶裡的傘尖）。"""
    from math import cos, sin
    s = SHOP_LEANING_UMBRELLA["scale"]
    dx, dy = (SHOP_UMBRELLA_HANDLE[0] - 51.0) * s, (SHOP_UMBRELLA_HANDLE[1] - 322.0) * s
    px, py = SHOP_LEANING_UMBRELLA["pos"]
    return [round(px + dx * cos(angle) - dy * sin(angle), 2), round(py + dx * sin(angle) + dy * cos(angle), 2)]


def umbrella_at_the_door(say, wait, fade):
    """CH1-1 帶傘了嗎：凜往門口走、經過傘桶不看；老K站在櫃台旁問；凜在門口回頭；出門後老K伸手把歪掉的傘扶正。"""
    return [
        _stage(1.0, {"shop_leaning_umbrella": {"angle": SHOP_UMBRELLA_LEAN}}, SHOT_LEAVING),
        _actor("k", "old_k", K_SEES_OFF_X, 1, 0, speaker="old_k", loop="wipe_hands"),
        _actor("rin", "rin", 470, 1, 2, speaker="rin", pose="idle"),
        _move("rin", 764, 2.7, wait=False),  # 邊走邊回，經過傘桶不轉頭；停在門板左邊，門板畫在人前面
        wait(0.5),
        say("old_k", "帶傘了嗎？"),
        say("rin", "下面本來就是水。"),
        say("old_k", "桶子裡那些傘都是禾留下來的，妳拿一把去，不用還喔。"),
        {"do": "face", "id": "rin", "dir": -1},  # 在門口停下、回頭
        wait(0.6),
        say("rin", "我又不是不回來。"),
        say("old_k", "那也要帶。"),
        {"do": "face", "id": "rin", "dir": 1},
        say("rin", "飯先留著，我回來再吃。"),
        {"do": "sfx", "id": "door_wood_open", "volume": -10},
        {"do": "prop_visible", "id": "front_door", "visible": False},
        _move("rin", FRONT_DOOR_X, 0.4),
        wait(0.2),
        {"do": "prop_visible", "id": "front_door", "visible": True},
        {"do": "remove", "id": "rin"},
        {"do": "sfx", "id": "door_wood_close", "volume": -12},
        # 最後只剩老K：他走到傘桶旁，把歪掉的那把扶正。
        {"do": "pose", "id": "k", "pose": "idle", "loop": ""},
        _cam(SHOT_STAND, 2.0),
        _move("k", K_STAND_X, 2.0),
        {"do": "face", "id": "k", "dir": 1},
        {"do": "pose", "id": "k", "pose": "stoop", "pose_reason": "傘柄在大腿高，彎腰伸手扶正傘桶裡歪掉的傘。", "pose_support": "雙腳踩著店裡的地板。"},
        wait(0.4),
        _reach("k", SHOP_UMBRELLA_HANDLE, prop="shop_leaning_umbrella", time=0.45, angle=1.3),
        {"do": "prop_hold", "id": "shop_leaning_umbrella", "actor": "k", "hand": "front", "point": SHOP_UMBRELLA_HANDLE, "follow_rotation": False},
        {"do": "prop_move", "id": "shop_leaning_umbrella", "angle": 0.0, "time": 0.6, "wait": False},
        _reach("k", _handle_at(0.0), time=0.6, angle=1.3),
        {"do": "prop_release", "id": "shop_leaning_umbrella"},
        _release("k", time=0.4),
        {"do": "pose", "id": "k", "pose": "idle"},
        wait(0.8),
        fade(1.0, 0.9),
    ]


def basement_light(wait):
    """CH1-3 的結尾：老K從廚房走回店面，解開櫃台左邊地下室門的鍊子下樓；凜跟到店面，看著門縫的光，掏出本子。"""
    return [
        _stage(0.4, {"basement_door": {"state": "default"}}, SHOT_BASEMENT, DAWN_STAGE),
        _actor("k", "old_k", 210, -1, 0, speaker="old_k"),  # 整個人在畫面外（右緣 168）：淡入時不能露出半個身體站著等
        _move("k", -160, 2.9),
        _reach("k", (-164, 224), time=0.4, angle=1.38),  # 解開門上的鍊子
        {"do": "sfx", "id": "door_locked", "volume": -14},
        _release("k", time=0.3),
        {"do": "prop", "id": "basement_door", "state": "open"},
        {"do": "sfx", "id": "door_steel_open", "volume": -12},
        _move("k", -198, 0.8),  # 走進門洞，被門框擋住
        {"do": "remove", "id": "k"},
        {"do": "prop", "id": "basement_door", "state": "lit"},
        {"do": "sfx", "id": "door_steel_close", "volume": -14},
        _actor("rin", "rin", 210, -1, 2, speaker="rin", pose="idle"),
        _move("rin", RIN_WATCH_X, 2.4),
        wait(0.8),  # 看著門縫的光
        *take_out_notebook(RIN_WATCH_X),
        *write_in_notebook(RIN_WATCH_X),
    ]


def notebook_insert(wait):
    """本子的特寫：寫下 800，劃掉，旁邊寫「明早」（字在舞台上太小，用插入鏡頭）。"""
    return [
        {"do": "scene", "id": "rin_notebook_insert", "fade": 0.35, "props": {"notebook_page": {"state": "amount"}}},
        wait(0.5),
        {"do": "prop", "id": "notebook_page", "state": "pay"},
        {"do": "sfx", "id": "pickup", "volume": -24},
        wait(0.6),
        {"do": "prop", "id": "notebook_page", "state": "struck"},
        wait(0.5),
        {"do": "prop", "id": "notebook_page", "state": "morning"},
        wait(0.7),
    ]


def basement_last_look(wait, fade):
    """回到店面：凜闔上本子，看著門縫的光；最後一格同時看得到她的臉與門縫。"""
    return [
        _stage(0.35, {"basement_door": {"state": "lit"}}, standing_shot(SHOP_FLOOR, SHOT_LAST[0] + 14, 1.45), DAWN_STAGE),  # 本子收好之後切回來：凜看著門縫
        _actor("rin", "rin", RIN_WATCH_X, -1, 2, speaker="rin", pose="idle"),
        _cam(SHOT_LAST, 2.0),
        wait(1.4),
        fade(1.0, 1.4),
    ]


