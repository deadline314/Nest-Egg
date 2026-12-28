"""5.07 洪水那一夜（ST-83；原 ST-44 的現地回放）：看完錨椅登記，把椅子旁邊的記憶片放進讀片機。

一整場過場，分三段記進度（part 的 done 旗標），離開或讀檔回來從下一段接著演：
1. 街道前半：老K揹著凜離開關門的復原館，玩家自己走；浪來時抓牆邊的繩子。走到一半停下來把她往上托。
2. 街道後半：水到腰，停電，只剩當舖門口的燈。
3. 錨椅：終端機要本人確認，她答不了，他替她按。接回現在的地下室，椅子是空的，凜站在讀片機旁。
第一次要看完（中途離開不算，進度留著），完整看過以後可以整段跳過；圖鑑可以回看。

街道就是關卡的港區街道，用洪水夜與停電兩種光各照一張；地下室就是檔案間。水、浪、時間和操作在
game/cutscene/play/flood_carry.gd。沒有獨立的失敗：時間走完會從那一段的開頭再來。
"""
from __future__ import annotations

import ch3_kitchen as kitchen
from build_ch1_story import actor, cam, face, fade, letterbox, move, sfx, stage, title, wait
from ch1_closure import Binding, any_of, flag, negate, say, set_flag
from ch2_stages import Stage
from ch5_agreement_layout import CONFIRMED, FLOOD_KNOWN as KNOWN
from level_set import LevelSet
from stage_model import prop_layer

SCENE = "ch5_t_flood_memory"
CHIP = "flood_chip"
SEEN = "ch5_flood_memory_seen"
HALF = "ch5_flood_street_half"
STREET_DONE = "ch5_flood_street_done"
# 已經跟老K談過的舊存檔不用回頭看（衍生旗標，讀檔時重算）
DERIVED = {KNOWN: any_of(flag(SEEN), flag("ch5_backup_trade_explained"))}
DEFAULTS = {HALF: False, STREET_DONE: False}

# --- 街道 -------------------------------------------------------------------------------------------
STREET_ID = "ch5_flood_street"
S = 2.2
K = round(S * 3.6 / 3.4, 3)        # 老K比凜高一點（和當舖同一個比例）
FLOOR = 300.0
GROUND = 320                       # 關卡的地面線（像素）
STREET_SET = LevelSet("ch5_flood_street", floor=FLOOR, scale=S, anchor="harbor_street__restore_queue_sign", anchor_x=772 * S)
DARK_SET = LevelSet("ch5_flood_blackout", floor=FLOOR, scale=S, anchor="harbor_street__restore_queue_sign", anchor_x=772 * S)
FLASH_SET = LevelSet("ch5_flood_lightning", floor=FLOOR, scale=S, anchor="harbor_street__restore_queue_sign", anchor_x=772 * S)
PLATE_TOP = round(FLOOR - (GROUND - STREET_SET.plate["rect"][1]) * S, 1)
ROPES = (628, 383)                 # 救生繩的中心，一條長 195 個關卡像素
SURGES = ((640,), (440, 325))      # 前半、後半走到哪裡會來浪
CAMERA_Y = 249.0                   # 腳底落在對話框上面一點，水身占畫面下面四成


def _at(level_x: float) -> float:
    return round(level_x * S, 1)


def _afloat(prop: str, level_x: float, up: float, ident: str | None = None, support: str = "漂在水面上") -> dict:
    """水裡的東西：底邊離地 up 個關卡像素。漂著的照水深 30（flood_carry.AFLOAT_DEPTH）擺，遊戲裡跟著水面走。"""
    layer = prop_layer("flood_street", f"flood_street__{prop}", _at(level_x), FLOOR - up * S, S)
    return {**({"id": ident} if ident else {}), **layer, "support": support}


def _street_layers() -> tuple[dict, ...]:
    lit, *props = STREET_SET.layers(PLATE_TOP, walls=True)   # 當舖的招牌在牆上；店裡有發電機，停電也亮著
    dark = DARK_SET.layers(PLATE_TOP)[0]
    props = [prop for prop in props if "steam_manhole" not in prop["path"]]
    return (
        {"kind": "gradient", "top": "#05080d", "bottom": "#05080d", "parallax": 0.0},
        dark, {"id": "street_lit", **lit},
        # 閃電照亮的同一條街（窗和路燈照樣沒電）；平常留一點點，看得出對岸還在
        {"id": "lightning", **FLASH_SET.layers(PLATE_TOP)[0], "alpha": 0.0},
        *props,
        _afloat("half_sunk_sign", 660, 0, support="立在地上，下半截泡在水裡"),
        _afloat("drowned_van", 392, 14, "van"),
        # 浪來的地方都要有繩子可抓（SURGES 落在繩子兩端之間），高度對齊 flood_carry.ROPE_Y
        *(_afloat("rescue_rope_line", x - 97, 20, support="拉在兩面牆之間的救生繩") for x in ROPES),
        _afloat("floating_umbrellas", 330, 21, "umbrellas"),
        _afloat("floating_door", 148, 18, "door"),
        # 當舖門口的燈：平常淹在街燈裡，停電以後只剩它
        {"id": "shop_light", "kind": "glow", "pos": [_at(92), round(FLOOR - 40 * S, 1)], "radius": 230, "color": "#ffd0a0",
         "intensity": 0.5, "additive": True, "alpha": 0.3, "pulse": 0.35, "pulse_depth": 0.08},
        {"id": "rain", "kind": "rain", "depth": "front", "opacity": 0.42, "rain": 0.95, "wind": 0.35, "gust": 0.7},
    )


def _light(ambient: str, street: float, lightning: float, lit: bool) -> dict:
    return {"ambient": ambient, "lights": [1.0] * 4 if lit else [0.0, 0.0, 0.0, 1.6], "layers": {"street_lit": street, "lightning": lightning}}


STREET = Stage(
    STREET_ID, floor=FLOOR, scale=S, shot=(_at(752) - 70, CAMERA_Y, 1.0), layers=_street_layers(),
    light_states=(("dark", _light("#5a6680", 0.0, 0.1, lit=False)), ("glimmer", _light("#6e7d9c", 0.0, 0.42, lit=False)),
                  ("flash", _light("#8ea2c4", 0.0, 0.9, lit=False)), ("lit", _light("#6a7690", 1.0, 0.0, lit=True))),
)

START, HALFWAY, DOOR = _at(752), _at(500), _at(94)


def _walk_stage(x: float, first: bool) -> tuple:
    return (
        fade(1.0, 0.0),
        stage(STREET_ID, round(x - 70, 1), CAMERA_Y, zoom=1.0, fade_in=0.0),
        dict(actor("old_k", "old_k", x, FLOOR, facing=-1, scale=K), hands_still=True, breath="tense"),
        letterbox(),
        *((title("七年前", "港區街道", t=2.2, color="#dfe8f0"),) if first else ()),
    )   # 亮起來和暗下去由 flood_carry 做：水、人都擺好了才看得到


def _line(text: str, at: float) -> dict:
    return {**say("old_k", text), "at": round(at, 1)}


FIRST_HALF = {"do": "part", "done": HALF, "steps": [
    *_walk_stage(START, True),
    {"do": "play", "game": "flood_carry", "id": "old_k", "to": HALFWAY, "depth": [9, 20], "clock": 240,
     "surges": [_at(x) for x in SURGES[0]], "text": "揹凜回當舖。", "title": "復原時限", "prompt": "抓住繩子", "sub": "把她往上托",
     "steps": [_line("凜，妳有聽到嗎？", START - 20),
               _line("復原館沒有人了，還好我店裡有一台。", _at(705)),
               _line("水退了我再回去找妳爸媽。妳先跟我回店裡。", _at(585))]},
]}
SECOND_HALF = {"do": "part", "done": STREET_DONE, "steps": [
    *_walk_stage(HALFWAY - 30, False),
    {"do": "play", "game": "flood_carry", "id": "old_k", "to": DOOR, "depth": [20, 30], "clock": 150,
     "surges": [_at(x) for x in SURGES[1]], "dark_at": _at(366), "text": "揹凜回當舖。", "title": "復原時限", "prompt": "抓住繩子",
     "steps": [_line("妳抓好喔。沒關係，我抓著就好。", HALFWAY - 50),
               _line("電停了。店裡有發電機，不用怕。", _at(352)),
               _line("妳的作業本還在我店裡，明天要交的吧？", _at(262)),
               _line("到了。今天不用脫鞋。", _at(150))]},
    sfx("door_wood_close", -8), wait(0.9),
]}

# --- 錨椅 -------------------------------------------------------------------------------------------
CHAIR_ID = "ch5_flood_chair"
C = 2.6
CK = round(C * 3.6 / 3.4, 3)
CFLOOR = 320.0
CHAIR_X = 330.0
CHAIR_SET = LevelSet("ch5_basement_reader", floor=CFLOOR, scale=C, anchor="basement__anchor_chair", anchor_x=CHAIR_X)
READER_X = CHAIR_SET.at("basement__chip_reader", 57)
CPLATE_TOP = round(CFLOOR - (GROUND - CHAIR_SET.plate["rect"][1]) * C, 1)
BULB = [CHAIR_X + 20.0, 31.0]
CHILD = "res://art/environment/stages/flood_memory_child.png"
ARMREST = "res://art/environment/stages/ch5_anchor_armrest.png"     # 近側扶手，擋在她前面（tools/story/ch5_anchor_armrest.py）
CHILD_SIZE = (18.0, 18.0 * 882 / 480)              # 坐著的小孩（關卡像素）；衣襬剛好落在座墊上
CHILD_AT = [round(CHAIR_X + 9.5 * C, 1), round(CFLOOR - (CHILD_SIZE[1] + 7.0) * C, 1)]
BUTTON = [round(CHAIR_X + 24.2 * C, 1), round(CFLOOR - 21.5 * C, 1)]   # 扶手前端亮著的確認鍵，手從上面按
K_X = CHAIR_X + 104.0
K_PALM = [64, 39]
KNEEL_X = CHAIR_X + 96.0             # 跪在椅子的另一側（椅子、她、扶手都在他前面），手從扶手上面按下去

CHAIR = Stage(
    CHAIR_ID, floor=CFLOOR, scale=C, shot=(410, 282, 1.15),
    layers=(
        {"kind": "gradient", "top": "#000000", "bottom": "#000000", "parallax": 0.0},
        *({**layer, "depth": "front"} if "anchor_chair" in layer["path"] else layer for layer in CHAIR_SET.layers(CPLATE_TOP)),
        {"id": "child", "kind": "sprite", "depth": "front", "path": CHILD, "pos": CHILD_AT, "scale": round(CHILD_SIZE[0] * C / 480, 4),
         "source_width": 480, "filter": "linear", "modulate": "#b4b0ac", "support": "坐在錨椅的座墊上"},
        {"id": "armrest", "kind": "sprite", "depth": "front", "path": ARMREST, "pos": [CHAIR_X, round(CFLOOR - 39.0 * C, 1)],
         "scale": round(31.3 * C / 250, 4), "source_width": 250, "filter": "linear", "support": "錨椅的扶手"},
        {"kind": "glow", "pos": BULB, "radius": 130, "color": "#ffd59a", "intensity": 0.6, "additive": True,
         "alpha": 0.22, "pulse": 0.04, "pulse_depth": 0.1},
    ),
    furniture=({"id": "anchor_chair", "kind": "high_back_chair",
                "rect": [CHAIR_X, round(CFLOOR - 39.0 * C, 1), round(31.3 * C, 1), round(39.0 * C, 1)]},),
)
SHOT_CHAIR = dict(x=410, y=282, zoom=1.15)
SHOT_EMPTY = dict(x=410, y=282, zoom=1.15)
RIN_X = round(READER_X - 26.0, 1)
SHOT_RIN = dict(x=min(RIN_X + 40, 1330 - 278), y=282, zoom=1.15)


def _chair_scene() -> tuple:
    return (
        fade(1.0, 0.0),
        stage(CHAIR_ID, SHOT_CHAIR["x"], SHOT_CHAIR["y"], zoom=SHOT_CHAIR["zoom"], fade_in=0.0),
        dict(actor("old_k", "old_k", K_X, CFLOOR, facing=-1, scale=CK), hands_still=True, breath="winded"),
        letterbox(), sfx("amb_generator", -8), fade(0.0, 1.4), wait(1.0),
        say("factory_terminal", "凜的記憶已讀取完成，可以復原。"),
        wait(0.5),
        say("factory_terminal", "復原會用掉錨人的記憶，使用過之後不會歸還。請本人確認。"),
        wait(2.6),
        say("old_k", "妳現在答不了。我來按吧。"),
        move("old_k", KNEEL_X, CFLOOR, t=0.5, then="kneel", pose_reason="確認鍵在錨椅的扶手前端，跪下來才按得到，也才和坐著的她一樣高。", pose_support="一邊膝蓋跪在地下室的地上，另一腳踩穩。"),
        wait(1.0),
        {"do": "press", "text": "確認復原"},
        dict(do="reach", id="old_k", hand="front", to=BUTTON, time=0.6, wait=True, angle=2.5, contact=K_PALM),
        sfx("switch", -4), wait(0.5),
        sfx("power_up", -4), fade(1.0, 1.6), wait(0.6),
        # 三天後的廚房：從她的位置看出去，只有他和桌上那份蓋著的飯
        *kitchen.covered_meal(), letterbox(), sfx("ch2_roof_cup", 0), fade(0.0, 1.0), wait(0.5),
        say("old_k", "妳醒啦？妳睡了三天。先吃飯，菜要涼了。"),
        wait(0.6), fade(1.0, 0.8),
        # 現在：同一個角度，椅子空了
        stage(CHAIR_ID, SHOT_EMPTY["x"], SHOT_EMPTY["y"], zoom=SHOT_EMPTY["zoom"], fade_in=0.0),
        {"do": "prop_visible", "id": "child", "visible": False},
        dict(actor("rin", "rin", RIN_X, CFLOOR, facing=1, scale=C), hands_still=True),
        letterbox(), fade(0.0, 1.4), wait(1.2),
        cam(**SHOT_RIN, t=3.4, wait_for=True), wait(0.6),
        say("rin", "我那天就死了。"),
        wait(1.2), face("rin", -1), wait(0.5),
        say("rin", "我問他我爸媽在哪裡，他叫我先吃飯。"),
        wait(0.4),
        say("rin", "後來我也沒再問。"),
        wait(0.9), sfx("step_wood", -14), wait(0.5), sfx("step_wood", -12), wait(0.5), sfx("step_wood", -10), wait(0.6),
        say("rin", "他下來了。"),
        wait(0.5), fade(1.0, 1.0),
    )


def install(source, dispatch, chapter):
    source.bindings[CHIP] = Binding("object", chapter, f"res://data/npcs/ch5_{CHIP}.tres")
    dispatch[CHIP] = ["ch5_t_flood_chair_first", "ch5_t_flood_revisit", SCENE]
    source.add("ch5_t_flood_chair_first", "5.07", (("rin", "是讀片機。我先看那張椅子好了。"),),
               when=negate(flag(CONFIRMED)), mode="animated")
    source.add("ch5_t_flood_revisit", "5.07", (("rin", "看一次就夠了。"),), when=flag(SEEN), mode="animated")
    source.add(SCENE, "5.07", steps=(FIRST_HALF, SECOND_HALF, *_chair_scene()), when=flag(CONFIRMED), mode="animated",
               title="洪水那一夜", silence_music=True, completion=(set_flag(SEEN),), cancel_on_skip=True, skip_once_seen=True)
