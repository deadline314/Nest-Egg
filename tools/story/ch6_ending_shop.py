"""第六章結尾的後兩段（ST-92），在當舖。

第二段只講一件事：老K不認得眼前的人是凜。她把自己的外套蓋在他身上，他把外套拿下來、摺好、推遠，說那是「我們家凜的」。
第三段只講一件事：凜留下來。她坐到他旁邊，兩個人一起看著前門等；最後他把外套分一半給她蓋。
外套是單獨一件擺設（rin_coat），四張圖同一個比例；這裡的凜都沒有穿外套（COUNTER_DONE 一定成立）。
舞台、站位和擺設沿用跌坐那一場（ch6_counter_fall.py），前門在畫面右邊。
"""
from __future__ import annotations

from math import cos, sin

from build_ch1_story import cam, face, fade, letterbox, move, sfx, stage, wait
from ch1_closure import flag, say
import ch6_counter_fall as counter
from ch6_pawnshop_night import COUNTER_DONE
from ch6_roof_story import END

COAT, HELD, DRAPED, FOLDED, SHARED = "rin_coat", "default", "draped", "folded", "shared"
FLOOR, SCALE = counter.FLOOR, counter.SCALE
K_X = counter.K_DOWN
RIN_STOP, RIN_NEAR, RIN_BESIDE = 420.0, 354.0, 371.0     # 她先停在他面前，靠過去蓋外套；之後坐在他旁邊，比他離鏡頭遠一點
LIFTED = [336.0, 228.0]                 # 她雙膝跪著，把外套提在兩個人中間
TOWARD_HIM = 2.2                        # 手掌朝他、略往下；不寫方向會變成朝她自己背後，手腕轉不過去
ON_BACK = [counter.COAT_ON_BACK[0] - 3.0, counter.COAT_ON_BACK[1] + 8.0]   # 領口在脖子下面，不擋他的嘴
SHOULDER = [322.0, 246.0]               # 外套蓋上去時她的手到的地方
CHEST = [334.0, 248.0]                  # 他把外套拿到胸前。他坐著時肩膀在 (308, 244)，手只伸得到前面 35 單位
LAP = [336.0, 250.0]                    # 腿上，摺好的外套
AWAY = [330.0, 248.0]                   # 推遠：往自己懷裡收
HIS_KNEE, HER_LAP = [342.0, 255.0], [383.0, 262.0]      # 兩個人合蓋：他的手捏著搭在自己膝蓋上的那一頭，她的手壓在自己腿上
RIN_ARM = ["arm_front_upper", "arm_front_lower", "hand_front"]
SHOT_COVER = dict(x=372.0, y=226.0, zoom=2.1)
SHOT_SLEEVE = dict(x=340.0, y=244.0, zoom=3.0)
SHOT_LAP = dict(x=340.0, y=262.0, zoom=4.6)
SHOT_BESIDE = dict(x=372.0, y=226.0, zoom=1.9)
SHOT_DOOR = dict(x=590.0, y=189.0, zoom=1.08)     # 下緣剛好到店面照片的邊
RIN_SIT = dict(pose_reason="在老K旁邊的地板上坐下來，陪他等。", pose_support="跪坐在店裡的地板上，兩膝與腳背著地，臀部坐在腳跟上。")
ROOF_WORDS = {
    "cut_before": "後來她兒子有來。",
    "cut_after": "她兒子就坐在旁邊，她還在問他幾點下班。",
    "refused": "她兒子後來不上班了，坐在旁邊陪她等。",
}


def _coat(state: str, at=None, time: float = 0.0, angle: float = 0.0) -> tuple[dict, ...]:
    """換樣子；at 是圖上的握點要落在哪裡，angle 是繞著握點轉多少。"""
    steps = (dict(do="prop", id=COAT, state=state),)
    if at is None:
        return steps
    grip, s = counter.COAT_GRIPS[state], counter.COAT_SCALE
    away = [(grip[0] * cos(angle) - grip[1] * sin(angle)) * s, (grip[0] * sin(angle) + grip[1] * cos(angle)) * s]
    return (*steps, dict(do="prop_move", id=COAT, to=[round(at[0] - away[0], 1), round(at[1] - away[1], 1)], angle=angle, time=time, wait=time > 0))


def _hold(who: str, state: str) -> dict:
    return dict(do="prop_hold", id=COAT, actor=who, hand="front", point=counter.COAT_GRIPS[state], follow_rotation=False)


def _rin(x: float, facing: int, **extra) -> dict:
    return {**counter._rin(x, facing, **extra), "jacket_off_flag": COUNTER_DONE}


def _seated(shot: dict) -> tuple[dict, ...]:
    """老K坐在櫃台右端，凳子和抹布在跌倒之後的位置。"""
    return (
        stage(counter.STAGE_ID, shot["x"], shot["y"], zoom=shot["zoom"], fade_in=0.0, feet=counter.FEET),
        counter._stool(), *counter._rag(counter.rag_art.USED, counter.RAG_FLOOR),
        {**counter._k(K_X, 1, pose="slump", pose_reason=counter.SIT_REASON, pose_support=counter.SIT_SUPPORT), "layer": 1},
    )


def _show(state: str, at) -> tuple[dict, ...]:
    return (dict(do="prop_visible", id=COAT, visible=True), *_coat(state, at))


def _kneeling(x: float = counter.RIN_KNEEL) -> dict:
    return _rin(x, -1, layer=0, pose="kneel_both", pose_reason="跪到老K跟前，幫他蓋外套。",
                pose_support="兩膝與腳背在店裡的地板上，臀部坐在腳跟上。")


def _sitting() -> dict:
    return _rin(RIN_BESIDE, 1, layer=0, pose="kneel_both", **RIN_SIT)


def coat_steps() -> tuple[dict, ...]:
    return (
        # 店裡只剩他們兩個；她走過來
        *_seated(counter.SHOT_SHOP), {**counter._rin(counter.RIN_START, -1), "layer": 0}, letterbox(), fade(0.0, 1.2), wait(0.8),
        move("rin", RIN_STOP, FLOOR, t=2.0), wait(0.6),
        # 蓋上去
        *_seated(SHOT_COVER), _kneeling(RIN_NEAR), *_show(HELD, LIFTED),
        dict(do="reach", id="rin", hand="front", space="prop", prop=COAT, to=counter.COAT_GRIPS[HELD], time=0.0, wait=True, angle=TOWARD_HIM, contact=counter.RIN_PALM),
        _hold("rin", HELD), wait(0.5),
        counter._reach("rin", SHOULDER, 0.9, angle=TOWARD_HIM), dict(do="prop_release", id=COAT), *_coat(DRAPED, ON_BACK),
        sfx("brush_cloth", -18), wait(0.3), counter._let_go("rin", 0.6), wait(0.9),
        # 他摸到袖子，把外套拿下來，拍掉灰。她已經退回去跪好，不然他的手會伸到她臉上
        *_seated(SHOT_SLEEVE), _kneeling(), *_show(DRAPED, ON_BACK), wait(0.5),
        counter._reach("k", CHEST, 0.9), wait(0.9),
        *_coat(HELD, CHEST), _hold("k", HELD), sfx("brush_cloth", -16),
        counter._reach("k", [CHEST[0] + 4.0, CHEST[1] - 4.0], 0.5), wait(0.4),
        *(step for _ in range(2) for step in (
            dict(do="reach", id="k", hand="back", to=[CHEST[0] + 2.0, CHEST[1] + 14.0], time=0.22, wait=True), sfx("brush_cloth", -22),
            dict(do="reach", id="k", hand="back", to=[CHEST[0] - 4.0, CHEST[1] + 6.0], time=0.22, wait=True))),
        wait(0.2),
        # 已經摺好放在腿上；他把摺痕撫平，用手壓著
        *_seated(SHOT_LAP), *_show(FOLDED, LAP), counter._reach("k", [LAP[0] - 6.0, LAP[1] - 5.0], 0.0), wait(0.4), sfx("brush_cloth", -18),
        counter._reach("k", [LAP[0] + 5.0, LAP[1] - 5.0], 0.5), counter._reach("k", [LAP[0], LAP[1] - 4.0], 0.4), wait(0.9),
        # 她伸手，他把外套收回自己懷裡
        *_seated(SHOT_COVER), _kneeling(), *_show(FOLDED, LAP), counter._reach("k", [LAP[0], LAP[1] - 4.0], 0.0), wait(0.5),
        dict(counter._reach("rin", [LAP[0] + 10.0, LAP[1] - 5.0], 0.8), wait=False), wait(0.4),
        counter._look_up(), wait(0.5),
        dict(counter._reach("k", [AWAY[0], AWAY[1] - 4.0], 0.5), wait=False), *_coat(FOLDED, AWAY, 0.5), wait(0.3),
        say("old_k", "這件不能穿喔，這是我們家凜的。"), wait(2.2),
        counter._let_go("rin", 1.0), wait(1.0),
    )


def stay_steps() -> tuple[dict, ...]:
    return (
        # 她已經坐到他旁邊，兩個人都看著前門
        *_seated(SHOT_BESIDE), *_show(FOLDED, AWAY), counter._reach("k", [AWAY[0], AWAY[1] - 4.0], 0.0),
        _sitting(), wait(2.0),
        say("old_k", "妳不用回家嗎？"), wait(0.8),
        say("rin", "不用，我在這裡陪你等。"), wait(1.0),
        say("old_k", "她今天怎麼這麼晚。"), wait(1.0),
        *(dict(do="branch", when=flag(END, end), steps=[say("rin", "今天有一個阿姨也在等她兒子。"), say("rin", words)])
          for end, words in ROOF_WORDS.items()),
        wait(0.6), dict(do="gesture", id="k", name="nod"), wait(1.6),
        # 外套分她一半：先看他的手把摺好的外套往她那邊推，再看兩個人腿上蓋著同一件
        *_seated(SHOT_LAP), _sitting(), *_show(FOLDED, AWAY), counter._reach("k", [AWAY[0], AWAY[1] - 4.0], 0.0), wait(0.6), sfx("brush_cloth", -18),
        dict(counter._reach("k", [LAP[0] + 4.0, LAP[1] - 2.0], 0.9), wait=False), *_coat(FOLDED, [LAP[0] + 4.0, LAP[1] + 2.0], 0.9), wait(0.3),
        *_seated(SHOT_BESIDE), _sitting(), *_show(SHARED, HIS_KNEE),
        counter._reach("k", HIS_KNEE, 0.0), _hold("k", SHARED),      # 外套排在他手裡：蓋過兩個人的腿，在他的手後面
        dict(do="part_layer", id="rin", parts=RIN_ARM, over="k"), counter._reach("rin", HER_LAP, 0.0, angle=0.7), wait(1.2),
        say("old_k", "門妳先不要鎖喔。"), wait(0.8),
        say("rin", "好，我不鎖。"), wait(1.0),
        cam(**SHOT_DOOR, t=4.5, feet=230.0), wait(5.6),
        fade(1.0, 1.8), sfx("amb_drip", -24), wait(0.4),
    )
