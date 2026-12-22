"""Pawnshop return. Investigating the original ledger in the next chapter is separate."""

from build_ch1_story import actor, cam, face, fade, letterbox, move, sfx, stage, wait
from ch1_closure import Option, Quest, QuestStep, all_of, flag, item, negate, say, set_flag

LEDGER = "ch4_original_ledger_copy"
ROOF_HEARD = "ch4_roof_radio_heard"
HEARD = "ch4_pawnshop_homecoming_seen"

# 回到當舖（NE-502；設計 CUTSCENE_PLAN CH4-4「答不出來」）。人物比例和第一章的店面相同（凜 3.4、老 K 3.6），桌高 0.43 倍身高。
# 桌子 x 110～374、桌面 y 264.5；老 K 在桌子後面（第 0 組），桌凳第 1 組，凜在桌子右端前面（第 2 組）。
FLOOR = 348
K_WORK_X = 346          # 在桌邊擦標籤的位置（桌子右端、凳子旁）
K_ASIDE_X = 250         # 讓出凳子那一側
EMPTY_HOOK = [530, 152]  # 掛鉤板上空著的那一支（左邊那支掛著一件雨衣）
K_HOOK_X = 578          # 走到掛鉤旁，面向左看空著的那支
RIN_START_X = 715       # 畫面右邊外面（店門那一側）
RIN_X = 372             # 貼著桌子右端（量出來的可站範圍：遠側手放帳本到 x 351 時 ≤ 380，近側手放標籤時 ≤ 374）
PAPERS, TAG = "copied_ledger", "blank_tag"
PAPERS_POS, TAG_POS, TAG_ON_PAPERS = [351, 265], [346, 265], [347, 262]   # 平放時紙的中間落在桌面上
PAPERS_TOP, TAG_TOP = [44, 14], [32, 14]     # 手拿著的地方（貼圖像素）
PAPERS_HOLD = [-20, -130]                    # 抱在胸前（相對她的腳底）
DOWN = 1.63                                  # 手往桌面伸的方向
RIN_PALM, K_PALM = [73, 40], [64, 39]
SHOT = dict(x=312, y=292, zoom=0.9)
SHOT_HOOK = dict(x=330, y=290, zoom=0.86)      # 拉遠才看得到掛鉤板；再往右就拍到立繪外面
# 沒有台詞的近景用自己的腳底線（clamp_camera_y：y ≥ feet − 49.7／zoom），台詞鏡頭照舞台地面
SHOT_RIN = dict(x=392, y=185, zoom=2.8)        # 凜的臉，看著讓到桌子另一頭的老 K（他在畫面左邊外面）
RIN_FEET = 202
SHOT_K = dict(x=270, y=190, zoom=2.0)          # 老 K 在等她回答
K_FEET = 214
K_KITCHEN_X = -110                             # 往店後的廚房走，出畫面左邊
SHOT_END = dict(x=360, y=215, zoom=1.6)        # 她一個人抱著帳本站在桌邊
END_FEET = 246


def reach(who, to, time=0.4, hand="front", prop=None, actor_space=False, angle=DOWN, wait_for=True, palm=None):
    step = dict(do="reach", id=who, hand=hand, to=list(to), time=time, wait=wait_for, angle=angle, contact=palm or (RIN_PALM if who == "rin" else K_PALM))
    if prop:
        step.update(space="prop", prop=prop)
    elif actor_space:
        step.update(space="actor")
    return step


def let_go(who, hand="front", time=0.3, wait_for=True):
    return dict(do="reach", id=who, hand=hand, release=True, time=time, wait=wait_for)


def hold(prop, who, hand, point):
    return dict(do="prop_hold", id=prop, actor=who, hand=hand, point=point, follow_rotation=False)


def put_down(prop, to):
    """放開、平放在桌面上。"""
    return [dict(do="prop_release", id=prop), dict(do="prop", id=prop, state="flat"), dict(do="prop_move", id=prop, to=to, time=0)]


def homecoming(say):
    """CH4-4「答不出來」（約 50 秒）：老 K 在桌邊擦標籤 → 凜濕著、抱著原帳進門 → 他讓開凳子，問帶傘了嗎 →
    她看著他，沒有回答（她的近景、他的近景，只有外套滴水的聲音）→ 她把帳本放到空白標籤下面，答的是帳 →
    他去替她拿乾外套，停在空著的掛鉤前（第二件濕外套不會再掛上去），沒拿外套就說「沒帶就沒帶，先吃飯」，往廚房走 →
    她把帳本從標籤底下抽回懷裡，站在原地。凜的平常臉就是內容卡要的那種看著他、不說話；老 K 的平常臉是疲倦的等，兩人都不另做表情。"""
    shot = stage("ch4_pawnshop_return", SHOT["x"], SHOT["y"], zoom=SHOT["zoom"], feet=FLOOR)
    return (
        shot, letterbox(),
        dict(actor("old_k", "old_k", K_WORK_X, FLOOR, facing=-1, scale=3.6), layer=0, hands_still=True),
        reach("old_k", TAG_TOP, time=0, hand="back", prop=TAG), hold(TAG, "old_k", "back", TAG_TOP),
        *(reach("old_k", [x, y], time=0.42) for x, y in ((318, 229), (316, 235)) * 3),
        sfx("door_wood_open", -12), sfx("shop_bell", -20), wait(0.3),
        # 她抱著帳本從右邊的店門進來，身上是濕的
        dict(do="prop_move", id=PAPERS, to=[RIN_START_X + PAPERS_HOLD[0], FLOOR + PAPERS_HOLD[1] + 20], time=0),
        dict(actor("rin", "rin", RIN_START_X, FLOOR, facing=-1, scale=3.4), layer=2, hands_still=True),
        dict(do="prop_visible", id=PAPERS, visible=True),
        reach("rin", PAPERS_TOP, time=0, hand="back", prop=PAPERS), hold(PAPERS, "rin", "back", PAPERS_TOP),
        reach("rin", PAPERS_HOLD, time=0, hand="back", actor_space=True),
        move("rin", RIN_X + 34, FLOOR, t=2.3, wait_for=False),
        wait(0.6),
        # 轉身時標籤跟著帶到身前，再放到桌上
        let_go("old_k", wait_for=False, time=0.15), face("old_k", 1), reach("old_k", [350, 228], time=0.2, hand="back"),
        wait(0.5),
        sfx("door_wood_close", -16),
        # 標籤放在桌上，他往桌子另一頭站，把凳子讓給她
        reach("old_k", [340, 246], time=0.35, hand="back"), *put_down(TAG, TAG_POS), let_go("old_k", hand="back", wait_for=False),
        move("old_k", K_ASIDE_X, FLOOR, t=0.9), face("old_k", 1),
        wait(0.6),
        say("old_k", "帶傘了嗎？外套脫下來，我拿乾的給妳。"),
        # 她沒有回答，也沒有坐下：她的近景，只聽得到外套滴水；再看他在等
        cam(**SHOT_RIN, t=0.0, feet=RIN_FEET), sfx("amb_drip", -20),
        wait(2.8),
        cam(**SHOT_K, t=0.0, feet=K_FEET),
        wait(2.0),
        cam(**SHOT, t=0.0, feet=FLOOR),
        wait(0.4),
        move("rin", RIN_X, FLOOR, t=0.5),
        reach("rin", [351, 245], time=0.5, hand="back"), *put_down(PAPERS, PAPERS_POS),
        dict(do="prop_move", id=TAG, to=TAG_ON_PAPERS, time=0.12), sfx("foley_paper", -18), let_go("rin", hand="back"),
        wait(0.5),
        say("rin", "……鷺沒回來。"),
        wait(1.6),
        # 他去拿外套：經過她身後，停在掛鉤前，手碰到空著的那支（原本該掛第二件濕外套），放下
        cam(**SHOT_HOOK, t=2.6, feet=FLOOR),
        move("old_k", K_HOOK_X, FLOOR, t=2.6), face("old_k", -1),
        wait(0.5),
        reach("old_k", EMPTY_HOOK, time=0.7, angle=3.9), wait(1.6), let_go("old_k", time=0.8), wait(0.8),
        # 外套沒拿，他就往廚房走
        say("old_k", "……坐下。先吃飯。她那碗，我蓋起來。"),
        move("old_k", K_KITCHEN_X, FLOOR, t=4.6, wait_for=False),
        # 他還在往廚房走，她就把帳本從標籤底下抽回來，抱在懷裡，沒有跟過去
        wait(2.6),
        reach("rin", PAPERS_TOP, time=0.5, hand="back", prop=PAPERS),
        dict(do="prop", id=PAPERS, state="default"), hold(PAPERS, "rin", "back", PAPERS_TOP),
        dict(do="prop_move", id=TAG, to=TAG_POS, time=0.15), sfx("foley_paper", -20),
        reach("rin", PAPERS_HOLD, time=0.6, hand="back", actor_space=True),
        sfx("ch2_sink_rinse", -24),
        cam(**SHOT_END, t=3.5, feet=END_FEET),
        wait(4.6),
        fade(1.0, 1.2),
    )


def add_pawnshop_return(source, dispatch):
    may_return = all_of(flag("ch4_original_ledger_saved"), item(LEDGER), flag(ROOF_HEARD))
    dispatch["old_k"][0:0] = ["ch4_t_homecoming_reminder", "ch4_t_homecoming_choice"]
    source.add(
        "ch4_t_homecoming_choice", "17",
        (("old_k", "回來啦？怎麼這麼晚，湯都熱三次了。鷺呢？"),),
        when=all_of(may_return, negate(flag(HEARD))),
        options=(
            Option("sit", "和老 K 談原帳。", "ch4_t_homecoming",
                   "在當舖把廠房的原帳交代清楚。"),
            Option("later", "待會再談。", None, "可以先在店裡歇一下。"),
        ),
        cancel_choice_on_back=True,
    )
    source.add(
        "ch4_t_homecoming", "17", steps=homecoming(say),
        when=all_of(may_return, negate(flag(HEARD))), mode="animated",
        completion=(set_flag(HEARD),),
    )
    source.add(
        "ch4_t_homecoming_reminder", "17",
        (("rin", "帳還在我這裡。……明天，店裡的帳冊也要拿出來對。"),),
        when=all_of(may_return, flag(HEARD)),
    )
    source.quests.append(Quest(
        "ch4_homecoming", "main", "把原帳帶回當舖",
        "工廠原帳留下了一筆遮住簽名的紀錄。",
        "老 K 已知道凜把原帳帶了回來。", HEARD,
        (QuestStep("在當舖把原帳交代給老 K。", HEARD, "old_k"),),
        visible_flags=(ROOF_HEARD,),
    ))
