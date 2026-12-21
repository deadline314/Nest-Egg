"""店面舞台的物件與三場戲的走位（NE-500，故事線 ST-68 的舞台需求 CH01_STAGING_REQUESTS.md）。

序章 PRO-1「雨裡的燈」、第一章 CH1-1「帶傘了嗎」、CH1-3「水燒乾了」的結尾都在當舖店面。
"""
from __future__ import annotations

# 店面的舞台物件（NE-500，ST-68 的舞台需求）。尺寸一律用「演員縮放 × 世界尺寸 ÷ 貼圖寬」。
SHOP_SCALE = 3.4
SP = "res://art/environment/scene_props/"
# 櫃台前緣：從立繪裁下來、夾在演員之間（actor_slot 1）。老 K 用第 0 組站在櫃台後，凜用第 2 組站在櫃台前。
# 預設不顯示，只有需要「人在櫃台後」的段落打開（其他段落沿用原本的站位）。
SHOP_COUNTER_FRONT = {
    "kind": "sprite", "id": "shop_counter_front", "path": "res://art/environment/scenes/pawnshop_front.webp",
    "region": [208, 478, 892, 294], "pos": [40, 203], "scale": 0.5, "source_width": 1536, "filter": "linear",
    "lighting": "baked", "actor_slot": 1, "visible": False,
}
# 地下室的門：和關卡一樣在櫃台左邊（關卡 x=42、櫃台 x=52），貼著後牆站在櫃台後那一層的地面（y≈336）。
# 平常關著、沒有光；老 K 下樓時打開（open），關上後門縫透出暖光（lit）。門用最後一組圖層（3），人走進門洞時被門框擋住。
SHOP_DOOR_SCALE = round(SHOP_SCALE * 33.6 / 249.0, 5)
SHOP_BASEMENT_DOOR = {
    "kind": "sprite", "id": "basement_door", "path": SP + "basement_door/basement_door__locked_iron_door_unlit.png",
    "pos": [-75, round(336 - 504 * SHOP_DOOR_SCALE, 2)], "scale": SHOP_DOOR_SCALE, "source_width": 249, "filter": "linear", "actor_slot": 3,
    "states": {"lit": {"path": SP + "basement_door/basement_door__locked_iron_door.png"},
               "open": {"path": SP + "basement_door/basement_door__iron_doorway_open.png"}},
    "support": "後牆上的門框，站在櫃台後那一層的地面 y=336",
}
# 傘桶：店門內側、櫃台右端旁（凜出門會經過它）。其中一把收起的黑傘歪著，老 K 從櫃台後伸手扶正。
SHOP_STAND_SCALE = round(SHOP_SCALE * 14.9 / 120.0, 5)
SHOP_UMBRELLA_STAND = {
    "kind": "sprite", "id": "shop_umbrella_stand", "path": SP + "harbor_street/harbor_street__umbrella_stand.png",
    "pos": [492, round(346 - 240 * SHOP_STAND_SCALE, 2)], "scale": SHOP_STAND_SCALE, "source_width": 120, "filter": "linear",
}
SHOP_LEANING_UMBRELLA = {
    "kind": "sprite", "id": "shop_leaning_umbrella", "path": SP + "ch2_medic_transport/ch2_medic_transport__closed_umbrella.png",
    "pivot": [51.0, 322.0], "pos": [512, 330], "scale": round(27.58 * SHOP_SCALE / 331.0, 5), "source_width": 109,
    "filter": "linear", "support": "傘尖插在傘桶裡",
}
SHOP_UMBRELLA_LEAN = -0.3
SHOP_UMBRELLA_HANDLE = [54.0, 50.0]
# 凜的本子：黑色硬皮、角被水泡過。拿在手上（closed）、翻開寫字（open）。
RIN_NOTEBOOK = {
    "kind": "sprite", "id": "rin_notebook", "path": SP + "rin_notebook/rin_notebook__closed.png",
    "pos": [0, 0], "scale": 0.17, "source_width": 120, "filter": "linear", "visible": False, "depth": "front",
    "states": {"open": {"path": SP + "rin_notebook/rin_notebook__open.png"}},
    "support": "凜手上",
}
RIN_NOTEBOOK_GRIP = [60.0, 42.0]


# 立繪下緣之外的地板（tools/story/shop_floor_apron.py 產生）：沒有對話框時鏡頭會拍到那裡。
SHOP_FLOOR_APRON = {
    "kind": "sprite", "id": "shop_floor_apron", "path": "res://art/environment/stages/pawnshop_front_floor.png",
    "pos": [-64, 396], "scale": 0.5, "source_width": 1536, "filter": "linear", "support": "立繪地板往前的延伸",
}


def shop_front_layers():
    return [SHOP_FLOOR_APRON, SHOP_LEANING_UMBRELLA, SHOP_UMBRELLA_STAND, SHOP_BASEMENT_DOOR, SHOP_COUNTER_FRONT, RIN_NOTEBOOK]


SHOP_FLOOR = 348
RIN_SCALE = 3.4
K_SCALE = 3.6
# 21:9 下人在框內最多推到 0.92（老 K 的頭頂 y≈145 要在上黑邊之下、凜的腳 y=348 要在對話框之上）。
SHOT_WIDE = (320, 290, 0.88)
SHOT_COUNTER = (285, 292, 0.92)   # 再往左會拍到立繪左緣外面


def _stage(fade, props, shot=SHOT_WIDE):
    return {"do": "scene", "id": "ch1_pawnshop_front", "pos": [shot[0], shot[1]], "zoom": shot[2], "fade": fade, "props": props}


def _actor(ident, kind, x, facing, layer, **extra):
    step = {"do": "actor", "id": ident, "kind": kind, "pos": [x, SHOP_FLOOR], "facing": facing,
            "scale": RIN_SCALE if kind == "rin" else K_SCALE, "weapon": "", "layer": layer}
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


# 凜拿本子：遠側的手在胸前拿著本子，近側的手在本子上寫（面向左，站在櫃台前 x=300 時）。
NOTEBOOK_AT_CHEST = (311.0, 211.0)
PEN_STROKES = ((308.0, 207.0), (305.0, 209.5))


def take_out_notebook(at=NOTEBOOK_AT_CHEST):
    s = RIN_NOTEBOOK["scale"]
    pos = [round(at[0] - RIN_NOTEBOOK_GRIP[0] * s, 2), round(at[1] - RIN_NOTEBOOK_GRIP[1] * s, 2)]
    return [
        {"do": "prop_move", "id": "rin_notebook", "to": pos, "time": 0},
        _reach("rin", (at[0] + 6, at[1] - 10), hand="back", time=0.35),  # 手伸進外套內袋
        {"do": "prop_visible", "id": "rin_notebook", "visible": True},
        _reach("rin", RIN_NOTEBOOK_GRIP, hand="back", prop="rin_notebook", time=0.35),
        {"do": "prop_hold", "id": "rin_notebook", "actor": "rin", "hand": "back", "point": RIN_NOTEBOOK_GRIP, "follow_rotation": False},
        {"do": "prop", "id": "rin_notebook", "state": "open"},
    ]


def write_in_notebook(strokes=PEN_STROKES):
    return [_reach("rin", point, time=0.24) for point in strokes]


def put_away_notebook(at=NOTEBOOK_AT_CHEST):
    return [
        _release("rin", time=0.25),
        {"do": "prop", "id": "rin_notebook", "state": "default"},
        _reach("rin", (at[0] + 6, at[1] - 10), hand="back", time=0.35),
        {"do": "prop_release", "id": "rin_notebook"},
        {"do": "prop_visible", "id": "rin_notebook", "visible": False},
        _release("rin", hand="back"),
    ]


def prologue_shop(say, wait, fade):
    """PRO-1 雨裡的燈：凜進門甩雨、回頭看門扣；走到櫃台前掏本子寫數字；老 K 在櫃台後擦手、探頭看本子；「保單」那句之後他擦手的動作停住。"""
    return [
        _stage(1.0, {"shop_counter_front": {"visible": True}, "shop_leaning_umbrella": {"angle": SHOP_UMBRELLA_LEAN}}),
        _actor("k", "old_k", 175, 1, 0, speaker="old_k", loop="wipe_hands"),
        _actor("rin", "rin", 600, -1, 2, speaker="rin", pose="idle"),
        {"do": "sfx", "id": "door_wood_close", "volume": -10},
        {"do": "gesture", "id": "rin", "name": "hair_sweep"},  # 進門甩雨
        wait(0.6),
        say("old_k", "帶上門，順手把鞋擦乾。巢蛋當舖可不收雨水喔。"),
        {"do": "face", "id": "rin", "dir": 1},  # 回頭看門
        say("rin", "外面那個門扣又鬆了，我等一下看。"),
        {"do": "face", "id": "rin", "dir": -1},
        _move("rin", 320, 1.4),
        *take_out_notebook(),
        *write_in_notebook(),
        {"do": "pose", "id": "k", "pose": "idle", "loop": ""},
        _move("k", 218, 0.8),  # 櫃台後探頭看本子
        {"do": "face", "id": "k", "dir": 1},
        {"do": "pose", "id": "k", "pose": "idle", "loop": "wipe_hands"},
        say("old_k", "又在算晴岸那間？上層光是電梯就要換兩趟喔。"),
        _cam(SHOT_COUNTER, 2.4),
        *write_in_notebook(PEN_STROKES[::-1]),
        say("rin", "存到27,400了。那間要480,000，下午有太陽，我想讓你搬過去。"),
        say("old_k", "我在這裡住得好好的，飯也煮得熟。"),
        *write_in_notebook(),
        say("rin", "你這間連外面有沒有出太陽都看不出來。一成照樣給你，反正死了有保單。"),
        # 擦手停住：全作第一個伏筆。兩手停在櫃台上方擦到一半的位置約 0.9 秒，不加特寫與音效，再接著擦。
        dict(_reach("k", (232.0, 196.0), time=0.12), wait=False),
        _reach("k", (225.0, 199.0), hand="back", time=0.12),
        wait(0.9),
        dict(_release("k", time=0.3), wait=False),
        _release("k", hand="back", time=0.3),
        say("old_k", "先把今天過完。後面那批靶等你試，飯我留著。"),
        *put_away_notebook(),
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
    """CH1-1 帶傘了嗎：凜往門口走、經過傘桶不看；老 K 在櫃台後問；凜在門口回頭；出門後老 K 伸手把歪掉的傘扶正。"""
    return [
        _stage(1.0, {"shop_counter_front": {"visible": True}, "shop_leaning_umbrella": {"angle": SHOP_UMBRELLA_LEAN}}),
        _actor("k", "old_k", 175, 1, 0, speaker="old_k", loop="wipe_hands"),
        _actor("rin", "rin", 300, 1, 2, speaker="rin", pose="idle"),
        _move("rin", 612, 2.8, wait=False),  # 邊走邊回，經過傘桶不轉頭
        wait(0.5),
        say("old_k", "帶傘了嗎？"),
        say("rin", "下面本來就是水。"),
        say("old_k", "桶裡那些是禾留下的，借了不用還喔。"),
        {"do": "face", "id": "rin", "dir": -1},  # 在門口停下、回頭
        wait(0.6),
        say("rin", "我又不是不回來。"),
        say("old_k", "那也要帶。"),
        {"do": "face", "id": "rin", "dir": 1},
        say("rin", "飯留著，我回來吃。"),
        {"do": "sfx", "id": "door_wood_open", "volume": -10},
        _move("rin", 720, 0.9),
        {"do": "remove", "id": "rin"},
        {"do": "sfx", "id": "door_wood_close", "volume": -12},
        # 最後只剩老 K：他看著傘桶，從櫃台後伸手把歪掉的那把扶正。
        {"do": "pose", "id": "k", "pose": "idle", "loop": ""},
        _move("k", 464, 1.2),
        {"do": "face", "id": "k", "dir": 1},
        _cam((356, 292, 0.92), 1.4),  # 右緣不超出立繪（704 − 320 ÷ 0.92）
        {"do": "pose", "id": "k", "pose": "stoop", "pose_reason": "傘柄在大腿高，彎腰伸手扶正傘桶裡歪掉的傘。", "pose_support": "雙腳踩在櫃台後的地面。"},
        wait(0.4),
        _reach("k", SHOP_UMBRELLA_HANDLE, prop="shop_leaning_umbrella", time=0.45),
        {"do": "prop_hold", "id": "shop_leaning_umbrella", "actor": "k", "hand": "front", "point": SHOP_UMBRELLA_HANDLE, "follow_rotation": True},
        _reach("k", _handle_at(0.0), time=0.6, angle=-SHOP_UMBRELLA_LEAN),
        {"do": "prop_release", "id": "shop_leaning_umbrella"},
        _release("k", time=0.4),
        {"do": "pose", "id": "k", "pose": "idle"},
        wait(0.8),
        fade(1.0, 0.9),
    ]


def basement_light(wait):
    """CH1-3 的結尾：老 K 從廚房到店面，解開櫃台左邊地下室門的鍊子下樓；凜跟到店面，看著門縫的光，掏出本子。"""
    return [
        _stage(0.4, {"basement_door": {"state": "default"}}, shot=(300, 291, 0.88)),
        _actor("k", "old_k", 710, -1, 0, speaker="old_k"),  # 整個人在畫面外（右緣 664）：淡入時不能露出半個身體站著等
        _move("k", 52, 2.16),
        _reach("k", (40, 232), time=0.4, angle=3.14),  # 解開門上的鍊子
        {"do": "sfx", "id": "door_locked", "volume": -14},
        _release("k", time=0.3),
        {"do": "prop", "id": "basement_door", "state": "open"},
        {"do": "sfx", "id": "door_steel_open", "volume": -12},
        _move("k", -18, 1.0),  # 走進門洞，被門框擋住
        {"do": "remove", "id": "k"},
        {"do": "prop", "id": "basement_door", "state": "lit"},
        {"do": "sfx", "id": "door_steel_close", "volume": -14},
        _actor("rin", "rin", 710, -1, 2, speaker="rin", pose="idle"),
        _move("rin", 170, 1.76),
        wait(0.8),  # 看著門縫的光
        *take_out_notebook((161.0, 211.0)),
        *write_in_notebook(((158.0, 207.0), (155.0, 209.0))),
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
        _stage(0.35, {"basement_door": {"state": "lit"}}, shot=(292, 292, 0.9)),  # 本子收好之後切回來：凜看著門縫
        _actor("rin", "rin", 170, -1, 2, speaker="rin", pose="idle"),
        _cam((285, 292, 0.92), 2.0),
        wait(1.4),
        fade(1.0, 1.4),
    ]


