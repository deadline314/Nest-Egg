"""第一章的晚飯（NE-683）：凜和老K坐在當舖廚房的餐桌兩邊吃飯，晴岸和保單的話在桌上說；之後每次回來吃飯也在這裡演。

廚房、餐桌和椅子的位置在 kitchen_level.py；坐深和第三章早飯是同一張餐桌量出來的（seat_contact_scan）。
凜一隻手把碗端到下巴前面，另一隻手拿筷子把飯撥進嘴裡：手在臉的右邊和下面，不擋臉。碗和筷子都跟著她的頭走，吃的時候頭動了也對得上。
飯碗有四種份量（full、half、low、empty），每吃一口換一次；桌上的兩盤菜有三種（default、less、little）。
桌子上方只有一盞暖燈：桌椅、碗筷和人受同一盞光（stage_lighting.json），牆角是照下來的夜裡廚房。
"""
from __future__ import annotations

from math import cos, pi, radians, sin

from kitchen_level import BOWL_SCALE, CHAIR_LEFT_X, CHAIR_Y, FLOOR, PARTS, PX, SCALE, TABLE_SLOT, TABLE_TOP, Kitchen, kitchen_stage, table_point
from meal_staging import ATLAS, GRIP, LIPS, TIP
from shop_staging import RIN_NOTEBOOK as SHOP_NOTEBOOK, _tell_savings
from stage_model import standing_shot

STAGE_ID = "ch1_pawnshop_dinner"
KITCHEN = Kitchen("ch1_night_kitchen")
SHOT = standing_shot(FLOOR, 256, 1.5)
LAMP_SHOT = (256, 45, 1.5)               # 開場先看到餐桌上方那盞紙罩吊燈，再往下移到桌邊
RIN_X, RIN_SAG = 204, 0.528
K_X, K_SAG = 306, 0.383
SEATED = {
    "rin": dict(pose="sit", pose_reason="回家吃晚飯，坐在有靠背的餐椅上。", pose_support="左邊那張餐椅的椅面，背靠椅背；雙腳落在廚房地板。"),
    "k": dict(pose="sit", pose_reason="和凜隔著餐桌一起吃。", pose_support="右邊那張餐椅的椅面，背靠椅背；雙腳落在廚房地板。"),
}
# 飯碗的貼圖像素（paint_rice_bowl.py）
BOWL_PX = BOWL_SCALE / 2 * .79                  # 一般飯碗：四指托著碗底，拇指剛好扣到碗邊
BOWL_FOOT, BOWL_MOUTH, BOWL_HELD = (56, 80), (56, 40), (87, 72)
RIN_BOWL, K_BOWL = [228.0, TABLE_TOP + 1], [283.0, TABLE_TOP + 1]
STICKS_PX = .0125 * SCALE / 1.7
STICKS = (TIP[0] - GRIP[0]) * STICKS_PX           # 手握的地方到筷子尖
K_DIP = pi - .75


def _bowl(ident, pos):
    states = {name: dict(path=f"{PARTS}rice_bowl_{name}.png") for name in ("half", "low", "empty")}
    return dict(kind="sprite", id=ident, path=f"{PARTS}rice_bowl_full.png", pos=list(pos), pivot=list(BOWL_FOOT), scale=round(BOWL_PX, 5),
                source_width=112, filter="linear", support="放在餐桌上", actor_slot=TABLE_SLOT, states=states)


def _sticks(ident, tip, angle):
    grip = _grip_at(tip, angle)
    return dict(kind="sprite", id=ident, path=ATLAS, support="擱在飯碗的碗緣上", pos=grip, region=[40, 444, 1088, 116], pivot=[270, 37],
                scale=round(STICKS_PX, 5), source_width=1536, filter="linear", angle=round(angle, 3), actor_slot=TABLE_SLOT)


def _bite(ident, sticks):
    """夾在筷子尖上的一口；跟著筷子走，吃進去就不見。"""
    return dict(kind="sprite", id=ident, path=f"{PARTS}rice_bite.png", pos=[0, 0], pivot=[14, 9], scale=round(BOWL_PX, 5), source_width=28,
                filter="linear", parent_prop=sticks, anchor=TIP, visible=False, actor_slot=TABLE_SLOT)


def _grip_at(tip, angle):
    return [round(tip[0] - STICKS * cos(angle), 2), round(tip[1] - STICKS * sin(angle), 2)]


def _mouth(bowl):
    """放在桌上的碗，碗口中間在舞台的哪裡。"""
    return bowl[0], bowl[1] + (BOWL_MOUTH[1] - BOWL_FOOT[1]) * BOWL_PX


WALL_LAMP = dict(kind="glow", pos=[248, 34], radius=190, color="#ffc27a", intensity=.6, additive=True, alpha=.3)


def _table(kitchen, night=False):
    for layer in kitchen.layers():
        if night and "/stages/" in str(layer.get("path", "")):   # 晚上只開餐桌那盞：同一面綠牆暗一階，燈只在桌子附近留一圈光
            yield from (layer | dict(modulate="#e6e8da"), WALL_LAMP)
            continue
        if layer.get("id") == "dining_table":
            layer = layer | dict(states={left: dict(path=f"{PARTS}table_{left}.png") for left in ("less", "little")})
        yield layer


def _place(who, bowl, side):
    """一個人的碗、筷子和筷子上的那一口。side：筷子擱向哪一邊。"""
    x, y = _mouth(bowl)
    sticks = "meal_chopsticks" if who == "rin" else "k_chopsticks"
    return _bowl(f"{who}_bowl", bowl), _sticks(sticks, (x + 3 * side, y - 1), pi - .12 if side < 0 else .12), *([_bite("k_bite", sticks)] if who == "k" else [])      # 凜那一口畫在她的手上


# 坐著看的本子：斜斜朝著她攤開，鏡頭看到的是封面和一點頁邊；頁上寫什麼交給特寫（paint_notebook_reading.py）
RIN_NOTEBOOK = {key: value for key, value in SHOP_NOTEBOOK.items() if key != "states"} | dict(path="res://art/environment/scene_props/rin_notebook/rin_notebook__reading.png", scale=.1, source_width=128)
PEN_TIP, PEN_GRIP, PEN_PX = (70, 6), [28, 6], .11
WRITE = .25                           # 筆從她那一側寫在頁上：筆尖朝前面、稍微往下，手在胸口和本子中間
PEN = dict(kind="sprite", id="rin_pen", path="res://art/environment/scene_props/rin_notebook/rin_notebook__pen.png", pos=[0, 0], pivot=PEN_GRIP, scale=PEN_PX,
           source_width=72, filter="linear", visible=False, depth="front", support="夾在本子裡，寫的時候拿在凜手上")

OPENING = dict(x=SHOT[0], y=SHOT[1], zoom=SHOT[2])
# ---------------------------------------------------------------- 外套：吃飯前脫下來披在椅背上，吃完穿回去
COAT, ON_CHAIR = "rin_coat", "chair_coat"            # 拿在手上的那件、披在椅背上的那件（排在她和椅子中間）
COAT_ART = "res://art/environment/scene_props/ch6_ending/rin_coat_%s.png"
COAT_LOOK = dict(kind="sprite", path=COAT_ART % "held", scale=.082, source_width=680, filter="linear", pivot=[90, 30])
COLLAR = [90, 30]
CHAIR_TOP = [189.5, 226.0]                             # 椅背頂端
BEHIND = "coat_behind"                                 # 還掛在她背後的那件：排在她後面
CHAIR_COAT = dict(kind="sprite", path=COAT_ART % "chair", scale=round(PX / 4, 5), source_width=384, filter="linear", pivot=[0, 0],
                  states=dict(sat=dict(path=COAT_ART % "chair_sat")))
OVER_CHAIR = [round(CHAIR_LEFT_X - 26 * PX, 2), round(CHAIR_Y - 14 * PX, 2)]      # chair.py 的畫布從椅子貼圖的 (-26, -14) 開始


def _coats(on_chair):
    return (CHAIR_COAT | dict(id=ON_CHAIR, pos=OVER_CHAIR, visible=on_chair, support="對折披在椅背上"),
            COAT_LOOK | dict(id=BEHIND, pos=CHAIR_TOP, visible=False, support="脫到一半，掛在凜背後"),
            COAT_LOOK | dict(id=COAT, pos=CHAIR_TOP, visible=False, depth="front", support="凜剛脫下來，提在手上"))


STAGE = kitchen_stage(STAGE_ID, (*_table(KITCHEN, night=True), *_coats(True), *_place("rin", RIN_BOWL, -1), *_place("k", K_BOWL, 1), RIN_NOTEBOOK, PEN), OPENING, loop="fridge")


def alone_stage(ident, plate):
    """只有凜一個人吃的那張桌子：桌上只有她的碗筷。"""
    return kitchen_stage(ident, (*_table(Kitchen(plate)), *_coats(False), *_place("rin", RIN_BOWL, -1)), OPENING, loop="fridge")


CH2_ALONE, CH4_ALONE = alone_stage("ch2_pawnshop_meal", "ch2_kitchen"), alone_stage("ch4_pawnshop_meal", "ch4_kitchen")


def _reach(who, to, *, hand="front", time=.35, angle=0.0, wait=True, **space):
    return dict(do="reach", id=who, hand=hand, to=[round(v, 2) for v in to], time=time, angle=round(angle, 3), wait=wait, **space)


def _at_lips(offset, **more):
    """手跟著嘴的位置走：offset 是手離嘴多遠（舞台像素）。"""
    return _reach("rin", LIPS, space="part", target_actor="rin", part="head", offset=[round(v, 2) for v in offset], **more)


def _hold(who, prop, point, hand="front"):
    return dict(do="prop_hold", id=prop, actor=who, hand=hand, point=list(point), follow_rotation=False)


def _turn(prop, angle, time):
    return dict(do="prop_move", id=prop, angle=round(angle, 3), time=time, wait=False)


def _show(prop, visible=True):
    return dict(do="prop_visible", id=prop, visible=visible)


def _state(prop, state):
    return dict(do="prop", id=prop, state=state)


def _release(who, hand="front", time=.35, wait=True):
    return dict(do="reach", id=who, hand=hand, release=True, time=time, wait=wait)


def _sound(ident):
    """NE-576 給的聲音，音量已經調好。"""
    return dict(do="sfx", id=ident, volume=0)


def _pause(time):
    return dict(do="wait", time=time)


# ---------------------------------------------------------------- 凜：端碗、撥飯
# 手的圖在 art_src/characters/rin_eating：拿筷子的手接觸點是筷子尖，所以目標直接寫筷子尖要到哪裡；托碗的手接觸點是碗身的 BOWL_HELD。
BOWL_AT, BOWL_LIPS = (15.4, 7.0), (14.9, 6.2)      # 碗口中間離嘴多遠：端在下巴前；送飯進嘴時碗讓開一點
PALM = radians(-28)                              # 碗平平托在手上時手的方向
TILT = radians(-12)                              # 端起來以後碗口往嘴邊斜，手跟著斜
CUP = radians(-36)                               # 端著碗時手的方向：手腕在碗的下面，手肘才垂在身體旁邊，不會翹到背後
FEED, SCOOP = radians(-126), radians(-126)       # 筷子尖在嘴邊、在碗裡時手的方向（圖裡是 -144，轉不超過 20 度）
IN_MOUTH = (.6, .4)
IN_HAND = radians(238)                            # 手在碗下面時筷子尖朝上：桌上那雙和手裡那雙在這裡交換，看不出換過


AT_CHEST = (6.0, 18.0, radians(262))              # 拿到筷子先收在胸前：手離嘴多遠、筷子尖朝上
UNDER_BOWL = (17.0, 16.0)                         # 筷子從碗下面繞到另一側時筷子尖在哪裡：前臂一直在碗的下面，不蓋住碗
WRISTS = (5.0, 1.5)                                # 兩種握法手腕差多少：換手型時手腕留在原地


def _reach_for_bowl(time):
    return _reach("rin", BOWL_HELD, hand="back", space="prop", prop="rin_bowl", time=time, angle=PALM, wait=False, grip=True, shape="bowl")


def _bowl_at(mouth, time, wait=False):
    """端著碗，碗口離嘴 mouth。"""
    x, y = ((BOWL_HELD[i] - BOWL_MOUTH[i]) * BOWL_PX for i in (0, 1))
    offset = mouth[0] + x * cos(TILT) - y * sin(TILT), mouth[1] + x * sin(TILT) + y * cos(TILT)
    return _at_lips(offset, hand="back", time=time, angle=CUP, wait=wait, grip=True, shape="bowl")


def _tip_at(offset, time, angle, shape="chopsticks", wait=True):
    """拿著筷子，筷子尖離嘴 offset。"""
    return _at_lips(offset, time=time, angle=angle, grip=True, shape=shape, wait=wait)


def _in_bowl(mouth):
    return mouth[0] - 4.2, mouth[1] + .2


def _face(expression):
    return dict(do="pose", id="rin", pose="sit", expression=expression, pose_reason=SEATED["rin"]["pose_reason"], pose_support=SEATED["rin"]["pose_support"])


def _fist_under_bowl(time):
    """握著桌上那雙筷子，手在碗的下面。"""
    return _at_lips((UNDER_BOWL[0] - STICKS * cos(IN_HAND) - WRISTS[0], UNDER_BOWL[1] - STICKS * sin(IN_HAND) + WRISTS[1]), time=time, angle=-.6, grip=True)


def lift_bowl(time=.4):
    """近的那隻手先拿起筷子收回胸前，遠的那隻手才把碗端上來；碗到了，筷子再從碗的下面繞到另一邊。近的前臂不能蓋住碗。"""
    return [
        _reach("rin", GRIP, space="prop", prop="meal_chopsticks", time=time, grip=True), _hold("rin", "meal_chopsticks", GRIP),
        _turn("meal_chopsticks", AT_CHEST[2], time), _reach_for_bowl(time), _at_lips(AT_CHEST[:2], time=time, angle=-.9, grip=True),
        _hold("rin", "rin_bowl", BOWL_HELD, "back"), _turn("rin_bowl", TILT, time), _bowl_at(BOWL_AT, time, wait=True),
        _turn("meal_chopsticks", IN_HAND, time * .7), _fist_under_bowl(time * .7),
        _show("meal_chopsticks", False), _tip_at(UNDER_BOWL, 0, SCOOP), _tip_at(_in_bowl(BOWL_AT), time * .7, SCOOP),
    ]


def bite(left, time=.3, clink=False):
    """從碗裡撥一口飯到嘴裡，手停一下再放下來嚼；left 是吃完這口剩多少；clink：筷子碰到碗，兩三口才響一次。"""
    return [*([_sound("dinner_chopsticks")] if clink else []), _state("rin_bowl", left), _bowl_at(BOWL_LIPS, time), _pause(.1), _face("bite"),
            _tip_at(IN_MOUTH, time, FEED, "chopsticks_rice"), _pause(.14), _face("chew"), _tip_at(IN_MOUTH, 0, FEED), _pause(.12),
            _bowl_at(BOWL_AT, time), _tip_at(_in_bowl(BOWL_AT), time, SCOOP, wait=False),
            *(step for _ in range(2) for step in (_face(""), _pause(.15), _face("chew"), _pause(.17))), _face("")]


def put_down_bowl(time=.4):
    """照拿起來的相反順序：筷子從碗下面繞回胸前，先把碗放下，再把筷子放回碗上。"""
    foot = [RIN_BOWL[i] + (BOWL_HELD[i] - BOWL_FOOT[i]) * BOWL_PX for i in (0, 1)]
    mouth = _mouth(RIN_BOWL)
    return [
        _tip_at(UNDER_BOWL, time * .7, SCOOP),
        _turn("meal_chopsticks", IN_HAND, 0), _show("meal_chopsticks"), _fist_under_bowl(0),
        _turn("meal_chopsticks", AT_CHEST[2], time * .7), _at_lips(AT_CHEST[:2], time=time * .7, angle=-.9, grip=True),
        _turn("rin_bowl", 0, time), _reach("rin", foot, hand="back", time=time, angle=PALM, grip=True, shape="bowl"),
        _sound("dinner_bowl_down"), dict(do="prop_release", id="rin_bowl"),
        _turn("meal_chopsticks", pi - .12, time), _reach("rin", _grip_at((mouth[0] - 3, mouth[1] - 1), pi - .12), time=time, angle=-.3, grip=True),
        dict(do="prop_release", id="meal_chopsticks"),
    ]


# ---------------------------------------------------------------- 老K：筷子夾在手指裡，從盤子夾菜到碗裡
K_FINGERS = [104, 50]                 # 手指彎起來的地方
K_HAND = pi - .5                      # 手往左下伸，手指在前面
K_LIPS = [117, 136]
DISH = table_point(200, 46)           # 靠老K那盤菜
K_EAT, K_EAT_HAND = 5.0, pi + .5     # 送進嘴裡：手在下巴前面，筷子尖朝上


def _k_tip(tip, sticks, *, time, wait=True):
    """老K的筷子尖到 tip。"""
    return [_turn("k_chopsticks", sticks, time), _reach("k", _grip_at(tip, sticks), time=time, angle=K_HAND, contact=K_FINGERS, wait=wait)]


def _k_over_bowl(*, time=.35, wait=True):
    x, y = _mouth(K_BOWL)
    return _k_tip((x, y - 1), K_DIP, time=time, wait=wait)


def k_holds_sticks(time=.35):
    return [_reach("k", GRIP, space="prop", prop="k_chopsticks", time=time, contact=K_FINGERS), _hold("k", "k_chopsticks", GRIP), *_k_over_bowl(time=time)]


def k_takes(left, time=.5):
    """從盤子夾一口放進自己的碗；left 是盤子裡還剩多少。"""
    return [*_k_tip(DISH, K_DIP, time=time), _show("k_bite"), _state("dining_table", left), _pause(.1), *_k_over_bowl(time=time), _show("k_bite", False)]


def k_eats(left=None, time=.45):
    """低頭扒一口飯。"""
    offset = [round(-STICKS * f(K_EAT), 2) for f in (cos, sin)]
    return [_show("k_bite"), *([_state("k_bowl", left)] if left else []), _turn("k_chopsticks", K_EAT, time),
            _reach("k", K_LIPS, space="part", target_actor="k", part="head", offset=offset, time=time, angle=K_EAT_HAND, contact=K_FINGERS),
            _pause(.12), _show("k_bite", False), *_k_over_bowl(time=time)]


# ---------------------------------------------------------------- 凜的本子：碗放下，從書背托著，另一隻手拿筆寫
BOOK_GRIP = [52.0, 116.0]             # 書脊下段：手從下面托住，手指在封面外側，拇指畫在頁緣上
BOOK_AT = (RIN_X + 22.0, FLOOR - 60.0)
POCKET = (BOOK_AT[0] - 1.0, TABLE_TOP + 17.0)      # 本子放在腿上：從桌面底下拿上來，收回去也被桌子擋住


def _hold_book(time):
    corner = [round(POCKET[i] - BOOK_GRIP[i] * RIN_NOTEBOOK["scale"], 2) for i in (0, 1)]
    return [dict(do="prop_move", id="rin_notebook", to=corner, time=0),
            _reach("rin", BOOK_GRIP, hand="back", space="prop", prop="rin_notebook", time=time, grip=True),
            _hold("rin", "rin_notebook", BOOK_GRIP, "back"),
            _show("rin_notebook"), _reach("rin", BOOK_AT, hand="back", time=time, angle=-.35, grip=True)]


def _pen_at(x, y):
    """筆尖在本子圖上的 (x, y) 時，手在舞台的哪裡。"""
    length = (PEN_TIP[0] - PEN_GRIP[0]) * PEN_PX
    tip = [BOOK_AT[i] + ((x, y)[i] - BOOK_GRIP[i]) * RIN_NOTEBOOK["scale"] for i in (0, 1)]
    return [round(tip[0] - length * cos(WRITE), 2), round(tip[1] - length * sin(WRITE), 2)]


def write(strokes=((56, 40), (53, 46), (55, 43), (51, 51))):
    """從本子上緣抽出筆，在她那一側的頁上寫幾筆再夾回去；寫完手放下來，不擋住本子。"""
    gutter = _pen_at(52, 48)
    return [dict(do="prop_move", id="rin_pen", to=gutter, angle=WRITE, time=0), _reach("rin", PEN_GRIP, space="prop", prop="rin_pen", time=.3, grip=True),
            _hold("rin", "rin_pen", PEN_GRIP), _show("rin_pen"),
            *(_reach("rin", _pen_at(*point), time=.16, grip=True) for point in strokes),
            _reach("rin", gutter, time=.2, grip=True), dict(do="prop_release", id="rin_pen"), _show("rin_pen", False), _release("rin", time=.3, wait=False)]


def put_away_book(time=.35):
    return [_reach("rin", POCKET, hand="back", time=time, grip=True), dict(do="prop_release", id="rin_notebook"),
            _show("rin_notebook", False), _release("rin", hand="back", wait=False)]


# ---------------------------------------------------------------- 整段
def cast(fade, props=None, stage=STAGE_ID, people=("rin", "k"), view=SHOT):
    def person(ident, kind, x, facing, sag, layer):
        return dict(do="actor", id=ident, kind=kind, speaker=kind, pos=[x, FLOOR], facing=facing, scale=SCALE, weapon="", seat_sag=sag,
                    layer=layer, hands_still=True, **({"jacket": False} if ident == "rin" else {}), **SEATED[ident])
    seats = {"rin": ("rin", RIN_X, 1, RIN_SAG, 1), "k": ("old_k", K_X, -1, K_SAG, 0)}
    return [dict(do="scene", id=stage, pos=[view[0], view[1]], zoom=view[2], fade=fade, **(dict(props=props) if props else {})),
            *(person(ident, *seats[ident]) for ident in people)]


def dinner(lines, say, wait, fade):
    """lines：桌上原本的四句。凜先吃，再拿本子出來算錢；聽到保單那句，老K夾菜的手停在盤子上面。"""
    eat, carrot, cut, see = (say(*line) for line in lines)
    half = {"rin_bowl": {"state": "half"}, "k_bowl": {"state": "half"}, "dining_table": {"state": "less"}}
    back = [*cast(0, half), *k_holds_sticks(0), *_hold_book(0)]
    hover = (DISH[0] + 6, DISH[1] - 7)
    return [
        *cast(.6, view=LAMP_SHOT), _sound("dinner_chair"), *k_holds_sticks(0), dict(do="camera", pos=[SHOT[0], SHOT[1]], zoom=SHOT[2], time=2.4, wait=True), eat,
        *lift_bowl(), carrot, *k_takes("less"), cut, *bite("half", clink=True), see, *bite("half"),
        *put_down_bowl(), *_hold_book(.35), *write(), *k_eats("half"),
        say("old_k", "妳又在算晴岸那間房子的錢喔。那麼遠，電梯就要換兩次。"),
        *write(((51, 50), (49, 55))),
        *_tell_savings(say, wait, fade, back),
        *k_eats(),
        say("old_k", "我在這裡住得很好啊，衣服多晾幾天就乾了。"),
        *put_away_book(), *_k_tip(hover, K_DIP, time=.5),
        say("rin", "你有多久沒曬到太陽了？那一成我會照樣給你，你不要把我的保單停掉。"),
        wait(1.1),   # 他的手停住：全作第一個伏筆，不加特寫與音效
        *k_takes("little", .4),
        say("old_k", "保單不會停啦。"),
        *lift_bowl(), *bite("low", clink=True), *bite("empty"), *put_down_bowl(), wait(.4),
        fade(1.0, .6),
    ]


# 她站在椅子後面脫：兩手拉開領子，近的那隻手往後伸直，袖子順著手臂滑下來；外套只剩掛在遠的那隻手上，手收到背後抽出來，
# 近的那隻手拎著領子帶到前面，對折披上椅背。再拉開椅子、走到前面坐下，坐下時把椅子帶回桌邊。穿回去照原路倒過來。
NEAR_SHOT = standing_shot(FLOOR, 212, 1.56)                        # 一個人吃：鏡頭近一點，看得清楚穿脫和端碗
STAND_X = 174.0
PULLED = 20.0                                        # 椅子往後拉多少
BEHIND_X, FRONT_X = STAND_X - PULLED, 202.0      # 拉椅子時退到哪裡、坐下前站在椅子前面的哪裡
LAPEL, FAR_LAPEL = [STAND_X + 9.0, FLOOR - 82.0], [STAND_X + 16.0, FLOOR - 80.0]
AT_BACK, LOW_BACK = [STAND_X - 6.0, FLOOR - 90.0], [STAND_X - 14.0, FLOOR - 66.0]      # 外套掛在背後時領口的位置：剛離開肩膀、滑到腰後
ARM_BACK = [STAND_X - 11.0, FLOOR - 62.0]
FAR_BACK = [STAND_X - 3.0, FLOOR - 64.0]
PASSING = [STAND_X + 12.0, FLOOR - 64.0]
OVER, LAID = [CHAIR_TOP[0] + 2, CHAIR_TOP[1] - 8], [CHAIR_TOP[0] + 5, CHAIR_TOP[1] + 1]      # 披上椅背：先提到上面，再往座位那一側放
COAT_MASS = [55, 210]
BODY = ["armor_jacket"]
BODY_FAR = ["armor_jacket_far"]
SLEEVE = ["jacket_sleeve_front_upper", "jacket_sleeve_front_lower"]
SLEEVE_FAR = ["jacket_sleeve_back_upper", "jacket_sleeve_back_lower"]


def _slip(parts, to, time=0.0, angle=0.0, wait=False, **more):
    """外套的幾片離開身上原本的位置多遠（骨架像素；袖子的 y 是沿著手臂往手的方向）。"""
    return dict(do="part_slip", id="rin", parts=parts, to=list(to), angle=round(angle, 3), time=time, wait=wait, **more)


def _standing(stage, coat_on_chair, jacket):
    return [dict(do="scene", id=stage, pos=[NEAR_SHOT[0], NEAR_SHOT[1]], zoom=NEAR_SHOT[2], fade=0), dict(do="fade", to=1.0, time=0), _show(ON_CHAIR, coat_on_chair),
            dict(do="actor", id="rin", kind="rin", speaker="rin", pos=[STAND_X, FLOOR], facing=1, scale=SCALE, weapon="", seat_sag=RIN_SAG, layer=1, hands_still=True, pose="idle", jacket=jacket), dict(do="fade", to=0.0, time=.35)]


def _coat_to(to, angle, time, wait=False, coat=COAT):
    return dict(do="prop_move", id=coat, to=list(to), angle=round(angle, 3), time=time, wait=wait)


def _wears(jacket):
    return dict(do="pose", id="rin", pose="idle", jacket=jacket)


def _coat_hand(to, time, wait=True, angle=1.2, hand="front"):
    return _reach("rin", to, time=time, angle=angle, wait=wait, grip=True, hand=hand)


def _brush():
    return dict(do="sfx", id="brush_cloth", volume=-18)


def _hold_coat():
    return dict(do="prop_hold", id=COAT, actor="rin", hand="front", point=COLLAR, follow_rotation=False, hang=COAT_MASS)


def takes_coat_off():
    return [
        _reach("rin", FAR_LAPEL, hand="back", time=.4, angle=-1.0, wait=False), _reach("rin", LAPEL, time=.4, angle=-1.0), _pause(.1),
        # 近的這一邊：衣襟往後翻，手往後伸直，袖子滑下來
        _wears(False), _slip(BODY + BODY_FAR + SLEEVE + SLEEVE_FAR, (0, 0)), _brush(),
        _slip(BODY, (-1.4, 1.2), .34, -.01), _slip(SLEEVE, (0, 1.6), .34), _reach("rin", ARM_BACK, time=.36, angle=1.9),
        _slip(BODY, (-3.4, 4.0), .36, -.02), _slip(SLEEVE, (0, 8.0), .36, wait=True),
        _coat_to(AT_BACK, .12, 0, coat=BEHIND), _show(BEHIND), _slip(BODY, (-5.0, 7.0), .26, -.03, z=-9, hide=True), _slip(SLEEVE, (-1.0, 10.0), .12, hide=True), _pause(.26),
        # 遠的那一邊：手收到背後，外套自己滑下去
        _brush(), _reach("rin", FAR_BACK, hand="back", time=.36, angle=1.7, wait=False), _reach("rin", LOW_BACK, time=.36, angle=1.6, wait=False, grip=True),
        _slip(BODY_FAR, (-5.0, 6.0), .3, -.02, hide=True), _slip(SLEEVE_FAR, (0, 4.0), .12, hide=True), _coat_to(LOW_BACK, .18, .36, True, coat=BEHIND),
        _coat_to(LOW_BACK, .18, 0), _show(COAT), _show(BEHIND, False), _hold_coat(), _release("rin", hand="back", time=.4, wait=False),
        # 拎著領子帶到前面，對折披上椅背
        _coat_hand(PASSING, .5), _coat_hand(OVER, .4), _brush(), _coat_hand(LAID, .26, wait=False), _pause(.14),
        _show(ON_CHAIR), dict(do="prop_release", id=COAT), _show(COAT, False), _pause(.22)]


def puts_coat_on():
    return [
        _coat_hand(LAID, .45), _coat_to(LAID, 0, 0), _show(COAT), _hold_coat(), _show(ON_CHAIR, False), _brush(),
        _coat_hand(OVER, .26), _coat_hand(PASSING, .4),
        # 帶到背後，遠的手先伸進袖子
        _reach("rin", FAR_BACK, hand="back", time=.45, angle=1.7, wait=False), _coat_hand(LOW_BACK, .5),
        _coat_to(LOW_BACK, .18, 0, coat=BEHIND), _show(BEHIND), dict(do="prop_release", id=COAT), _show(COAT, False), _brush(),
        _reach("rin", FAR_LAPEL, hand="back", time=.45, angle=-1.0, wait=False), _reach("rin", ARM_BACK, time=.36, angle=1.9, wait=False), _coat_to(AT_BACK, .12, .4, coat=BEHIND), _pause(.24),
        _slip(BODY_FAR, (-4.0, 4.0), 0, -.02), _slip(SLEEVE_FAR, (0, 4.0)), _slip(BODY_FAR, (0, 0), .22), _slip(SLEEVE_FAR, (0, 0), .22, wait=True),
        # 近的手伸進另一邊，衣襟拉回胸前
        _brush(), _slip(SLEEVE, (0, 9.0)), _slip(BODY, (-5.0, 7.0), 0, -.03, z=-9), _slip(SLEEVE, (0, 5.0), .22), _slip(BODY, (-3.4, 4.0), .22, -.02, wait=True), _show(BEHIND, False),
        _slip(BODY, (0, 0), .3, z=4), _slip(SLEEVE, (0, 0), .3, wait=True), _wears(True), _reach("rin", LAPEL, time=.36, angle=-1.0), _pause(.15),
        _release("rin", hand="back", time=.4, wait=False), _release("rin", time=.4)]


def _chair_to(shift, time, wait=False):
    """椅子和披著的外套一起移：shift 0＝平常的位置，負的往後拉。"""
    return [dict(do="prop_move", id="chair_left", to=[round(CHAIR_LEFT_X + shift, 2), CHAIR_Y], time=time, wait=False),
            dict(do="prop_move", id=ON_CHAIR, to=[round(OVER_CHAIR[0] + shift, 2), OVER_CHAIR[1]], time=time, wait=wait)]


def _walk(x, time, wait=True, **more):
    return dict(do="move", id="rin", to=[x, FLOOR], time=time, wait=wait, **more)


CHAIR_GRIP = [40, 6]                                   # 手搭在椅背頂端的哪裡（椅子貼圖的像素）


def sits_down():
    """拉開椅子、繞到前面坐下，椅子跟著帶回桌邊。"""
    return [_reach("rin", CHAIR_GRIP, space="prop", prop="chair_left", time=.3, angle=.9, grip=True), _sound("dinner_chair"),
            *_chair_to(-PULLED, .7), _walk(BEHIND_X, .7, facing=1), _release("rin", time=.3, wait=False), _walk(FRONT_X, 1.15), _pause(.1),
            dict(do="pose", id="rin", **SEATED["rin"]), *_chair_to(0, .6), _pause(.5), _state(ON_CHAIR, "sat"), _pause(.3)]


def stands_up():
    return [_state(ON_CHAIR, "default"), _sound("dinner_chair"), dict(do="pose", id="rin", pose="idle"), _pause(.2), *_chair_to(-PULLED, .5), _pause(.6),
            _walk(BEHIND_X, 1.15), dict(do="face", id="rin", dir=1), _pause(.15), _reach("rin", CHAIR_GRIP, space="prop", prop="chair_left", time=.3, angle=.9, grip=True),
            *_chair_to(0, .7), _walk(STAND_X, .7), _pause(.1)]


def later_meal(stage):
    """之後回來吃飯：桌上是留給她的那一份，她自己坐下來吃完，不說話。"""
    return [*_standing(stage.ident, False, True), _pause(.5), *takes_coat_off(), *sits_down(), *lift_bowl(), *bite("half", clink=True), *bite("low"), _state("dining_table", "less"),
            *bite("empty"), *put_down_bowl(), _release("rin", time=.3, wait=False), _release("rin", hand="back", time=.3), _pause(.2), *stands_up(), *puts_coat_on(), _pause(.4), dict(do="fade", to=1.0, time=.5)]
