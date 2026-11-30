"""S14: 鷺在電話亭候位椅起身，從凜手上接回 S13 搬送的破傘，並從長椅拿回裝備袋（NE-531 依劇本重排）。"""
from math import cos, sin

from build_ch1_story import actor
from medic_transport_staging import BAG, SCALE as TRANSPORT_SCALE, UMBRELLA, sprite

FLOOR = 292
SCALE = 2.0
SEAT = dict(id="booth_bench_seat", kind="seat", rect=[218, 265, 76, 27], plane="back")
PALM = [75.5, 36.5]
RIN_PALM = [96.5, 37.5]
BAG_GRIP = [38.5, 10.5]
BAG_SCALE = 0.2 * SCALE / TRANSPORT_SCALE
# NE-531：傘照真人的比例與拿法重做（設計見 design/22-living-scenes/UMBRELLA.md）。
# 傘面寬約是身高的 0.62（傘徑約 1 公尺、人約 1.7 公尺）；這張破傘的貼圖寬 364，演員站高約 116。
UMBRELLA_BOOTH_SCALE = 0.198
# 握點（貼圖座標）：凜握在傘柄上方的傘桿，交接時鷺握住下面的傘柄。
RIN_GRIP = [177.5, 212.0]
EGRET_GRIP = [177.5, 236.0]
# 傘桿直立：傘面中心就在手的正上方。手在胸口到下巴之間，傘緣在頭頂附近（凜頭頂 y≈175、鷺頭頂 y≈171）。
UMBRELLA_TILT = 0.0
RIN_HOLD = [309.0, 197.0]
# 遞給比較高的鷺時凜把傘舉高，傘緣先越過鷺的頭頂，鷺的手才握得到下面的傘柄。
RIN_OFFER = [302.0, 194.0]
EGRET_HOLD = [286.0, 199.0]
# 裝備袋：凜和破傘一起帶過來，放在候位椅右端的扶手上（扶手頂 y≈245）。
BAG_ON_ARMREST = [283.0, 245.0 - 99.0 * BAG_SCALE]
# 鷺用靠鏡頭這側的手提著袋子垂在身側（拿著的道具畫在那隻手下面，所以在腿前面看得到）；
# 傘用遠側的手撐，傘面畫在頭後面，側面看就是頭在傘下。
BAG_IN_HAND = [279.0, 229.0]
# 鷺站到扶手旁、凜的面前：伸手拿得到扶手上的袋子，也接得到凜遞過來的傘。
EGRET_STAND = 280
UMBRELLA_ANGLE = UMBRELLA_TILT
UMBRELLA_IN_HAND = EGRET_HOLD


def layers():
    # 放在扶手上時在演員後面（長椅那一層）；拿起來以後跟著手的前後。
    bag = sprite("equipment_bag", BAG, BAG_ON_ARMREST, BAG_SCALE, front=False)
    bag["support"] = "市集亭候位椅右端扶手"
    # 破傘一開始在凜手上（她從收容所一路帶過來，劇本 S14：把傘遞到鷺手邊）。
    # 傘預設藏起來：只有把傘交到某個人手上的過場才讓它出現，別的過場用這個舞台時不會有一把飄在半空的傘。
    return (bag, sprite("broken_umbrella", UMBRELLA, RIN_HOLD, UMBRELLA_BOOTH_SCALE, visible=False,
                        pivot=RIN_GRIP, support="凜的手（握傘桿）"))


def cast(*, opening):
    # NE-530：坐在候位長椅上，臀部在座面內（原本坐在左端外緣）。
    egret = actor("egret", "egret", 241 if opening else EGRET_STAND, FLOOR, facing=1, scale=SCALE,
                  speaker="egret", weapon="", pose="sit" if opening else "idle",
                  pose_reason="鷺復原後先在亭邊坐穩。" if opening else None,
                  pose_support="骨盆落在候位椅座面，雙腳踩地。" if opening else None)
    if opening:
        egret["seat_sag"] = 0.498
    others = (
        actor("rin", "rin", 314, FLOOR, facing=-1, scale=SCALE, speaker="rin", weapon=""),
        actor("banyan", "banyan", 400, FLOOR, facing=-1, scale=SCALE, speaker="banyan", weapon=""),
        actor("resident_side", "resident", 457, FLOOR, facing=-1, scale=SCALE, weapon=""),
        actor("worker_side", "night_worker", 499, FLOOR, facing=-1, scale=SCALE, weapon=""),
    )
    # 兩位旁觀者在各自位置旁觀，動作範圍不相交。
    others[-1]["layer"] = 3
    return (egret, *others)


def initial(*, opening):
    if opening:
        return {UMBRELLA: {"angle": UMBRELLA_TILT, "pos": RIN_HOLD, "visible": True}}
    # quiet 分支：鷺已經撐著傘、提著袋子。傘的支點在鷺的握點。
    umbrella = {"angle": UMBRELLA_TILT, "pos": _pivot_shift(EGRET_HOLD, EGRET_GRIP), "visible": True}
    bag_pos = [coord - grip * BAG_SCALE for coord, grip in zip(BAG_IN_HAND, BAG_GRIP)]
    return {UMBRELLA: umbrella, BAG: {"pos": bag_pos}}


def _pivot_shift(hand, grip):
    """傘的支點在凜的握點；讓另一個握點落在 hand 時，支點應該在哪裡（照傘的傾角旋轉）。"""
    dy = (RIN_GRIP[1] - grip[1]) * UMBRELLA_BOOTH_SCALE
    return [round(hand[0] - dy * sin(UMBRELLA_TILT), 2), round(hand[1] + dy * cos(UMBRELLA_TILT), 2)]


def _egret_reach(point, *, prop=None, hand="front", time=0.45):
    step = dict(do="reach", id="egret", hand=hand, to=point, time=time, wait=True,
                contact=PALM, angle=0)
    if prop:
        step.update(space="prop", prop=prop)
    return step


def _hold(prop, actor_id, point, hand="front"):
    return dict(do="prop_hold", id=prop, actor=actor_id, hand=hand,
                point=point, follow_rotation=False)


def _release_hand(actor_id, hand="front"):
    return dict(do="reach", id=actor_id, hand=hand, release=True, time=0.35, wait=True)


def _wait(seconds):
    return dict(do="wait", time=seconds)


def opening():
    # 凜撐著鷺的破傘站在亭邊，鷺的裝備袋放在扶手上；鷺在候位椅上醒來。
    return (_rin_reach(RIN_GRIP, prop=UMBRELLA, time=0.05), _hold(UMBRELLA, "rin", RIN_GRIP),
            dict(do="sfx", id="beep", volume=-13, jitter=0))


def _rin_reach(point, *, prop=None, time=0.45):
    step = dict(do="reach", id="rin", hand="front", to=point, time=time, wait=True, contact=RIN_PALM, angle=0)
    if prop:
        step.update(space="prop", prop=prop)
    return step


def rise():
    # 腳踩穩再站；站好後走到凜面前。
    return (_wait(0.2), dict(do="pose", id="egret", pose="idle"), _wait(0.86),
            dict(do="move", id="egret", to=[EGRET_STAND, FLOOR], time=0.9, pose="walk", then="idle"))


def return_equipment():
    """劇本 S14 第 3 拍：凜把傘遞到鷺手邊，鷺接過來自己撐，再從扶手提起自己的裝備袋。"""
    return (
        _rin_reach(RIN_OFFER, time=0.5),                                     # 凜把傘舉高遞過去
        _egret_reach(EGRET_GRIP, prop=UMBRELLA, hand="back"), _wait(0.25),   # 鷺握住傘柄（在凜的手下面）
        dict(do="prop_release", id=UMBRELLA),
        _hold(UMBRELLA, "egret", EGRET_GRIP, "back"),
        _release_hand("rin"),                                                 # 凜放手
        _egret_reach(EGRET_HOLD, hand="back", time=0.5),                      # 鷺把傘撐到自己頭上
        _egret_reach(BAG_GRIP, prop=BAG),                                     # 另一隻手提起扶手上的袋子
        _hold(BAG, "egret", BAG_GRIP),
        _egret_reach(BAG_IN_HAND, time=0.4), _wait(0.6),
    )


def resume_equipment():
    return (_egret_reach(EGRET_GRIP, prop=UMBRELLA, hand="back", time=0.1),
            _hold(UMBRELLA, "egret", EGRET_GRIP, "back"),
            _egret_reach(BAG_GRIP, prop=BAG, time=0.1),
            _hold(BAG, "egret", BAG_GRIP))


def laugh(*actors, duration):
    return (*(dict(do="pose", id=actor_id, pose="idle", loop="booth_laugh") for actor_id in actors),
            _wait(duration),
            *(dict(do="pose", id=actor_id, pose="idle", loop="") for actor_id in actors))
