"""第一章的晚飯（NE-683）：凜和老K坐在當舖廚房的餐桌兩邊吃飯，晴岸和保單的話在桌上說。

廚房、餐桌和椅子的位置在 kitchen_level.py；坐深和第三章早飯是同一張餐桌量出來的（seat_contact_scan）。
凜一隻手把碗端到下巴前面，另一隻手拿筷子把飯撥進嘴裡：手在臉的右邊和下面，不擋臉。碗和筷子都跟著她的頭走，吃的時候頭動了也對得上。
飯碗有四種份量（full、half、low、empty），每吃一口換一次。
"""
from __future__ import annotations

from math import cos, pi, sin

from kitchen_level import BOWL_SCALE, FLOOR, PARTS, SCALE, TABLE_SLOT, TABLE_TOP, Kitchen, kitchen_stage
from meal_staging import ATLAS, GRIP, LIPS, TIP
from stage_model import standing_shot

STAGE_ID = "ch1_pawnshop_dinner"
KITCHEN = Kitchen("ch1_dawn_kitchen")
SHOT = standing_shot(FLOOR, 256, 1.5)
RIN_X, RIN_SAG = 204, 0.531
K_X, K_SAG = 306, 0.383
SEATED = {
    "rin": dict(pose="sit", pose_reason="回家吃晚飯，坐在有靠背的餐椅上。", pose_support="左邊那張餐椅的椅面，背靠椅背；雙腳落在廚房地板。"),
    "k": dict(pose="sit", pose_reason="和凜隔著餐桌一起吃。", pose_support="右邊那張餐椅的椅面，背靠椅背；雙腳落在廚房地板。"),
}
# 飯碗的貼圖像素（paint_rice_bowl.py）
BOWL_PX = BOWL_SCALE / 2
BOWL_FOOT, BOWL_MOUTH, BOWL_HELD = (56, 80), (56, 40), (52, 79)
RIN_BOWL, K_BOWL = [228.0, TABLE_TOP + 1], [283.0, TABLE_TOP + 1]
STICKS_PX = .0125 * SCALE / 1.7
STICKS = (TIP[0] - GRIP[0]) * STICKS_PX           # 手握的地方到筷子尖
EAT, DIP = pi - .3, pi - .62                      # 筷子尖在嘴邊、在碗裡時筷子的方向
K_DIP = pi - .75


def _bowl(ident, pos):
    states = {name: dict(path=f"{PARTS}rice_bowl_{name}.png") for name in ("half", "low", "empty")}
    return dict(kind="sprite", id=ident, path=f"{PARTS}rice_bowl_full.png", pos=list(pos), pivot=list(BOWL_FOOT), scale=round(BOWL_PX, 5),
                source_width=112, filter="linear", support="放在餐桌上", actor_slot=TABLE_SLOT, states=states)


def _sticks(ident, tip, angle):
    grip = _grip_at(tip, angle)
    return dict(kind="sprite", id=ident, path=ATLAS, support="擱在飯碗的碗緣上", pos=grip, region=[40, 444, 1088, 116], pivot=[270, 37],
                scale=round(STICKS_PX, 5), source_width=1536, filter="linear", angle=round(angle, 3), actor_slot=TABLE_SLOT)


def _grip_at(tip, angle):
    return [round(tip[0] - STICKS * cos(angle), 2), round(tip[1] - STICKS * sin(angle), 2)]


def _mouth(bowl):
    """放在桌上的碗，碗口中間在舞台的哪裡。"""
    return bowl[0], bowl[1] + (BOWL_MOUTH[1] - BOWL_FOOT[1]) * BOWL_PX


STAGE = kitchen_stage(STAGE_ID, [*KITCHEN.layers(), _bowl("rin_bowl", RIN_BOWL), _bowl("k_bowl", K_BOWL),
                                 _sticks("meal_chopsticks", (_mouth(RIN_BOWL)[0] - 3, _mouth(RIN_BOWL)[1] - 1), pi - .12),
                                 _sticks("k_chopsticks", (_mouth(K_BOWL)[0] + 3, _mouth(K_BOWL)[1] - 1), .12)],
                      dict(x=SHOT[0], y=SHOT[1], zoom=SHOT[2]))


def _reach(who, to, *, hand="front", time=.35, angle=0.0, wait=True, **space):
    return dict(do="reach", id=who, hand=hand, to=[round(v, 2) for v in to], time=time, angle=round(angle, 3), wait=wait, **space)


def _at_lips(offset, **more):
    """手跟著嘴的位置走：offset 是手離嘴多遠（舞台像素）。"""
    return _reach("rin", LIPS, space="part", target_actor="rin", part="head", offset=[round(v, 2) for v in offset], **more)


def _hold(who, prop, point, hand="front"):
    return dict(do="prop_hold", id=prop, actor=who, hand=hand, point=list(point), follow_rotation=False)


def _turn(prop, angle, time):
    return dict(do="prop_move", id=prop, angle=round(angle, 3), time=time, wait=False)


BOWL_AT, BOWL_LIPS = (8.5, 4.5), (6.5, .5)    # 碗口中間離嘴多遠：端著的時候、碗緣靠到嘴邊的時候


def _under(bowl):
    """碗口在 bowl 時，托著碗底的手離嘴多遠。"""
    return tuple(bowl[i] + (BOWL_HELD[i] - BOWL_MOUTH[i]) * BOWL_PX for i in (0, 1))


PALM_UP = -.15            # 手掌朝上托著碗
EAT_HAND = (-STICKS * cos(EAT), -STICKS * sin(EAT))
DIP_HAND = (BOWL_AT[0] - STICKS * cos(DIP), BOWL_AT[1] - 1 - STICKS * sin(DIP))


def lift_bowl(time=.4):
    """遠的那隻手端碗，近的那隻手拿起筷子。"""
    return [
        _reach("rin", BOWL_HELD, hand="back", space="prop", prop="rin_bowl", time=time, wait=False),
        _reach("rin", GRIP, space="prop", prop="meal_chopsticks", time=time, grip=True),
        dict(_hold("rin", "rin_bowl", BOWL_HELD, "back"), over_hand=True), _hold("rin", "meal_chopsticks", GRIP),
        _turn("meal_chopsticks", DIP, time),
        _at_lips(_under(BOWL_AT), hand="back", time=time, angle=PALM_UP, wait=False), _at_lips(DIP_HAND, time=time, angle=-1.0),
    ]


def bite(left, time=.28):
    """從碗裡撥一口飯到嘴裡；left 是吃完這口剩多少。"""
    return [_turn("meal_chopsticks", EAT, time), _at_lips(_under(BOWL_LIPS), hand="back", time=time, angle=PALM_UP, wait=False), _at_lips(EAT_HAND, time=time, angle=-1.0), dict(do="prop", id="rin_bowl", state=left),
            dict(do="wait", time=.18), _turn("meal_chopsticks", DIP, time), _at_lips(_under(BOWL_AT), hand="back", time=time, angle=PALM_UP, wait=False), _at_lips(DIP_HAND, time=time, angle=-1.0)]


def cast(fade):
    def person(ident, kind, x, facing, sag, layer):
        return dict(do="actor", id=ident, kind=kind, speaker=kind, pos=[x, FLOOR], facing=facing, scale=SCALE, weapon="", seat_sag=sag,
                    layer=layer, hands_still=True, **SEATED[ident])
    return [dict(do="scene", id=STAGE_ID, pos=[SHOT[0], SHOT[1]], zoom=SHOT[2], fade=fade),
            person("rin", "rin", RIN_X, 1, RIN_SAG, 1), person("k", "old_k", K_X, -1, K_SAG, 0)]


def k_holds_sticks(time=.35):
    tip = _mouth(K_BOWL)
    return [_reach("k", GRIP, space="prop", prop="k_chopsticks", time=time), _hold("k", "k_chopsticks", GRIP), _turn("k_chopsticks", K_DIP, time),
            _reach("k", _grip_at((tip[0], tip[1] - 1), K_DIP), time=time, angle=pi + .9)]
