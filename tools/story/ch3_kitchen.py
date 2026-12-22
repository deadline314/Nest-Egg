"""第三章早飯（C00）與晚飯（C22）在當舖廚房餐桌的演出（NE-502）。

劇本（design/13-story-v2/SCRIPT_CH03.md）：早飯「老K把飯往桌中推」「凜坐在有靠背的椅上」「老K把壺蓋轉正」；
晚飯「老K拿布擦她椅背」「揭留飯蓋」「端碗坐下」「把壺蓋放正」「兩人各有動作後，老K走到門邊再問一次」。
台詞不在這裡改，這裡只排站位、坐姿與手和道具的接觸。劇本的雨具桶沒有做：廚房立繪唯一的空牆在後門右邊的暗處，
放在那裡整段動作會落在畫面邊緣的黑暗裡；第二次問傘改成老K走到後門邊、手搭門框再問。

量自廚房立繪（舞台座標）：近側餐椅座面 y≈238、x 165～221，椅背立柱在 x≈163；對面餐椅座面 y≈238、x 330～386；
桌面 y≈190.75、x 200～350，桌上畫好的馬克杯在 x 280～300；後門 x 531～606。
坐姿的骨盆最低點落在座面上（場景檢查的坐姿規則）：凜縮放 3.9、seat_sag 0.495；老K的外套骨盆垂得較低，seat_sag 0.30。
站位取 tools/s13_contact_probe.tscn --queries 量出的「手搆得到」範圍中間。
"""
from __future__ import annotations

import kitchen_staging as K
from build_ch1_story import actor, face, move, pose, say, stage, wait

STAGE = "ch1_pawnshop_kitchen"
MORNING_STAGE = "ch3_pawnshop_kitchen_morning"  # C00 週日早飯（BG-118）；晚飯 C22 留在夜裡
FLOOR = 304
RIN_SCALE, K_SCALE = 3.9, 4.0
RIN_SEAT_X = 181          # 面向右坐：臀部後緣靠到椅背前緣 x 168（seat_contact_scan 量）
RIN_SAG = 0.495
K_SEAT_X = 358            # 面向左坐在對面的椅子、背靠椅背前緣 x 384；扶得到壺蓋（坐著 244～372）
K_PUSH_X = 275            # 推碗時站在桌邊：碗從 300 推到凜面前，兩端都搆得到
K_SAG = 0.305   # seat_contact_scan --solve 0.310
K_TABLE_X = 360           # 晚飯站在桌子右端外（不和桌腳疊在一起），扶得到壺蓋（248～369）
K_CHAIR_X = 150           # 椅背左邊擦椅背（145～197）
K_CLEAR_X = 374           # 桌子右端外、和桌腳完全不重疊：從這裡繞到桌子後面或前面
WALK_FLOOR = K.WALK_FLOOR
# 圖層：坐在桌邊的人在桌子（K.TABLE_SLOT）後面，站著、走過去的人在前面。兩人各坐一頭、不會重疊，共用後面那一組
K_BEHIND = RIN_BEHIND = K.TABLE_SLOT - 1
K_BEFORE, RIN_BEFORE = K.TABLE_SLOT + 1, K.TABLE_SLOT + 2
K_DOOR_X = 575            # 站在後門口，手搭右邊門框（約 559～653）
RIN_TABLE_X = 240         # 站在桌前揭蓋、放蓋（194～252）
SHOT = (320, 240, 0.78)  # 同時容得下桌前那條線的腳和站著的凜的頭頂
SIT_REASON = "在當舖廚房的餐桌吃飯，坐在有靠背的餐椅上。"
SIT_SUPPORT = "近側餐椅座面 y=238、x 165～221，背靠椅背；雙腳落在廚房地板 y=304。"
K_SIT_REASON = "早飯和凜隔著餐桌坐。"
K_SIT_SUPPORT = "對面餐椅座面 y=238、x 330～386，背靠椅背；雙腳落在廚房地板 y=304。"

BOWL_PIVOT, COVER_PIVOT = [139, 157], [139, 8]   # 碗 278×158：碗底與碗口
BOWL_RIM_LEFT = [22, 42]
BOWL_RIM_RIGHT = [256, 42]
COVER_FOOT = [139, 140]   # 倒扣的碗轉了 180 度後，碗底圈在最上面
DOOR_FRAME = [604, 180]
BOWL_FAR = [K.BOWL_POS[0] + 54, K.BOWL_POS[1]]   # 碗原本在桌子中間偏老K那側（馬克杯前）
BREAKFAST_BOWL = list(K.BOWL_POS)                 # 推到凜面前


def _at(pos, pivot, point, scale, flipped=False):
    """道具來源像素 point 在舞台上的位置（支點在 pos；flipped＝轉了 180 度）。"""
    dx, dy = (point[0] - pivot[0]) * scale, (point[1] - pivot[1]) * scale
    if flipped:
        dx, dy = -dx, -dy
    return [round(pos[0] + dx, 2), round(pos[1] + dy, 2)]


def _cover_on(bowl):
    return [bowl[0], round(bowl[1] - 150 * K.BOWL_SCALE, 2)]


def _scene(props, cast, opening, morning=False):
    x, y, zoom = SHOT
    # 早上的廚房不在 build_ch1_story.FLOOR 表裡，腳底直接給（取桌前那條線，走過去時腳才不會被對話框蓋住），早晚的鏡頭才一樣
    first = stage(MORNING_STAGE if morning else STAGE, x=x, y=y, zoom=zoom, fade_in=1.0 if opening else 0.25, feet=WALK_FLOOR)
    first["props"] = props
    return [first, *cast]


def _rin(x=RIN_SEAT_X, facing=1, seated=True):
    extra = dict(pose="sit", pose_reason=SIT_REASON, pose_support=SIT_SUPPORT) if seated else {}
    return actor("rin", "rin", x, FLOOR, facing=facing, scale=RIN_SCALE, speaker="rin", weapon="", seat_sag=RIN_SAG,
                 **extra) | {"layer": RIN_BEHIND if seated else RIN_BEFORE}


def _k(x, facing, seated=False):
    extra = dict(pose="sit", pose_reason=K_SIT_REASON, pose_support=K_SIT_SUPPORT) if seated else {}
    return actor("k", "old_k", x, FLOOR, facing=facing, scale=K_SCALE, speaker="old_k", weapon="", seat_sag=K_SAG,
                 **extra) | {"layer": K_BEHIND if seated else K_BEFORE}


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


def _meal_props(bowl, cover, lid=0.0):
    props = {"kettle": {"pos": list(K.MEAL_KETTLE_POS)}, "meal_bowl": {"visible": True, "pos": list(bowl)},
             "table_front": {"visible": True}}
    if cover:
        props["meal_cover"] = {"visible": True, "pos": cover}
    if lid:
        props["kettle_lid"] = {"angle": lid}
    return props


def _push_bowl():
    """老K站在桌邊把飯碗往凜那邊推：手扣碗的右緣，碗滑到凜面前，手跟著碗走。"""
    return [
        K.reach("k", "front", "meal_bowl", BOWL_RIM_RIGHT, angle=1.13, time=.4),
        dict(do="prop_move", id="meal_bowl", to=list(BREAKFAST_BOWL), time=.6, wait=False, ease="linear"),
        K.reach("k", "front", space="stage", to=_at(BREAKFAST_BOWL, BOWL_PIVOT, BOWL_RIM_RIGHT, K.BOWL_SCALE), angle=1.13, time=.6),
        K.release("k", "front"),
    ]


def _straighten_lid():
    return [
        K.reach("k", "back", "kettle_lid", K.LID_GRIP, angle=0.63),
        dict(do="prop_move", id="kettle_lid", angle=0, time=.35),
        K.release("k", "back"),
    ]


def _eat(bowl):
    """坐著端起碗到胸前吃一口，再放回原處。"""
    rest = _at(bowl, BOWL_PIVOT, BOWL_RIM_LEFT, K.BOWL_SCALE)
    return [
        K.reach("rin", "front", "meal_bowl", BOWL_RIM_LEFT, angle=0.0, time=.35),
        dict(do="prop_hold", id="meal_bowl", actor="rin", hand="front", point=BOWL_RIM_LEFT),
        K.reach("rin", "front", space="stage", to=[rest[0] - 6, rest[1] - 22], angle=-0.2, time=.4),
        wait(.5),
        K.reach("rin", "front", space="stage", to=rest, angle=0.0, time=.35),
        dict(do="prop_release", id="meal_bowl"),
        K.release("rin", "front"),
    ]


# ---------------------------------------------------------------- C00 早飯
def breakfast(lines):
    """老K站在桌邊把碗推到凜面前，再走回對面的椅子坐下；凜靠著椅背坐、端碗吃一口。"""
    l = list(lines)
    return _scene(_meal_props(BOWL_FAR, None), [_rin(), _k(K_PUSH_X, -1)], True, morning=True) + _play([
        wait(.4), _push_bowl(), l[0],
        move("k", K_CLEAR_X, FLOOR, t=1.1, wait_for=True, then="idle"),
        move("k", K_SEAT_X, FLOOR, t=.5, wait_for=True, then="idle") | {"layer": K_BEHIND},
        pose("k", "sit", pose_reason=K_SIT_REASON, pose_support=K_SIT_SUPPORT),
        _eat(BREAKFAST_BOWL), l[1], *l[2:],
    ])


def breakfast_seated(lines):
    return _scene(_meal_props(BREAKFAST_BOWL, None), [_rin(), _k(K_SEAT_X, -1, seated=True)], False, morning=True) + _play(list(lines))


def breakfast_ask(lines):
    """凜問「你去過上面？」，老K先把歪掉的壺蓋轉正才回答。"""
    l = list(lines)
    return _scene(_meal_props(BREAKFAST_BOWL, None, lid=0.22), [_rin(), _k(K_SEAT_X, -1, seated=True)], False, morning=True) + _play([
        l[0], _straighten_lid(), *l[1:]])


def breakfast_go(lines):
    """燈的通訊後凜起身往後門走；老K也站起來送她。"""
    l = list(lines)
    return _scene(_meal_props(BREAKFAST_BOWL, None), [_rin(), _k(K_SEAT_X, -1, seated=True)], False, morning=True) + _play([
        # 站穩了、身體離開桌腳，才從桌子前面走過去；老K在桌子後面站起來
        l[0], pose("rin", "idle"), wait(1.1), l[1], pose("k", "idle"), wait(.4),
        move("rin", 470, WALK_FLOOR, t=2.2, wait_for=True, then="idle") | {"layer": RIN_BEFORE, "ground_follows": True}, face("rin", -1), l[2],
    ])


# ---------------------------------------------------------------- C22 晚飯
def supper_door(lines):
    """凜從後門進來；老K在椅背後擦椅背問第一次傘；凜在桌前揭開倒扣的碗，坐下端碗；老K把壺蓋放正再問診所。"""
    l = list(lines)
    chair_back = [163, 196]
    cover_rest_grip = _at(K.COVER_REST, COVER_PIVOT, COVER_FOOT, K.COVER_SCALE, flipped=True)
    return _scene(_meal_props(K.BOWL_POS, _cover_on(K.BOWL_POS), lid=0.22), [_k(K_CHAIR_X, 1), _rin(575, -1, seated=False)], True) + _play([
        move("rin", RIN_TABLE_X, FLOOR, t=2.0, wait_for=False, then="idle"),
        K.reach("k", "front", space="stage", to=chair_back, angle=1.38, time=.4),
        K.reach("k", "front", space="stage", to=[chair_back[0], chair_back[1] - 8], angle=1.38, time=.5),
        l[0],
        K.reach("k", "front", space="stage", to=chair_back, angle=1.38, time=.5),
        l[1],
        K.release("k", "front"),
        move("k", K_TABLE_X, FLOOR, t=1.8, wait_for=False, then="idle"),
        K.reach("rin", "front", "meal_cover", COVER_FOOT, angle=0.88, time=.35),
        dict(do="prop_hold", id="meal_cover", actor="rin", hand="front", point=COVER_FOOT),
        K.reach("rin", "front", space="stage", to=cover_rest_grip, angle=1.38, time=.5),
        dict(do="prop_release", id="meal_cover"),
        K.release("rin", "front"),
        face("k", -1), face("rin", 1),   # 說話前先轉向他（他已經繞到桌子另一頭）
        l[2], l[3],
        move("rin", RIN_SEAT_X, FLOOR, t=.9, wait_for=True, then="idle"),
        face("rin", 1),
        pose("rin", "sit", pose_reason=SIT_REASON, pose_support=SIT_SUPPORT) | {"layer": RIN_BEHIND}, wait(.5),
        _eat(K.BOWL_POS),
        _straighten_lid(),
        l[4], l[5], l[6], l[7],
    ])


def supper_seated(lines, k_x=K_TABLE_X):
    return _scene(_meal_props(K.BOWL_POS, list(K.COVER_REST)), [_rin(), _k(k_x, -1)], False) + _play(list(lines))


def supper_second(lines):
    """兩人各有動作之後，老K走到後門口看一眼外面，手搭著門框回頭再問一次；說「好」時手還搭在門框上。"""
    l = list(lines)
    return _scene(_meal_props(K.BOWL_POS, list(K.COVER_REST)), [_rin(), _k(K_TABLE_X, -1)], False) + _play([
        move("k", K_DOOR_X, FLOOR, t=1.6, wait_for=True, then="idle"),
        face("k", 1), K.reach("k", "front", space="stage", to=DOOR_FRAME, angle=0.88, time=.4), wait(.6),
        K.release("k", "front"), face("k", -1),
        l[0], l[1], l[2],
        face("k", 1), K.reach("k", "front", space="stage", to=DOOR_FRAME, angle=0.88, time=.4),
        l[3],
        K.release("k", "front"), face("k", -1),
    ])


def supper_note(lines):
    return supper_seated(lines, k_x=K_DOOR_X)
