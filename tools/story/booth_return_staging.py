"""S14 第214次的笑聲（劇本 SCRIPT_CH02 S14；NE-531 依劇本逐步重排，規則見 design/22-living-scenes/UMBRELLA.md）。

每一步在做什麼：
1. 鷺在市集亭的候位椅上醒來，遠側的手扶著左端扶手；她的裝備袋在身旁的座面上，收起的破傘傘尖著地、靠在長椅右端的立柱外側。
2. 亭機與燈的台詞時她坐著聽；接著借扶手撐起、腳踩穩再站，放開扶手。
3. 她彎腰從座面提起自己的裝備袋（近鏡頭的手），站直，袋子垂在身側，講第一句。
4. 榕伯回嘴時指她一下；圍觀者、凜和榕伯一起笑。
5. 凜往前一步彎腰握住傘柄上端，站直把傘提起來，再往前一步遞到兩人中間；鷺用另一隻手握住傘柄下端（兩隻手都在傘柄上），凜才放手。
6. 鷺把傘直直提在身前，兩人講最後兩句，她大笑，傘跟著手，不離開手。
"""
from math import cos, sin

from build_ch1_story import actor
from medic_transport_staging import BAG, SCALE as TRANSPORT_SCALE, sprite

FLOOR = 292
SCALE = 2.0
SEAT = dict(id="booth_bench_seat", kind="seat", rect=[218, 265, 76, 27], plane="back")
PALM = [75.5, 36.5]
RIN_PALM = [96.5, 37.5]
BAG_GRIP = [38.5, 10.5]
BAG_SCALE = 0.2 * SCALE / TRANSPORT_SCALE

# 收起的破傘（黑色，和收容所那把撐開的是同一把；兩根斷骨收起來看不出來）。
UMBRELLA = "egret_closed_umbrella"
UMBRELLA_ART = "res://art/environment/scene_props/ch2_medic_transport/ch2_medic_transport__closed_umbrella.png"
# 道具資料的世界高 27.58（約身高的 0.48，收起的長傘約 80 公分）；貼圖高 331。
UMBRELLA_SCALE = 27.58 * SCALE / 331.0
UMBRELLA_TIP = [51.0, 322.0]      # 支點：傘尖（貼圖座標）
UMBRELLA_HANDLE = [54.0, 34.0]    # 傘柄上端：凜彎腰握得到的地方
UMBRELLA_NECK = [54.0, 76.0]      # 傘柄下端、傘布上面：留給鷺接手，兩隻手不疊在一起
# 傘尖著地，傘布最寬的地方（傘柄下面）靠著長椅右端的立柱外側（立柱右緣 x≈296）。
UMBRELLA_LEAN = -0.17
UMBRELLA_REST = [309.0, FLOOR - 1.5]

# 鷺坐在左端，遠側的手扶左端扶手；袋子在她右手邊的座面上。
EGRET_SEAT_X = 238
EGRET_SAG = 0.518
LEFT_ARMREST = [221.0, 247.0]
BAG_ON_SEAT = [248.0, 265.0 - 99.0 * BAG_SCALE]
# 拿袋子時往前一步、彎腰；之後提著袋子走到凜面前。
EGRET_PICK_X = 251
BAG_AT_SIDE = [248.0, 232.0]      # quiet 一開始袋子的位置，手馬上接著提
EGRET_STAND = 253
BAG_MASS = [38.0, 62.0]           # 袋子的重心：提著時從手上垂著
BAG_LOAD = 0.3
# 傘只到大腿高，站著拄不到地；鷺用遠側的手把它直直提在身前，握點在身體前緣外、腰的高度，看得到是誰拿著。
UMBRELLA_HELD = [268.0, 225.0]        # 鷺握著傘柄的手

RIN_START = 338
RIN_PICK_X = 322                  # 彎腰拿傘
RIN_GIVE_X = 309                  # 往前一步遞給鷺，之後就站在這裡說話
RIN_GRIP_ANGLE = 1.6
# 凜站直把傘提到兩人中間，傘直直垂著、傘柄下端空出來。
RIN_OFFER = [289.0, 212.0]
RIN_LIFT = [-16.0, -72.0]         # 起身後傘提在身前（相對她的腳底）
EGRET_HOLD_ANGLE = 0.35       # 傘直直垂著，握著它的手接近橫的


def _rotated(point, origin, angle):
    dx = (point[0] - origin[0]) * UMBRELLA_SCALE
    dy = (point[1] - origin[1]) * UMBRELLA_SCALE
    return [dx * cos(angle) - dy * sin(angle), dx * sin(angle) + dy * cos(angle)]


def layers():
    bag = _sprite_bag(BAG_ON_SEAT, "市集亭候位椅座面")
    umbrella = dict(kind="sprite", id=UMBRELLA, path=UMBRELLA_ART, source_width=109,
                    pivot=UMBRELLA_TIP, pos=UMBRELLA_REST, scale=round(UMBRELLA_SCALE, 5), filter="linear",
                    glow=False, depth="back", lighting="physical",
                    support="傘尖著地、靠在候位椅右端立柱外側")
    return (bag, umbrella)


def _sprite_bag(pos, support):
    bag = sprite("equipment_bag", BAG, pos, BAG_SCALE, front=False)
    bag["support"] = support
    return bag


def cast(*, opening):
    egret = actor("egret", "egret", EGRET_SEAT_X if opening else EGRET_STAND, FLOOR, facing=1, scale=SCALE,
                  speaker="egret", weapon="", pose="sit" if opening else "idle",
                  pose_reason="鷺在亭邊復原醒來，先坐著。" if opening else None,
                  pose_support="骨盆落在候位椅座面，雙腳踩地。" if opening else None)
    if opening:
        egret["seat_sag"] = EGRET_SAG
    others = (
        actor("rin", "rin", RIN_START if opening else RIN_GIVE_X, FLOOR, facing=-1, scale=SCALE, speaker="rin", weapon=""),
        actor("banyan", "banyan", 400, FLOOR, facing=-1, scale=SCALE, speaker="banyan", weapon=""),
        actor("resident_side", "resident", 457, FLOOR, facing=-1, scale=SCALE, weapon=""),
        actor("worker_side", "night_worker", 499, FLOOR, facing=-1, scale=SCALE, weapon=""),
    )
    others[-1]["layer"] = 3
    return (egret, *others)


def initial(*, opening):
    if opening:
        return {UMBRELLA: {"angle": UMBRELLA_LEAN, "pos": UMBRELLA_REST}}
    # quiet 分支：鷺已經站在凜面前，遠側的手把傘提在身前、近側的手提著袋子。
    handle = _rotated(UMBRELLA_NECK, UMBRELLA_TIP, 0.0)
    return {UMBRELLA: {"angle": 0.0, "pos": [round(UMBRELLA_HELD[i] - handle[i], 2) for i in range(2)]},
            BAG: {"pos": BAG_AT_SIDE}}


def _reach(actor_id, point, *, prop=None, hand="front", time=0.45, angle=0.0):
    step = dict(do="reach", id=actor_id, hand=hand, to=point, time=time, wait=True,
                contact=RIN_PALM if actor_id == "rin" else PALM, angle=angle)
    if prop:
        step.update(space="prop", prop=prop)
    return step


def _umbrella_hand(point, **fields):
    """鷺用遠側的手握傘柄：看得到手心，四根手指繞到傘柄前面。"""
    step = _reach("egret", point, hand="back", angle=EGRET_HOLD_ANGLE, **fields)
    step.pop("contact")
    return dict(step, grip=True, shape="fist")


def _hold(prop, actor_id, point, hand="front"):
    return dict(do="prop_hold", id=prop, actor=actor_id, hand=hand, point=point, follow_rotation=False)


def _carry_bag(time, wait=True):
    return (dict(do="prop_hold", id=BAG, actor="egret", hand="front", point=BAG_GRIP, hang=BAG_MASS),
            dict(do="reach", id="egret", hand="front", space="carry", load=BAG_LOAD, contact=PALM, time=time, wait=wait))


def _release_hand(actor_id, hand="front", time=0.35):
    return dict(do="reach", id=actor_id, hand=hand, release=True, time=time, wait=True)


def _pose(actor_id, pose, **extra):
    return dict(do="pose", id=actor_id, pose=pose, **extra)


def _wait(seconds):
    return dict(do="wait", time=seconds)


def opening():
    # 醒來時遠側的手已經扶在左端扶手上。
    return (dict(do="sfx", id="beep", volume=-13, jitter=0),
            _reach("egret", LEFT_ARMREST, hand="back", time=0.4))


def rise():
    """借扶手撐起、腳踩穩再站，放開扶手；再往前一步彎腰提起座面上的袋子。"""
    return (
        _wait(0.2), _pose("egret", "idle"), _wait(0.05),         # 坐→站的轉換本身先前傾、腳著地再起身
        _release_hand("egret", "back", time=0.25), _wait(0.7),      # 身體離座時手就離開扶手（扶著不放會搆不到）
        dict(do="move", id="egret", to=[EGRET_PICK_X, FLOOR], time=0.4, pose="walk", then="idle"),
        _pose("egret", "stoop", pose_reason="鷺彎腰拿起放在候位椅座面上的裝備袋。",
              pose_support="雙腳踩地，上身前傾、膝蓋微彎，手到座面高度。"), _wait(0.45),
        _reach("egret", BAG_GRIP, prop=BAG, angle=1.3),
        # 起身的同時手臂放直，袋子從座面提起來垂到身側。
        *_carry_bag(0.6, wait=False), _pose("egret", "idle"), _wait(0.75),
        dict(do="move", id="egret", to=[EGRET_STAND, FLOOR], time=0.8, pose="walk", then="idle"),
    )


def banyan_retort():
    # 榕伯回嘴時朝鷺指一下。
    return (dict(do="gesture", id="banyan", name="point"),)


def return_umbrella():
    """劇本 S14 第 3 拍：凜把傘遞到鷺手邊，鷺接過去。"""
    return (
        dict(do="move", id="rin", to=[RIN_PICK_X, FLOOR], time=0.4, pose="walk", then="idle"),
        _pose("rin", "stoop", pose_reason="凜彎腰拿起靠在候位椅旁邊的傘，傘柄只到大腿高。",
              pose_support="雙腳踩地，上身前傾、膝蓋微彎，手到傘柄的高度。"), _wait(0.45),
        _reach("rin", UMBRELLA_HANDLE, prop=UMBRELLA, angle=RIN_GRIP_ANGLE, time=0.4),
        _hold(UMBRELLA, "rin", UMBRELLA_HANDLE), _wait(0.1),
        # 起身的同時把傘提到身前；傘離開立柱就自己垂直。
        dict(do="prop_move", id=UMBRELLA, angle=0.0, time=0.5, wait=False),
        _pose("rin", "idle"),
        dict(do="reach", id="rin", hand="front", space="actor", to=RIN_LIFT, time=0.6, wait=True,
             contact=RIN_PALM, angle=RIN_GRIP_ANGLE),
        dict(do="move", id="rin", to=[RIN_GIVE_X, FLOOR], time=0.45, pose="walk", then="idle"),
        _reach("rin", RIN_OFFER, time=0.4, angle=RIN_GRIP_ANGLE),
        _umbrella_hand(UMBRELLA_NECK, prop=UMBRELLA), _wait(0.3),
        dict(do="prop_release", id=UMBRELLA),                                    # 兩隻手都在傘柄上的那一刻
        _hold(UMBRELLA, "egret", UMBRELLA_NECK, "back"),
        _release_hand("rin"),
        _umbrella_hand(UMBRELLA_HELD, time=0.5), _wait(0.4),
    )


def resume_equipment():
    return (_umbrella_hand(UMBRELLA_NECK, prop=UMBRELLA, time=0.0),
            _hold(UMBRELLA, "egret", UMBRELLA_NECK, "back"),
            _reach("egret", BAG_GRIP, prop=BAG, time=0.0),
            *_carry_bag(0.0))


def laugh(*actors, duration):
    return (*(_pose(actor_id, "idle", loop="booth_laugh") for actor_id in actors),
            _wait(duration),
            *(_pose(actor_id, "idle", loop="") for actor_id in actors))
