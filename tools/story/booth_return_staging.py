"""S14 第214次的笑聲（劇本 SCRIPT_CH02 S14；NE-531 依劇本逐步重排，規則見 design/22-living-scenes/UMBRELLA.md）。

每一步在做什麼：
1. 鷺在市集亭的候位椅上醒來，遠側的手扶著左端扶手；她的裝備袋在身旁的座面上，收起的破傘立在長椅右端、靠著扶手。
2. 亭機與燈的台詞時她坐著聽；接著借扶手撐起、腳踩穩再站，放開扶手。
3. 她彎腰從座面提起自己的裝備袋（近鏡頭的手），站直，講第一句。
4. 榕伯回嘴時指她一下；圍觀者、凜和榕伯一起笑。
5. 凜走到長椅右端彎腰，握住傘身中段拿起破傘，轉手把傘柄朝鷺遞過去；鷺用另一隻手握住傘柄（兩隻手都在傘上），凜才放手。
6. 鷺把收著的傘垂在身側，兩人講最後兩句，她大笑。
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
UMBRELLA_HANDLE = [54.0, 50.0]    # 傘柄
UMBRELLA_MIDDLE = [54.0, 178.0]   # 傘身中段
# 傘尖立在候位椅右端的座面上，上段靠著右端扶手內側（扶手在 x≈294、頂 y≈244）：傘身中段在腰的高度，彎腰就拿得到。
UMBRELLA_LEAN = 0.28
UMBRELLA_REST = [287.0, 265.0]
# 拿著的傘跟著手腕轉：凜轉手把傘柄朝鷺（傘往左斜），鷺垂下時轉回直的。
RIN_PICK_ANGLE = 3.14159
RIN_TURN = -0.58
EGRET_TAKE_ANGLE = 0.0
# 傘垂在身側時鷺手腕的角度（接過來時的角度再轉回傘的斜度）。
EGRET_SIDE_ANGLE = EGRET_TAKE_ANGLE - (UMBRELLA_LEAN + RIN_TURN)

# 鷺坐在左端，遠側的手扶左端扶手；袋子在她右手邊的座面上。
EGRET_SEAT_X = 238
EGRET_SAG = 0.498
LEFT_ARMREST = [221.0, 247.0]
BAG_ON_SEAT = [248.0, 265.0 - 99.0 * BAG_SCALE]
# 拿袋子時往前一步、彎腰；之後提著袋子走到凜面前。
EGRET_PICK_X = 251
EGRET_STAND = 253
# 近鏡頭的手提袋子（拿著的道具畫在那隻手下面，在腿前看得到）；手肘微彎才在手臂長度內。
BAG_IN_HAND = [252.0, 228.0]
# 遠側的手提傘柄，傘垂在身側、傘尖離地一點。
# NE-531：遠側的手垂在腰側時會被自己的骨盆與外套擋住（看不出有人拿著傘），握點放到身體前緣外、腰的高度。
UMBRELLA_AT_SIDE = [269.0, 226.0]

RIN_START = 321
# 凜走到長椅右端旁、彎腰拿傘。
RIN_PICK_X = 306
# 凜站起來把傘柄朝鷺遞出去：手在胸前，傘柄在上方、朝鷺那側。
RIN_OFFER = [289.0, 216.0]  # 往鷺那邊多伸一點，鷺接的手伸出自己身體外（NE-531）


def _rotated(point, origin, angle):
    dx = (point[0] - origin[0]) * UMBRELLA_SCALE
    dy = (point[1] - origin[1]) * UMBRELLA_SCALE
    return [dx * cos(angle) - dy * sin(angle), dx * sin(angle) + dy * cos(angle)]


def _tip_for(point, at, angle):
    """傘轉 angle、傘上的 point（貼圖座標）要落在舞台座標 at 時，支點（傘尖）在哪裡。"""
    offset = _rotated(point, UMBRELLA_TIP, angle)
    return [round(at[0] - offset[0], 2), round(at[1] - offset[1], 2)]


def layers():
    bag = _sprite_bag(BAG_ON_SEAT, "市集亭候位椅座面")
    umbrella = dict(kind="sprite", id=UMBRELLA, path=UMBRELLA_ART, source_width=109,
                    pivot=UMBRELLA_TIP, pos=UMBRELLA_REST, scale=round(UMBRELLA_SCALE, 5), filter="linear",
                    glow=False, depth="back", lighting="physical",
                    support="傘尖著地、斜靠在候位椅右端扶手外側")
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
        actor("rin", "rin", RIN_START, FLOOR, facing=-1, scale=SCALE, speaker="rin", weapon=""),
        actor("banyan", "banyan", 400, FLOOR, facing=-1, scale=SCALE, speaker="banyan", weapon=""),
        actor("resident_side", "resident", 457, FLOOR, facing=-1, scale=SCALE, weapon=""),
        actor("worker_side", "night_worker", 499, FLOOR, facing=-1, scale=SCALE, weapon=""),
    )
    others[-1]["layer"] = 3
    return (egret, *others)


def initial(*, opening):
    if opening:
        return {UMBRELLA: {"angle": UMBRELLA_LEAN, "pos": UMBRELLA_REST}}
    # quiet 分支：鷺已經站在凜面前，遠側的手提著收起的傘、近側的手提著袋子。
    bag_pos = [coord - grip * BAG_SCALE for coord, grip in zip(BAG_IN_HAND, BAG_GRIP)]
    return {UMBRELLA: {"angle": 0.0, "pos": _tip_for(UMBRELLA_HANDLE, UMBRELLA_AT_SIDE, 0.0)},
            BAG: {"pos": [round(v, 2) for v in bag_pos]}}


def _reach(actor_id, point, *, prop=None, hand="front", time=0.45, angle=0.0):
    step = dict(do="reach", id=actor_id, hand=hand, to=point, time=time, wait=True,
                contact=RIN_PALM if actor_id == "rin" else PALM, angle=angle)
    if prop:
        step.update(space="prop", prop=prop)
    return step


def _hold(prop, actor_id, point, hand="front", follow=False):
    return dict(do="prop_hold", id=prop, actor=actor_id, hand=hand, point=point, follow_rotation=follow)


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
        _reach("egret", BAG_GRIP, prop=BAG, angle=1.3), _hold(BAG, "egret", BAG_GRIP),
        # 起身的同時把袋子提到身側（手留在座面高度，站直就搆不到）。
        dict(_reach("egret", BAG_IN_HAND, time=0.4), wait=False), _pose("egret", "idle"), _wait(0.75),
        dict(do="move", id="egret", to=[EGRET_STAND, FLOOR], time=0.8, pose="walk", then="idle"),
    )


def banyan_retort():
    # 榕伯回嘴時朝鷺指一下。
    return (dict(do="gesture", id="banyan", name="point"),)


def return_umbrella():
    """劇本 S14 第 3 拍：凜把傘遞到鷺手邊，鷺接過去。"""
    return (
        dict(do="move", id="rin", to=[RIN_PICK_X, FLOOR], time=0.5, pose="walk", then="idle"),
        _pose("rin", "stoop", pose_reason="凜彎腰拿起立在長椅右端的破傘（過場的彎腰，不是戰鬥跪姿）。",
              pose_support="雙腳踩地，上身前傾、膝蓋微彎，手到傘身中段的高度。"), _wait(0.45),
        _reach("rin", UMBRELLA_MIDDLE, prop=UMBRELLA, angle=RIN_PICK_ANGLE),
        _hold(UMBRELLA, "rin", UMBRELLA_MIDDLE, follow=True),
        # 起身的同時把傘往鷺遞、轉手讓傘柄朝她（手一直在控制角度，傘不會跟著姿勢亂轉）。
        dict(_reach("rin", RIN_OFFER, time=0.7, angle=RIN_PICK_ANGLE + RIN_TURN), wait=False),
        _pose("rin", "idle"), _wait(0.9),
        _reach("egret", UMBRELLA_HANDLE, prop=UMBRELLA, hand="back", angle=EGRET_TAKE_ANGLE), _wait(0.3),
        dict(do="prop_release", id=UMBRELLA),                                    # 兩隻手都在傘上的那一刻
        _hold(UMBRELLA, "egret", UMBRELLA_HANDLE, "back", follow=True),
        _release_hand("rin"),
        _reach("egret", UMBRELLA_AT_SIDE, hand="back", time=0.5, angle=EGRET_SIDE_ANGLE),  # 傘垂在身側、轉回直的
        # 垂直以後改成不跟手腕轉的握法：講話、笑的時候手臂會動，傘仍然直直垂著。
        dict(do="prop_release", id=UMBRELLA), _hold(UMBRELLA, "egret", UMBRELLA_HANDLE, "back"), _wait(0.5),
    )


def resume_equipment():
    return (_reach("egret", UMBRELLA_HANDLE, prop=UMBRELLA, hand="back", time=0.1, angle=EGRET_SIDE_ANGLE),
            _hold(UMBRELLA, "egret", UMBRELLA_HANDLE, "back"),
            _reach("egret", BAG_GRIP, prop=BAG, time=0.1),
            _hold(BAG, "egret", BAG_GRIP))


def laugh(*actors, duration):
    return (*(_pose(actor_id, "idle", loop="booth_laugh") for actor_id in actors),
            _wait(duration),
            *(_pose(actor_id, "idle", loop="") for actor_id in actors))
