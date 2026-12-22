"""第一章回家「水燒乾了」在廚房的那一段（ch1_c14_home；NE-575 改演在關卡的廚房，舞台底稿在 kitchen_level.py）。

老K站在爐子前發呆，壺早就燒乾了；凜從左邊通店面的門洞進來，繞到爐子右邊蹲下，把爐門底下的風門推上，火熄了。
老K把手伸過爐子給她看，她從下面托住。
老K提著壺去左邊的水缸。關卡的水缸蓋著木蓋、在畫面外面，裝水的動作看不到：鏡頭留在凜的臉上，只聽得到水聲。
他提著裝好的壺回來，放在餐桌的左端，站在桌邊；之後從左邊出去下樓（接 shop_staging.basement_light）。
站位取 tools/s13_contact_probe 量出的「手搆得到」範圍。
"""
from __future__ import annotations

from kitchen_level import FLOOR, KETTLE_GRIP, KETTLE_SCALE, SCALE, STOVE_PX, TABLE_SLOT, TABLE_TOP, Kitchen, kitchen_stage
from stage_model import standing_shot

STAGE_ID = "ch1_pawnshop_kitchen"
KITCHEN = Kitchen("ch1_dawn_kitchen")
KETTLE_REST = [240.0, TABLE_TOP]                 # 餐桌左端
DAMPER = [round(KITCHEN.stove_x + 70 * STOVE_PX, 2), round(FLOOR - (228 - 140) * STOVE_PX, 2)]   # 爐門右緣的把手

SHOT = standing_shot(FLOOR, 400, 1.4)         # 爐子、餐桌右端
SHOT_RIN = standing_shot(FLOOR, 474, 1.55)    # 水聲這一段：凜和熄了火的爐子
SHOT_TABLE = standing_shot(FLOOR, 292, 1.4)   # 餐桌左端的老K到爐子旁的凜
K_STOVE_X, K_ASIDE_X, K_TAKE_X = 432, 392, 446
RIN_ENTER_X, RIN_CALL_X, RIN_STOVE_X, RIN_TALK_X = 130, 348, 485, 512
K_OUT_X, K_TABLE_X = 40, 206
RIN_LISTEN_X = 404
HAND_K_X, HAND_AT = 438, [463.0, 223.0]        # 看手：老K走回爐子左邊，兩人的手在爐子和水壺上方會合
CARRY = (13, -62)               # 提著壺走：手垂在身前、手肘微彎；轉身時換到另一側
RIN_PALM, K_PALM = [73, 40], [64, 39]
DOWN = 1.3

STAGE = kitchen_stage(STAGE_ID, (*KITCHEN.layers(chairs=()), *KITCHEN.kettle()), dict(x=SHOT[0], y=SHOT[1], zoom=SHOT[2]))


def _grip(foot) -> list[float]:
    """壺放在 foot 時，提把被握住的那一點在舞台上的位置。"""
    return [round(foot[0] + (KETTLE_GRIP[0] - 628) * KETTLE_SCALE, 2), round(foot[1] + (KETTLE_GRIP[1] - 879) * KETTLE_SCALE, 2)]


def _reach(who, to, *, time=.35, angle=DOWN, **space) -> dict:
    return dict(do="reach", id=who, hand="front", time=time, contact=RIN_PALM if who == "rin" else K_PALM, angle=angle, to=list(to), **space)


def _release(who) -> dict:
    return dict(do="reach", id=who, hand="front", release=True, time=.25)


def _move(who, x, time, wait=True) -> dict:
    return dict(do="move", id=who, to=[x, FLOOR], time=time, wait=wait, then="idle")


def _face(who, way) -> dict:
    return dict(do="face", id=who, dir=way)


def _pose(who, pose, reason="", support="") -> dict:
    return dict(do="pose", id=who, pose=pose) | (dict(pose_reason=reason, pose_support=support) if reason else {})


def _camera(shot, time) -> dict:
    return dict(do="camera", pos=[shot[0], shot[1]], zoom=shot[2], time=time, wait=False)


def _pause(seconds) -> dict:
    return dict(do="wait", time=seconds)


def arrive() -> list[dict]:
    """爐子上的壺燒乾了，老K看著它沒有動；凜進門走過餐桌前面。她比壺前面一層：待會蹲在爐子前，壺不能蓋到她。"""
    return [
        dict(do="scene", id=STAGE_ID, pos=[SHOT[0], SHOT[1]], zoom=SHOT[2], fade=1.0),
        dict(do="actor", id="k", kind="old_k", speaker="old_k", pos=[K_STOVE_X, FLOOR], facing=1, scale=SCALE, pose="idle", layer=0),
        dict(do="actor", id="rin", kind="rin", pos=[RIN_ENTER_X, FLOOR], facing=1, scale=SCALE, pose="idle", layer=TABLE_SLOT + 1),
        _pause(1.0),
        _move("rin", RIN_CALL_X, 2.4),
    ]


def close_stove() -> list[dict]:
    """她從他身前走到爐子右邊，蹲下把風門推上；他往後讓開。"""
    return [
        _move("k", K_ASIDE_X, .9, wait=False),
        _move("rin", RIN_STOVE_X, 1.7),
        _face("k", 1), _face("rin", -1),
        _pose("rin", "squat", "爐門在小腿高，蹲下來才搆得到風門。", "雙腳踩著廚房地板。"), _pause(.8),
        _reach("rin", DAMPER),
        dict(do="sfx", id="switch", volume=-10),
        dict(do="prop_visible", id="stove_fire", visible=False),
        _pause(.35),
        _release("rin"), _pose("rin", "idle"),
    ]


def show_hand() -> list[dict]:
    """「你手給我看」：老K走回爐子前把手伸過來，凜從下面托住（NE-585）。"""
    return [
        _move("k", HAND_K_X, .9),
        _reach("k", [HAND_AT[0] - 1, HAND_AT[1] - 1.5], angle=.24, time=.6),
        _reach("rin", HAND_AT, angle=2.6, time=.45),
        _pause(.5),
    ]


def take_hand_back() -> list[dict]:
    return [_release("rin") | dict(wait=False), _release("k") | dict(time=.45)]


def fill_kettle() -> list[dict]:
    """老K提走空壺、去水缸裝水（畫面外），回來放在餐桌上。"""
    on_stove, on_table = _grip(KITCHEN.kettle_on_stove), _grip(KETTLE_REST)
    return [
        _move("rin", RIN_TALK_X, .4), _face("rin", -1),   # 往後讓開一步
        _move("k", K_TAKE_X, .4), _face("k", 1),
        _pose("k", "stoop", "爐面在膝蓋上面一點，彎腰提壺。", "雙腳踩著廚房地板。"), _pause(.5),
        _reach("k", KETTLE_GRIP, space="prop", prop="kettle"),
        dict(do="prop_hold", id="kettle", actor="k", hand="front", point=KETTLE_GRIP),
        _reach("k", [on_stove[0], on_stove[1] - 9], time=.3, space="stage"),
        _pose("k", "idle"), _reach("k", CARRY, time=.45, space="actor"),
        _face("k", -1), _reach("k", [-CARRY[0], CARRY[1]], time=.2, space="actor"),
        _move("k", K_OUT_X, 4.4, wait=False),
        _pause(1.6), _camera(SHOT_RIN, 2.4), _pause(2.8),
        dict(do="sfx", id="ch2_sink_rinse", volume=-16),
        _pause(2.6),
        # 他提著壺回來；她走近餐桌
        _camera(SHOT_TABLE, 1.8),
        _face("k", 1), _reach("k", CARRY, time=.1, space="actor"),
        _move("rin", RIN_LISTEN_X, 1.4, wait=False),
        _move("k", K_TABLE_X, 2.0), _face("rin", -1),
        _reach("k", [on_table[0], on_table[1] - 6], time=.4, space="stage"),
        _pose("k", "stoop", "彎腰把壺放在餐桌上。", "雙腳踩著廚房地板。"), _reach("k", on_table, time=.35, space="stage"),
        dict(do="prop_release", id="kettle"), dict(do="prop_move", id="kettle", to=KETTLE_REST, time=0),
        _reach("k", [on_table[0], on_table[1] - 6], time=.2, space="stage"),
        _pose("k", "idle"), _release("k"),
        _pause(3.0),
    ]


def leave_for_basement() -> list[dict]:
    """老K從左邊的門洞回店面；凜看著他走。"""
    return [_face("k", -1), _move("k", K_OUT_X - 20, 2.2), dict(do="remove", id="k"), _pause(1.2)]
