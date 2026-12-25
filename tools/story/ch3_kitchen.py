"""第三章早飯（C00）與晚飯（C22）在當舖廚房餐桌的演出（NE-502；NE-575 改演在關卡的廚房）。

劇本（design/13-story-v2/SCRIPT_CH03.md）：早飯「老K把飯往桌中推」「凜坐在有靠背的椅上」「老K把壺蓋轉正」；
晚飯「老K拿布擦她椅背」「揭留飯蓋」「端碗坐下」「把壺蓋放正」「兩人各有動作後，老K走到門邊再問一次」。
台詞不在這裡改，這裡只排站位、坐姿與手和道具的接觸。

廚房、餐桌和椅子的位置在 kitchen_level.py（和第三章的關卡同一組擺設、同一套燈，早飯晚飯都照關卡現在的樣子）。
凜坐左邊的椅子、面向右；老K推碗和扶壺蓋時站在桌子後面，早飯坐右邊的椅子。廚房只有左邊通店面的門洞，
所以凜從左邊進出，老K第二次問傘時走到那裡、手扶著門邊，凜背對著他坐。
站位取 tools/s13_contact_probe.tscn --queries 量出的「手搆得到」範圍；坐深用 seat_contact_scan 量。
"""
from __future__ import annotations

from math import pi

import kitchen_level as L
from build_ch1_story import actor, face, move, pose, say, stage, wait
from stage_model import standing_shot

STAGE = "ch3_pawnshop_kitchen"
KITCHEN = L.Kitchen("ch3_kitchen")
FLOOR = L.FLOOR
RIN_SEAT_X, RIN_SAG = 204, 0.528
K_SEAT_X, K_SAG = 306, 0.383
K_PUSH_X = 268            # 站在桌子後面彎腰推碗，推的起點和終點都搆得到
K_TABLE_X = 296           # 站在桌子後面、水壺旁邊
K_CHAIR_X = 172           # 椅子左邊，擦椅背
K_DOOR_X = -104           # 通店面的門洞旁邊
RIN_IN_X, RIN_DOOR_X = -20, 104
SHOT = standing_shot(FLOOR, 230, 1.5)
SHOT_DOOR = standing_shot(FLOOR, 78, 1.5)   # 再往左就拍到照片外面
SIT_REASON = "在當舖廚房的餐桌吃飯，坐在有靠背的餐椅上。"
SIT_SUPPORT = "左邊那張餐椅的椅面，背靠椅背；雙腳落在廚房地板。"
K_SIT_REASON = "早飯和凜隔著餐桌坐。"
K_SIT_SUPPORT = "右邊那張餐椅的椅面，背靠椅背；雙腳落在廚房地板。"
STOOP = dict(pose_reason="彎腰把碗推過桌子。", pose_support="兩腳踩著廚房地板。")
RIN_PALM, K_PALM = [73, 40], [64, 39]

BOWL_POS = [237.0, L.TABLE_TOP]                   # 凜面前
BOWL_FAR = [262.0, L.TABLE_TOP + 1.5]             # 推過來之前：桌子中間，菜盤前面
COVER_REST = [224.0, L.TABLE_TOP + 0.5]           # 蓋子拿下來，口朝下放在桌邊
KETTLE_POS = [288.0, L.TABLE_TOP]                 # 桌子右端
CHAIR_BACK = [186.0, 226.0]
DOOR_FRAME = [-123.0, 222.0]
CHEST = [226.0, 222.0]                            # 端碗到胸前


def _reach(who, to, *, prop=None, angle=pi / 2, time=.35, hand="front"):
    step = dict(do="reach", id=who, hand=hand, time=time, contact=RIN_PALM if who == "rin" else K_PALM, angle=angle, to=list(to))
    return step | (dict(space="prop", prop=prop) if prop else dict(space="stage"))


def _release(who, hand="front"):
    return dict(do="reach", id=who, hand=hand, release=True, time=.25)


def _at(pos, pivot, point, flipped=False):
    """碗的貼圖像素 point 在舞台上的位置（支點在 pos；flipped＝倒扣）。"""
    s = -L.BOWL_SCALE if flipped else L.BOWL_SCALE
    return [round(pos[0] + (point[0] - pivot[0]) * s, 2), round(pos[1] + (point[1] - pivot[1]) * s, 2)]


def _scene(props, cast, opening, shot=SHOT):
    x, y, zoom = shot
    first = stage(STAGE, x=x, y=y, zoom=zoom, fade_in=1.0 if opening else 0.25, feet=FLOOR)
    first["props"] = props
    return [first, *cast]


def _rin(x=RIN_SEAT_X, facing=1, seated=True):
    extra = dict(pose="sit", pose_reason=SIT_REASON, pose_support=SIT_SUPPORT) if seated else {}
    return actor("rin", "rin", x, FLOOR, facing=facing, scale=L.SCALE, speaker="rin", weapon="", seat_sag=RIN_SAG, **extra) | {"layer": 1}


def _k(x, facing, seated=False):
    extra = dict(pose="sit", pose_reason=K_SIT_REASON, pose_support=K_SIT_SUPPORT) if seated else {}
    return actor("k", "old_k", x, FLOOR, facing=facing, scale=L.SCALE, speaker="old_k", weapon="", seat_sag=K_SAG, **extra) | {"layer": 0}


def _play(items):
    """台詞（講者, 文字）與動作步驟依序排；連續三句台詞之間補一個短停頓（過場檢查的限制）。"""
    out, run = [], 0
    for item in items:
        if isinstance(item, tuple):
            if run and run % 3 == 0:
                out.append(wait(0.35))
            out.append(say(*item))
            run += 1
        else:
            out.extend(item if isinstance(item, list) else [item])
            run = 0
    return out


def _meal_props(bowl, cover=None, lid=0.0):
    props = {"meal_bowl": {"pos": list(bowl)}, "meal_cover": {"visible": cover is not None, "pos": cover or list(COVER_REST)}}
    if lid:
        props["kettle_lid"] = {"angle": lid}
    return props


def _push_bowl():
    """老K站在桌子後面彎腰，手扣著碗的右緣把飯碗推到凜面前，手跟著碗走。"""
    return [
        pose("k", "stoop", **STOOP), wait(.6),
        _reach("k", L.BOWL_RIM_RIGHT, prop="meal_bowl", angle=1.1, time=.4),
        dict(do="prop_move", id="meal_bowl", to=list(BOWL_POS), time=.7, wait=True),
        _release("k"), pose("k", "idle"), wait(.3),
    ]


def _straighten_lid():
    return [
        _reach("k", L.LID_GRIP, prop="kettle_lid", angle=1.1),
        dict(do="prop_move", id="kettle_lid", angle=0, time=.35),
        _release("k"),
    ]


def _eat(bowl):
    """坐著端起碗到胸前吃一口，再放回原處。"""
    rest = _at(bowl, L.BOWL_PIVOT, L.BOWL_RIM_LEFT)
    return [
        _reach("rin", L.BOWL_RIM_LEFT, prop="meal_bowl", angle=.6),
        dict(do="prop_hold", id="meal_bowl", actor="rin", hand="front", point=L.BOWL_RIM_LEFT, follow_rotation=False),
        _reach("rin", CHEST, angle=-.2, time=.4),
        wait(.5),
        _reach("rin", rest, angle=.6),
        dict(do="prop_release", id="meal_bowl"),
        _release("rin"),
    ]


def _uncover():
    """凜把倒扣的碗拿下來，放在桌邊。"""
    return [
        _reach("rin", L.BOWL_FOOT, prop="meal_cover", angle=.9),
        dict(do="prop_hold", id="meal_cover", actor="rin", hand="front", point=L.BOWL_FOOT, follow_rotation=False),
        _reach("rin", _at([COVER_REST[0], COVER_REST[1] - 12], L.COVER_PIVOT, L.BOWL_FOOT, flipped=True), angle=1.0, time=.3),
        _reach("rin", _at(COVER_REST, L.COVER_PIVOT, L.BOWL_FOOT, flipped=True), angle=1.2, time=.3),
        dict(do="prop_release", id="meal_cover"),
        _release("rin"),
    ]


def _sit(who):
    reason, support = (SIT_REASON, SIT_SUPPORT) if who == "rin" else (K_SIT_REASON, K_SIT_SUPPORT)
    return pose(who, "sit", pose_reason=reason, pose_support=support)


def _camera(shot, time):
    return dict(do="camera", pos=[shot[0], shot[1]], zoom=shot[2], time=time, wait=False)


# ---------------------------------------------------------------- C00 早飯
def breakfast(lines):
    """老K站在桌子後面把碗推到凜面前，再繞到右邊的椅子坐下；凜靠著椅背坐、端碗吃一口。"""
    l = list(lines)
    return _scene(_meal_props(BOWL_FAR), [_rin(), _k(K_PUSH_X, -1)], True) + _play([
        wait(.4), _push_bowl(), l[0],
        move("k", K_SEAT_X, FLOOR, t=.8, wait_for=True, then="idle"), face("k", -1), _sit("k"),
        _eat(BOWL_POS), l[1], *l[2:],
    ])


def _both_seated(lid=0.0):
    return _scene(_meal_props(BOWL_POS, lid=lid), [_rin(), _k(K_SEAT_X, -1, seated=True)], False)


def breakfast_seated(lines):
    return _both_seated() + _play(list(lines))


def breakfast_ask(lines):
    """凜問「你去過上面？」，老K先把歪掉的壺蓋轉正才回答。"""
    l = list(lines)
    return _both_seated(lid=0.22) + _play([l[0], _straighten_lid(), *l[1:]])


def breakfast_go(lines):
    """燈的通訊後凜起身往店面那頭走；老K也站起來送她。"""
    l = list(lines)
    return _both_seated() + _play([
        l[0], pose("rin", "idle"), wait(.5), l[1], pose("k", "idle"),
        _camera((190, SHOT[1], SHOT[2]), 1.4),
        move("rin", RIN_DOOR_X, FLOOR, t=1.2, wait_for=True, then="idle"), face("rin", 1), l[2],
    ])


# ---------------------------------------------------------------- C22 晚飯
def supper_door(lines):
    """凜從店面那頭進來；老K在擦她的椅背，抬頭問第一次傘；他繞到桌子後面，她坐下揭開倒扣的碗、端碗吃一口；老K把壺蓋放正再問診所。"""
    l = list(lines)
    return _scene(_meal_props(BOWL_POS, L.cover_on(BOWL_POS), lid=0.22), [_k(K_CHAIR_X, 1), _rin(RIN_IN_X, 1, seated=False)], True) + _play([
        move("rin", RIN_DOOR_X, FLOOR, t=1.5, wait_for=False, then="idle"),
        _reach("k", CHAIR_BACK, angle=1.3, time=.4),
        _reach("k", [CHAIR_BACK[0], CHAIR_BACK[1] - 5], angle=1.3, time=.5),
        _reach("k", CHAIR_BACK, angle=1.3, time=.5),
        _release("k"), face("k", -1),
        l[0], l[1],
        face("k", 1), move("k", K_TABLE_X, FLOOR, t=1.4, wait_for=False, then="idle"),
        wait(.5),
        move("rin", RIN_SEAT_X, FLOOR, t=1.1, wait_for=True, then="idle"), face("k", -1),
        l[2], l[3],
        _sit("rin"), wait(.5),
        _uncover(), _eat(BOWL_POS),
        _straighten_lid(),
        l[4], l[5], l[6], l[7],
    ])


def supper_seated(lines):
    return _scene(_meal_props(BOWL_POS, list(COVER_REST)), [_rin(), _k(K_TABLE_X, -1)], False) + _play(list(lines))


def supper_second(lines):
    """兩人各有動作之後，老K走到通店面的門洞看一眼外面，手扶著門邊再問一次；凜背對著他坐，沒有回頭。"""
    l = list(lines)
    return _scene(_meal_props(BOWL_POS, list(COVER_REST)), [_rin(), _k(K_TABLE_X, -1)], False) + _play([
        _camera(SHOT_DOOR, 3.0),
        move("k", K_DOOR_X, FLOOR, t=3.3, wait_for=True, then="idle"),
        _reach("k", DOOR_FRAME, angle=.9, time=.4), wait(.6),
        _release("k"), face("k", 1),
        l[0], l[1], l[2],
        face("k", -1), _reach("k", DOOR_FRAME, angle=.9, time=.4),
        l[3],
        _release("k"), face("k", 1),
    ])


def supper_note(lines):
    return _scene(_meal_props(BOWL_POS, list(COVER_REST)), [_rin(), _k(K_DOOR_X, 1)], False, shot=SHOT_DOOR) + _play(list(lines))


def covered_meal():
    """桌上留著一份蓋好的飯，老K站在桌邊看著門口。第五章洪水那一夜用（ST-84）。"""
    return _scene(_meal_props(BOWL_POS, L.cover_on(BOWL_POS)), [_k(K_SEAT_X, -1) | {"hands_still": True}], opening=False)


def definition():
    layers = [*KITCHEN.layers(), *KITCHEN.kettle(KETTLE_POS), *L.Kitchen.bowls(BOWL_POS, L.cover_on(BOWL_POS))]
    return L.kitchen_stage(STAGE, layers, dict(x=SHOT[0], y=SHOT[1], zoom=SHOT[2])).definition()
