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


# 傘桶裡歪著一把彎柄黑傘，老K把它抽出來拿在手上。傘和「少了這把傘的桶子」是分開的兩張圖（tools/assets/build_shop_umbrella.py）：
# 傘畫在桶子後面，木條和別的傘擋在它前面，抽的時候才是從桶子裡出來。位置照傘桶圖的像素算。
STAND_POS, STAND_PX = (634.0, 232.0), 0.2483
UMBRELLA_PX = round(215 * STAND_PX / 470, 5)
UMBRELLA_TIP = [48.0, 470.0]
SHOP_UMBRELLA_LEAN = -0.155
SHOP_LEANING_UMBRELLA = {
    "kind": "sprite", "id": "shop_leaning_umbrella", "path": SP + "shop_umbrella/shop_umbrella__black.png",
    "pivot": UMBRELLA_TIP, "pos": [round(STAND_POS[0] + 43 * STAND_PX, 2), round(STAND_POS[1] + 215 * STAND_PX, 2)], "scale": UMBRELLA_PX, "source_width": 96,
    "angle": SHOP_UMBRELLA_LEAN, "filter": "linear", "support": "傘尖插在傘桶裡",
}
SHOP_UMBRELLA_HANDLE = [47.5, 66.0]   # 彎柄下面直的那一段：拳頭上面看得到彎柄
OLD_K_PALM = [92.0, 46.0]             # 老K手的圖上，手指彎起來握住東西的地方（他只有這一張手，手指本來就彎著）
PINCH = {"grip": True, "shape": "pinch"}      # 捏紙的手：凜遠側的手拇指在紙前面，老K近側的手手指在紙前面（art_src/characters/pinch_hand/build.py）
PAPERS = ("opening_receipt", "opening_ticket")
UMBRELLA_PULL = 34.0                  # 順著傘的方向往上抽多遠，傘尖才離開桶口
# 凜的本子：黑色硬皮、角被水泡過。拿在手上（closed）、翻開寫字（open）。
RIN_NOTEBOOK = {
    "kind": "sprite", "id": "rin_notebook", "path": SP + "rin_notebook/rin_notebook__closed.png",
    "pos": [0, 0], "scale": 0.14, "source_width": 120, "filter": "linear", "visible": False, "depth": "front",
    "states": {"open": {"path": SP + "rin_notebook/rin_notebook__open.png"}},
    "support": "凜手上",
}
RIN_NOTEBOOK_GRIP = [60.0, 64.0]   # 拇指壓在書溝下緣：手只擋住底下一點，兩頁都看得到（ST-94）
# 開場後第一次回店（NE-637）：麵攤撿到的收據、巷底撿到的湯票、沒電的鞋子，和換電池時坐的凳子（同第六章那張）。
# 平常都收著，演那兩段才拿出來。鞋子是凜腳上那一隻的圖，壓暗、不發光，和她腳上一樣大。
RIN_RECEIPT_GRIP, K_RECEIPT_GRIP = [68.0, 60.0], [22.0, 70.0]
RIN_TICKET_GRIP, K_TICKET_GRIP = [330.0, 250.0], [98.0, 280.0]
BOOT_GRIP = [20.0, 60.0]
INNER_POCKET = (-14.5, -69.0)           # 外套內袋：用遠側的手掏，紙從身體後面出來，不會憑空出現在半空
PAPER_UP = (-36.0, -84.0)              # 凜把紙拿在胸前：上臂貼著身體、手肘彎著；要給人才往前遞


def _in_hand(ident, path, scale, width, **extra):
    return {"kind": "sprite", "id": ident, "path": "res://art/" + path, "pos": [0, 0], "scale": scale, "source_width": width,
            "filter": "linear", "visible": False, "depth": "front", "support": "手上", **extra}


OPENING_PROPS = {prop["id"]: prop for prop in (
    _in_hand("opening_receipt", "items/world/document.png", 0.13, 96),
    _in_hand("opening_ticket", "items/icons/doc_flyer_hd.png", 0.03, 384),
    _in_hand("opening_boot", "characters/rin/parts/foot.png", 0.0693, 222, glow=False, modulate="#6b6b6b"),
)}
BEHIND_COUNTER = SHOP_FLOOR - 4        # 坐在櫃台後面的人離鏡頭遠一點，腳才不會從櫃台底下露出來
STOOL_X, STOOL_TOP = 239.0, BEHIND_COUNTER - 21 * SHOP_SCALE
OPENING_STOOL = {
    "kind": "sprite", "id": "opening_stool", "path": SP + "radio_workbench/radio_workbench__worn_stool_alone.png",
    "pos": [STOOL_X, STOOL_TOP], "scale": round(13.75 * SHOP_SCALE / 165, 4), "source_width": 165, "filter": "linear", "visible": False,
}
SHOT_DOOR = standing_shot(SHOP_FLOOR, 650, 1.4)  # 前門和凜
SHOT_COUNTER = standing_shot(SHOP_FLOOR, 262, 1.5)  # 櫃台兩邊的兩個人
SHOT_LEAVING = standing_shot(SHOP_FLOOR, 602, 1.36)  # 櫃台右端到前門
SHOT_STAND = standing_shot(SHOP_FLOOR, 640, 1.55)  # 老K和傘桶
SHOT_BASEMENT = standing_shot(SHOP_FLOOR, -60, 1.4)  # 鐵門和店裡
SHOT_LAST = standing_shot(SHOP_FLOOR, -66, 1.55)  # 凜的臉與門縫
SHOT_PUDDLE = (-168.0, 281.0, 3.4)  # 門縫和門邊的水窪：水停了，看波紋就知道（NE-685）
K_COUNTER_X = 200  # 櫃台後面
RIN_COUNTER_X = 318               # 櫃台右端前面
K_SEES_OFF_X = 398                # 櫃台和工作桌之間
K_STAND_X = 608                   # 傘桶左邊：再靠近，直起身時手肘會翹到背後
RIN_ENTERS_X = 330                # 從廚房走進店裡
RIN_WATCH_X = 62                  # 櫃台左端，看得到地下室的門
RIN_LEAVES_X = 94                 # 收好本子轉身要走，走到這裡水聲停了


def _shop(plate: str, ident: str, shot: tuple[float, float, float]):
    level, base = shop_layers(plate, replace=_ON_COUNTER[plate])
    layers = []
    for layer in base:
        if STAND in str(layer.get("path", "")):
            layers.append(SHOP_LEANING_UMBRELLA)   # 插在桶子裡：畫在桶子後面
            layer = {**layer, "path": SP + "shop_umbrella/shop_umbrella__stand.png", "level_prop": "harbor_street__umbrella_stand"}
        layers.append(layer)
    if plate == "ch1_pawnshop_shop":
        layers += _front_door()
        layers.insert(next(i for i, layer in enumerate(layers) if layer.get("id") == "front_door_frame"), OPENING_STOOL)
        layers += OPENING_PROPS.values()
    if plate == "ch1_dawn_shop":
        layers += [BASEMENT_DRIP, DOOR_LIGHT, OPENING_PROPS["opening_receipt"]]
    seat = (dict(id="opening_stool_seat", kind="stool", rect=[STOOL_X, STOOL_TOP, 27.5, BEHIND_COUNTER - STOOL_TOP]),) if plate == "ch1_pawnshop_shop" else ()
    return shop_stage(ident, (*layers, RIN_NOTEBOOK), dict(x=shot[0], y=shot[1], zoom=shot[2]), furniture=seat,
                      light_states=DOOR_LIGHT_STATES if plate == "ch1_dawn_shop" else ())


# 第一章最後一晚（NE-685）：水管漏的水也滴在地下室門邊，樓下的水聲停了，這裡的水窪同時靜下來——關掉聲音也看得出來。
BASEMENT_DRIP = {"kind": "drip", "id": "basement_drip", "from": [-133.0, 96.0], "to": [-133.0, 292.4], "size": [34.0, 4.4]}
# 門縫照到地上的光（tools/story/basement_door_art.py）；亮多少由燈光狀態決定。
DOOR_LIGHT = {"kind": "sprite", "id": "basement_door_light", "path": "res://art/environment/stages/ch1_dawn_door_light.webp", "pos": [-330.0, 262.0],
              "scale": 0.23344, "source_width": 1585, "filter": "linear", "additive": True, "visible": False, "actor_slot": 3, "support": "照在地板上的光"}
DOOR_LIGHT_STATES = (
    ("door_dark", {"lights": [1.0, 0.0], "layers": {"basement_door_light": 0.0}}),
    ("door_gap", {"lights": [1.0, 0.4], "layers": {"basement_door_light": 0.5}}),
    ("door_spill", {"lights": [1.0, 1.7], "layers": {"basement_door_light": 1.0}}),
)


def _door_light(state, time):
    return {"do": "fx", "kind": "lights", "state": state, "time": time}


def drip(volume):
    """地下室的滴水聲：開始滴，或換成離門更近的音量。"""
    return {"do": "fx", "kind": "drip", "sound": "basement_drip", "near": "door_drip", "volume": volume, "time": 0}


DRIP_KITCHEN, DRIP_SHOP, DRIP_AT_DOOR = -5.0, -1.0, 4.0   # 廚房裡隱約聽到、走回店面、站在門邊
HEAR_TO_SHOP = {"near": DRIP_SHOP, "far": DRIP_KITCHEN, "reach": 420}     # 玩家自己走的時候照離門多近換音量
HEAR_IN_SHOP = {"x": BASEMENT_DRIP["to"][0], "near": DRIP_AT_DOOR, "far": DRIP_SHOP, "reach": RIN_ENTERS_X - BASEMENT_DRIP["to"][0]}


_COUNTER_SLOT = {COUNTER: {"id": "shop_counter", "actor_slot": 1}, "pawnshop_front__locked_ledger_box": {"actor_slot": 1}}
_ON_COUNTER = {
    "ch1_pawnshop_shop": _COUNTER_SLOT,
    "ch1_dawn_shop": {**_COUNTER_SLOT, IRON_DOOR: {
        "id": "basement_door", "level_prop": IRON_DOOR, "path": SP + "basement_door/basement_door__locked_iron_door_unlit.png", "glow": False, "actor_slot": 3,
        "states": {"unchained": {"path": SP + "basement_door/basement_door__unchained_iron_door.png"},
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


def _k_holds(step, at):
    """老K的手沒有握拳圖：指定圖上哪一點碰到東西，不然東西會掛在手腕上。"""
    return {**step, "contact": at}


def _release(ident, hand="front", time=0.35):
    return {"do": "reach", "id": ident, "hand": hand, "release": True, "time": time, "wait": True}


# 凜拿本子：遠側的手在胸前拿著本子，近側的手在本子上寫（面向左；位置相對於她站的地方）。
NOTEBOOK_AT_CHEST = (-18.0, -74.0)   # 離身體近一點手肘就會翹到背後
PEN_STROKES = ((-19.8, -78.7), (-21.5, -77.2))
IN_POCKET = (5.0, 6.0)


def _by_rin(x, point):
    return (round(x + point[0], 2), round(SHOP_FLOOR + point[1], 2))


def take_out_notebook(x):
    at = _by_rin(x, NOTEBOOK_AT_CHEST)
    pocket = (at[0] + IN_POCKET[0], at[1] + IN_POCKET[1])
    s = RIN_NOTEBOOK["scale"]
    pos = [round(pocket[0] - RIN_NOTEBOOK_GRIP[0] * s, 2), round(pocket[1] - RIN_NOTEBOOK_GRIP[1] * s, 2)]
    return [
        {"do": "prop_move", "id": "rin_notebook", "to": pos, "time": 0},
        _reach("rin", RIN_NOTEBOOK_GRIP, hand="back", prop="rin_notebook", time=0.35) | {"grip": True},  # 手伸進外套內袋，握住本子才拿出來
        {"do": "prop_hold", "id": "rin_notebook", "actor": "rin", "hand": "back", "point": RIN_NOTEBOOK_GRIP, "follow_rotation": False},
        {"do": "prop_visible", "id": "rin_notebook", "visible": True},
        _reach("rin", at, hand="back", time=0.35),
        {"do": "prop", "id": "rin_notebook", "state": "open"},
    ]


def put_notebook_away(x):
    """闔上本子，收回外套內袋。"""
    at = _by_rin(x, NOTEBOOK_AT_CHEST)
    return [
        {"do": "prop", "id": "rin_notebook", "state": "default"},
        {"do": "sfx", "id": "pickup", "volume": -24},
        {"do": "wait", "time": 0.25},
        _reach("rin", (at[0] + IN_POCKET[0], at[1] + IN_POCKET[1]), hand="back", time=0.4),
        {"do": "prop_visible", "id": "rin_notebook", "visible": False},
        {"do": "prop_release", "id": "rin_notebook"},
        _release("rin", hand="back", time=0.35),
    ]


def write_in_notebook(x, strokes=PEN_STROKES):
    """寫幾筆就把手放下來：手停在本子上會把它整本擋住（ST-94）。"""
    return [*(_reach("rin", _by_rin(x, point), time=0.24) for point in strokes), dict(_release("rin", time=0.3), wait=False)]


def _holding_notebook(at):
    """一亮起來本子就翻開拿在手上；at 是手在舞台上的位置。"""
    s = RIN_NOTEBOOK["scale"]
    return [
        {"do": "prop_move", "id": "rin_notebook", "to": [round(at[0] - RIN_NOTEBOOK_GRIP[0] * s, 2), round(at[1] - RIN_NOTEBOOK_GRIP[1] * s, 2)], "time": 0},
        _reach("rin", RIN_NOTEBOOK_GRIP, hand="back", prop="rin_notebook", time=0) | {"grip": True},
        {"do": "prop_hold", "id": "rin_notebook", "actor": "rin", "hand": "back", "point": RIN_NOTEBOOK_GRIP, "follow_rotation": False},
        {"do": "prop", "id": "rin_notebook", "state": "open"},
        {"do": "prop_visible", "id": "rin_notebook", "visible": True},
    ]


def _tell_savings(say, wait, fade, back):
    """「存了兩萬七千四」切到本子那一頁，停一下再切回來（ST-94）。back 把人重新擺好；擺好才亮，不會看到手跳一下。"""
    return [
        {"do": "scene", "id": "rin_notebook_insert", "fade": 0},
        wait(0.4),
        say("rin", "要四十八萬，我已經存了兩萬七千四。"),
        wait(0.5),
        fade(1.0, 0.0),
        *back,
        fade(0.0, 0.2),
        say("rin", "那裡下午有太陽，你衣服才會乾。"),
    ]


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


K_NEAR_X, RIN_NEAR_X = 256, 311        # 隔著櫃台右端，伸手遞得到東西
HANDOVER = (281.0, 208.0)              # 兩個人的手在櫃台右端上方碰到的地方
K_READS = (17.0, -76.0)                # 老K把紙收回自己胸前、桌燈上面，手肘彎著（相對他站的地方）
K_READ_WRIST = -0.3                       # 看的時候手腕往上翹，紙面朝著臉
K_POCKET = (5.0, -54.0)                 # 大衣側邊的口袋：手往下放，手肘不會翹到背後
# 換電池：凜坐在櫃台後面的凳子上，老K站在旁邊修她的鞋子。櫃台擋住她沒穿鞋的腳。
SHOT_BENCH = standing_shot(SHOP_FLOOR, 232, 1.5)
RIN_SEAT_X, K_FIX_X, SEAT_SAG = 252.0, 190.0, 0.316
BOOT_AT, BOLT_AT = (24.0, -84.0), (19.5, -72.0)   # 拿鞋筒的手、轉鞋底的手（相對老K站的地方）


def _show(prop, visible=True):
    return {"do": "prop_visible", "id": prop, "visible": visible}


def _by(x, point):
    return (round(x + point[0], 1), round(SHOP_FLOOR + point[1], 1))


def _bring_out(who, prop, grip, at, time=0.35, hand="front"):
    """東西從 at 這個位置拿到手上（口袋裡掏出來，或一開場就已經拿著：time=0）。"""
    s = OPENING_PROPS[prop]["scale"]
    pinched = prop in PAPERS and hand == "back"
    fist = PINCH if pinched else {"grip": True} if who == "rin" else {}   # 凜的手張開和握住是兩張圖；老K只有一張，手指本來就彎著
    return [
        {"do": "prop_move", "id": prop, "to": [round(at[0] - grip[0] * s, 2), round(at[1] - grip[1] * s, 2)], "time": 0},
        _reach(who, at, hand=hand, time=time) | fist,
        _reach(who, grip, hand=hand, prop=prop, time=time / 2) | fist,
        {"do": "prop_hold", "id": prop, "actor": who, "hand": hand, "point": grip, "follow_rotation": False} | ({"over_hand": True} if pinched else {}),
        _show(prop),
    ]


def _put_away(who, prop, at, hand="front"):
    into = [_reach(who, at, hand=hand, time=0.45)]
    if who == "k":   # 手腕轉向下，紙跟著轉，塞進口袋
        into = [into[0] | {"angle": 1.2}]
    return [*into, _show(prop, False), {"do": "prop_release", "id": prop}, _release(who, hand=hand, time=0.3)]


def _take_from_rin(prop, grip, short):
    """short：先停在紙邊，離捏點多遠（紙圖的像素）。手指伸著靠過來，碰到紙邊再往裡一送就換他拿，不會在紙後面停住。"""
    return [
        _reach("k", [grip[0] - short, grip[1]], prop=prop, time=0.5) | PINCH | {"open_early": True},
        _reach("k", grip, prop=prop, time=0.1) | PINCH | {"open_early": True},
        {"do": "prop_release", "id": prop},
        {"do": "prop_hold", "id": prop, "actor": "k", "hand": "front", "point": grip, "follow_rotation": True, "over_hand": True},   # 捏住以後手腕一轉紙就跟著轉
        dict(_release("rin", hand="back", time=0.3), wait=False),
    ]


def opening_counter(say, wait):
    """開場後第一次回店（NE-637）：凜把收據遞過櫃台；老K拿到燈下看，聽到不是她的才放下來，收進口袋；接著她拿出湯票。"""
    return [
        _stage(1.0, {}, SHOT_DOOR),
        _actor("k", "old_k", K_COUNTER_X, 1, 0, speaker="old_k", loop="wipe_hands"),
        _actor("rin", "rin", 770, -1, 2, speaker="rin", pose="idle", soles_lit=False, hands_still=True),
        {"do": "sfx", "id": "door_wood_close", "volume": -10},
        {"do": "gesture", "id": "rin", "name": "hair_sweep"},  # 進門甩雨
        wait(0.6),
        say("old_k", "把門關上，鞋子擦一擦。巢蛋當舖不收雨水喔。"),
        {"do": "face", "id": "rin", "dir": 1},  # 回頭看門
        say("rin", "你那個門扣又鬆了。"),
        {"do": "face", "id": "rin", "dir": -1},
        _cam(SHOT_COUNTER, 3.4),
        _move("rin", RIN_NEAR_X, 3.4),
        *_bring_out("rin", "opening_receipt", RIN_RECEIPT_GRIP, _by_rin(RIN_NEAR_X, INNER_POCKET), hand="back"),
        _reach("rin", _by_rin(RIN_NEAR_X, PAPER_UP), hand="back", time=0.4),
        {"do": "pose", "id": "k", "pose": "idle", "loop": ""},
        _move("k", K_NEAR_X, 0.8),
        {"do": "face", "id": "k", "dir": 1},
        _reach("rin", HANDOVER, hand="back", time=0.4),   # 他走到面前才遞過去
        *_take_from_rin("opening_receipt", K_RECEIPT_GRIP, 17.0),
        {"do": "pose", "id": "k", "pose": "read", "pose_reason": "低頭看收據，上身靠近桌燈。", "pose_support": "雙腳踩著店裡的地板。"},
        _reach("k", _by(K_NEAR_X, K_READS), time=0.55) | {"angle": K_READ_WRIST},   # 收回胸前、湊到燈邊看：他怕是她的
        wait(0.9),
        say("old_k", "這張收據是誰的？"),
        say("rin", "麵攤那邊撿的。有個送件的摔死了，剛剛才回來，已經在吃麵了。"),
        {"do": "pose", "id": "k", "pose": "idle"},   # 看完了，抬頭
        _reach("k", _by(K_NEAR_X, (K_READS[0] - 2.0, K_READS[1] + 8.0)), time=0.5),
        wait(0.4),
        say("old_k", "喔。我看到收據，還以為是妳的。"),
        say("rin", "付款人那格是空的，機器沒墨水了吧。你要的話拿去，背面還可以寫字。"),
        say("old_k", "好啊，那我拿來記帳。"),
        *_put_away("k", "opening_receipt", _by(K_NEAR_X, K_POCKET)),   # 收進自己口袋，不讓她再看
        *_bring_out("rin", "opening_ticket", RIN_TICKET_GRIP, _by_rin(RIN_NEAR_X, INNER_POCKET), hand="back"),
        _reach("rin", _by_rin(RIN_NEAR_X, PAPER_UP), hand="back", time=0.4),
        say("rin", "這個也是他掉的。整箱傳單都泡爛了，只有這張湯票還能用。"),
        say("old_k", "那是發傳單那個太太的啊。傳單要發完，才能拿票去換湯喔。"),
        say("rin", "傳單都沒有了，她要發什麼？"),
    ]


def opening_answer(choice, spoken, wait):
    """選完：要還或要留的，凜把湯票收回口袋；當掉的，老K拿走。spoken 最後一句是老K記的帳。"""
    taken = [_reach("rin", HANDOVER, hand="back", time=0.4), *_take_from_rin("opening_ticket", K_TICKET_GRIP, 70.0), *_put_away("k", "opening_ticket", _by(K_NEAR_X, K_POCKET))]
    kept = _put_away("rin", "opening_ticket", _by_rin(RIN_NEAR_X, INNER_POCKET), hand="back")
    return [
        _stage(0.25, {}, SHOT_COUNTER),
        _actor("k", "old_k", K_NEAR_X, 1, 0, speaker="old_k", hands_still=True, arms_down=True),   # 他比手勢、抬手臂會碰到她手上的票
        _actor("rin", "rin", RIN_NEAR_X, -1, 2, speaker="rin", pose="idle", soles_lit=False),
        *_bring_out("rin", "opening_ticket", RIN_TICKET_GRIP, _by_rin(RIN_NEAR_X, PAPER_UP), time=0, hand="back"),
        *spoken[:-1],
        *(taken if choice == "pawn" else kept),
        wait(0.2),
        spoken[-1],
    ]


def opening_battery(say, wait, fade):
    """換鞋底的電池（NE-637）：老K叫她坐下，把鞋子拿過去修，修好叫她站起來試。晴岸和保單的話移到晚飯桌上說（NE-683，dinner_staging.py）。"""
    sit = {"pose_reason": "坐下來等老K換鞋底的電池。", "pose_support": f"櫃台後面凳子的座面：舞台 x={STOOL_X:g}～{STOOL_X + 27.5:g}、y={STOOL_TOP:g}。"}
    turn = lambda dx, dy: _reach("k", _by(K_FIX_X, (BOLT_AT[0] + dx, BOLT_AT[1] + dy)), hand="back", time=0.24)
    return [
        _stage(0.25, {}, SHOT_COUNTER),
        _actor("k", "old_k", K_NEAR_X, 1, 0, speaker="old_k"),
        _actor("rin", "rin", RIN_NEAR_X, -1, 2, speaker="rin", pose="idle", soles_lit=False),
        wait(0.4),
        say("old_k", "妳的鞋底怎麼不亮了？"),
        say("rin", "剛剛在屋頂上跳到一半就沒電了。"),
        say("old_k", "妳坐下來，鞋子給我，我幫妳換一顆電池。"),
        fade(1.0, 0.4),
        _stage(0, {"opening_stool": {"visible": True}}, SHOT_BENCH),
        _actor("k", "old_k", K_FIX_X, 1, 0, speaker="old_k", hands_still=True),
        dict(_actor("rin", "rin", RIN_SEAT_X, -1, 0, speaker="rin", pose="sit", seat_sag=SEAT_SAG, soles_lit=False, hands_still=True, **sit),
             pos=[RIN_SEAT_X, BEHIND_COUNTER], ground=BEHIND_COUNTER),
        *_bring_out("k", "opening_boot", BOOT_GRIP, _by(K_FIX_X, BOOT_AT), time=0),
        fade(0.0, 0.5),
        turn(0, 0), turn(1.5, 1.5), turn(0, 0), turn(1.5, 1.5),
        {"do": "sfx", "id": "latch_bolt", "volume": -18},
        wait(0.4),
        turn(0, 0), turn(1.5, 1.5),
        {"do": "sfx", "id": "latch_bolt", "volume": -16},
        say("old_k", "妳站起來滑一下，我看有沒有亮。"),
        fade(1.0, 0.6),
    ]


def _umbrella_grip(pulled):
    """傘順著自己的方向被抽出 pulled 這麼遠時，手握的那一點在舞台上哪裡。"""
    from math import cos, sin
    along = (UMBRELLA_TIP[1] - SHOP_UMBRELLA_HANDLE[1]) * UMBRELLA_PX + pulled
    x, y = SHOP_LEANING_UMBRELLA["pos"]
    return [round(x + along * sin(SHOP_UMBRELLA_LEAN), 2), round(y - along * cos(SHOP_UMBRELLA_LEAN), 2)]


def umbrella_at_the_door(say, wait, fade):
    """CH1-1 帶傘了嗎：凜往門口走、經過傘桶不看；老K站在櫃台旁問；凜在門口回頭；出門後老K抽出一把傘，拿在手上看著門。"""
    return [
        _stage(1.0, {}, SHOT_LEAVING),
        _actor("k", "old_k", K_SEES_OFF_X, 1, 0, speaker="old_k", loop="wipe_hands"),
        _actor("rin", "rin", 470, 1, 2, speaker="rin", pose="idle"),
        _move("rin", 764, 2.7, wait=False),  # 邊走邊回，經過傘桶不轉頭；停在門板左邊，門板畫在人前面
        wait(0.5),
        say("old_k", "帶傘了嗎？"),
        say("rin", "下面本來就是水。"),
        say("old_k", "桶子裡的傘都是禾留下來的，妳可以拿去用不用還。"),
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
        # 最後只剩老K：他走到傘桶旁，抽出歪掉的那把，她沒帶走。
        {"do": "pose", "id": "k", "pose": "idle", "loop": ""},
        _cam(SHOT_STAND, 2.0),
        _move("k", K_STAND_X, 2.0),
        {"do": "face", "id": "k", "dir": 1},
        {"do": "pose", "id": "k", "pose": "stoop", "pose_reason": "傘柄在大腿高，彎腰握住傘桶裡歪掉的傘。", "pose_support": "雙腳踩著店裡的地板。"},
        wait(0.2),
        _k_holds(_reach("k", SHOP_UMBRELLA_HANDLE, prop="shop_leaning_umbrella", time=0.45, angle=0.45), OLD_K_PALM),
        {"do": "prop_hold", "id": "shop_leaning_umbrella", "actor": "k", "hand": "front", "point": SHOP_UMBRELLA_HANDLE, "in_place": True, "follow_rotation": False},
        wait(0.15),
        # 直起身、順著傘的方向往上抽，傘尖離開桶口才往回帶
        {"do": "pose", "id": "k", "pose": "idle", "loop": "look_down"},
        _move("k", K_STAND_X - 6, 0.9, wait=False) | {"facing": 1},
        _k_holds(_reach("k", _umbrella_grip(UMBRELLA_PULL), time=0.95, angle=0.1), OLD_K_PALM),
        {"do": "prop_release", "id": "shop_leaning_umbrella"},
        {"do": "prop_hold", "id": "shop_leaning_umbrella", "actor": "k", "hand": "front", "point": SHOP_UMBRELLA_HANDLE, "follow_rotation": False},
        # 退一小步，傘直直垂在身前，低頭看著它
        _move("k", K_STAND_X - 18, 0.7, wait=False) | {"facing": 1},
        {"do": "prop_move", "id": "shop_leaning_umbrella", "angle": 0.0, "time": 0.8, "wait": False},
        _k_holds(_reach("k", (K_STAND_X + 5, SHOP_FLOOR - 74), time=0.8, angle=0.15), OLD_K_PALM),
        wait(0.9),
        fade(1.0, 0.6),
    ]


def basement_light(wait):
    """CH1-3 的結尾：老K從廚房走回店面，解開櫃台左邊地下室門的鍊子下樓；凜跟到店面，看著門縫的光，掏出本子。"""
    return [
        drip(DRIP_SHOP),
        _stage(0.4, {"basement_door": {"state": "default"}}, SHOT_BASEMENT, DAWN_STAGE),
        _actor("k", "old_k", -70, -1, 0, speaker="old_k"),
        _door_light("door_dark", 0),
        _move("k", -160, 1.2),
        _reach("k", (-164, 224), time=0.4, angle=1.38),  # 解開門上的鍊子
        {"do": "sfx", "id": "door_locked", "volume": -14},
        _release("k", time=0.3),
        {"do": "prop", "id": "basement_door", "state": "open"},
        {"do": "sfx", "id": "door_steel_open", "volume": -12},
        _move("k", -198, 0.8),  # 走進門洞，被門框擋住
        {"do": "remove", "id": "k"},
        {"do": "prop", "id": "basement_door", "state": "unchained"},  # 他在裡面，鍊子就垂在一邊（NE-685）
        _door_light("door_gap", 0),
        {"do": "sfx", "id": "door_steel_close", "volume": -14},
        wait(0.4),
        _actor("rin", "rin", RIN_ENTERS_X, -1, 2, speaker="rin", pose="idle"),
        {"do": "play", "game": "walk_to", "id": "rin", "to": RIN_WATCH_X, "range": [-128, RIN_ENTERS_X], "text": "在櫃台收好回執。", "prompt": "收好回執", "hear": HEAR_IN_SHOP},
        _move("rin", RIN_WATCH_X, 0.2) | {"facing": -1},   # 最多差一小步，不轉過去再轉回來（NE-704）
        {"do": "face", "id": "rin", "dir": -1},
        *_bring_out("rin", "opening_receipt", RIN_RECEIPT_GRIP, _by_rin(RIN_WATCH_X, INNER_POCKET), hand="back"),
        _reach("rin", _by_rin(RIN_WATCH_X, PAPER_UP), hand="back", time=0.4),
        _reach("rin", RIN_RECEIPT_GRIP, prop="opening_receipt", time=0.35) | {"grip": True},   # 換到近側的手，另一隻手才能去掏本子
        {"do": "prop_release", "id": "opening_receipt"},
        {"do": "prop_hold", "id": "opening_receipt", "actor": "rin", "hand": "front", "point": RIN_RECEIPT_GRIP, "follow_rotation": False},
        *take_out_notebook(RIN_WATCH_X),
        *_put_away("rin", "opening_receipt", _by_rin(RIN_WATCH_X, PEN_STROKES[0])),   # 夾進本子裡
    ]


def notebook_insert(fade):
    """本子的特寫：看著 27,400，拿筆寫下 800，停一下，劃掉，旁邊寫「明早」（畫好的動畫 data/films/notebook.json）。"""
    return [fade(1.0, 0.35), {"do": "film", "id": "notebook"}]


def basement_last_look(wait, fade):
    """回到店面：凜闔上本子收好，轉身要走，水聲停了（NE-685）。她回頭看門，門縫的光照到地上，停三四秒才暗下來。"""
    at = _by_rin(RIN_WATCH_X, NOTEBOOK_AT_CHEST)
    return [
        fade(1.0, 0.2),
        _stage(0, {"basement_door": {"state": "unchained"}}, standing_shot(SHOP_FLOOR, -70, 1.45), DAWN_STAGE),
        _door_light("door_gap", 0),
        _actor("rin", "rin", RIN_WATCH_X, -1, 2, speaker="rin", pose="idle"),
        *_holding_notebook(at),
        fade(0.0, 0.35),
        wait(0.6),
        *put_notebook_away(RIN_WATCH_X),
        wait(0.5),
        _move("rin", RIN_LEAVES_X, 1.1, wait=False),
        wait(0.6),
        # 低鏡頭：最後一滴落下，波紋散完，水面就沒有再動
        _cam(SHOT_PUDDLE, 0),
        {"do": "fx", "kind": "drip", "on": False, "time": 0},
        drip(DRIP_AT_DOOR),
        wait(0.3),
        {"do": "fx", "kind": "drip", "on": False, "time": 0},
        wait(2.9),
        _cam(SHOT_LAST, 0),
        wait(0.5),
        {"do": "face", "id": "rin", "dir": -1},
        _door_light("door_spill", 1.6),
        wait(1.6 + 3.4),
        _door_light("door_dark", 1.5),
        wait(0.7),
        fade(1.0, 1.4),
    ]
