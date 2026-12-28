"""Pawnshop return. Investigating the original ledger in the next chapter is separate."""

from build_ch1_story import actor, cam, face, fade, letterbox, move, pose, sfx, stage, wait
from ch1_closure import Option, Quest, QuestStep, all_of, flag, item, negate, say, set_flag
from kitchen_level import FLOOR, SCALE, TABLE_SLOT, TABLE_TOP, Kitchen, kitchen_stage

LEDGER = "ch4_original_ledger_copy"
ROOF_HEARD = "ch4_roof_radio_heard"
HEARD = "ch4_pawnshop_homecoming_seen"

# 回到當舖（NE-502；設計 CUTSCENE_PLAN CH4-4「答不出來」；NE-575 改演在關卡的廚房，舞台底稿在 kitchen_level.py）。
# 老K說的是熱湯、吃飯、蓋起來的那碗，所以兩個人在餐桌邊；廚房只有左邊通店面的門洞，凜從左邊進來。
# 老K在桌子後面（第 0 組），餐桌第 2 組，凜站在桌子前面（第 3 組），桌腳才不會切過她的腿；掛鉤板釘在門洞和餐桌之間的牆上，和關卡同一個位置。
STAGE_ID = "ch4_pawnshop_kitchen"
KITCHEN = Kitchen("ch4_kitchen")
HOOKS_X = KITCHEN.level.at("ch4_note__coat_hooks", 86)
EMPTY_HOOK = [round(HOOKS_X + 30.5, 1), 184.0]  # 掛鉤板上空著的那一支（左邊那支掛著一件雨衣）
K_WORK_X = 266          # 餐桌中間擦標籤的位置
K_ASIDE_X = 324         # 讓出靠門那一側
K_HOOK_X = round(EMPTY_HOOK[0] + 14)            # 走到掛鉤旁，面向左看空著的那支
K_STOVE_X = 440         # 爐子前
RIN_START_X = -40       # 畫面左邊外面（門洞那一側）
RIN_X = 214             # 餐桌左端：彎腰時遠側手搆得到桌上的帳本與標籤
RIN_STOP_X = RIN_X - 20
PAPERS, TAG = "copied_ledger", "blank_tag"
TABLE_Y = TABLE_TOP - 0.5
PAPERS_POS, TAG_POS, TAG_ON_PAPERS = [240, TABLE_Y], [243, TABLE_Y], [242.4, TABLE_Y - 1.8]   # 平放時紙的中間落在桌面上
TAG_AT_CHEST = [K_WORK_X + 15.5, FLOOR - 62]
PAPERS_SCALE, TAG_SCALE = 0.165, 0.118       # 約 0.14、0.065 個身高
PAPERS_TOP, TAG_TOP = [44, 14], [32, 14]     # 手拿著的地方（貼圖像素）
TABLE_EDGE = [223.0, TABLE_TOP]              # 彎腰時空著的手撐的地方
PAPERS_PIVOT = [48, 84]
PAPERS_FLAT_EDGE = [27, 66]                  # 紙平放時靠她這一側的邊（貼圖像素）
PAPERS_HUG = [13, -69.5]                       # 站定後另一隻手托著紙的下緣
PAPERS_HOLD = [21, -70]                      # 抱在胸前（相對她的腳底）
DOWN = 1.63                                  # 手往桌面伸的方向
RIN_PALM, K_PALM = [73, 40], [64, 39]
SHOT = dict(x=214, y=214, zoom=1.5)          # 掛鉤板到餐桌右端
SHOT_HOOK = dict(x=184, y=214, zoom=1.5)
# 沒有台詞的近景用自己的腳底線（clamp_camera_y：y ≥ feet − 49.7／zoom），台詞鏡頭照舞台地面
SHOT_RIN = dict(x=188, y=196, zoom=3.0)      # 凜的臉，看著讓到桌子另一頭的老K（他在畫面右邊外面）
RIN_FEET = 209
SHOT_K = dict(x=312, y=204, zoom=3.0)        # 老K在等她回答
K_FEET = 220
SHOT_END = dict(x=222, y=214, zoom=2.6)      # 她一個人抱著帳本站在桌邊
END_FEET = 233
STAGES_ART = "res://art/environment/stages/"

STAGE = kitchen_stage(STAGE_ID, (
    *KITCHEN.layers(chairs=()), *KITCHEN.kettle(),
    dict(kind="sprite", id=PAPERS, path="res://art/items/world/document.png", pos=list(PAPERS_POS), scale=PAPERS_SCALE,
         source_width=96, filter="linear", depth="front", pivot=PAPERS_PIVOT, visible=False, modulate="#c7b795",
         states={"flat": {"path": STAGES_ART + "ch4_homecoming_ledger_flat.png"}}, support="凜手上；放下時平放在餐桌上"),
    dict(kind="sprite", id=TAG, path=STAGES_ART + "ch4_homecoming_tag.png", pos=list(TAG_POS), scale=TAG_SCALE,
         source_width=64, filter="linear", depth="front", pivot=[32, 98],
         states={"flat": {"path": STAGES_ART + "ch4_homecoming_tag_flat.png"}}, support="老K手上；放下時平放在餐桌上"),
), SHOT)


def reach(who, to, time=0.4, hand="front", prop=None, actor_space=False, angle=DOWN, wait_for=True, palm=None):
    step = dict(do="reach", id=who, hand=hand, to=list(to), time=time, wait=wait_for, angle=angle)
    step.update(dict(grip=True, shape="pinch") if who == "old_k" and hand == "back" else dict(contact=palm or (RIN_PALM if who == "rin" else K_PALM)))      # 老K的遠側手只用來捏標籤：看得到手心
    if prop:
        step.update(space="prop", prop=prop)
    elif actor_space:
        step.update(space="actor")
    return step


def paper(to, time=0.4, prop=None, actor_space=False, wait_for=True, via=False):
    """凜的遠側手捏著帳本的上緣：手指蓋住紙邊，紙垂在手的後面。via 是只經過這一點，手先不合。"""
    step = reach("rin", to, time=time, hand="back", prop=prop, actor_space=actor_space, wait_for=wait_for)
    del step["contact"]
    return dict(step, grip=True, **({"via": True} if via else {}))


def lean_on_table(wait_for=False):
    """空著的金屬手撐在桌沿，彎腰時上身的重量在這隻手和前腳上。"""
    return reach("rin", TABLE_EDGE, time=0.4, angle=0.5, wait_for=wait_for, palm=[60, 62])


def let_go(who, hand="front", time=0.3, wait_for=True):
    return dict(do="reach", id=who, hand=hand, release=True, time=time, wait=wait_for)


def hold(prop, who, hand, point):
    return dict(do="prop_hold", id=prop, actor=who, hand=hand, point=point, follow_rotation=False)


def papers_spot(point, at=PAPERS_POS):
    """紙放在 at 時，紙上 point（貼圖像素）落在舞台的哪裡。"""
    return [round(at[i] + (point[i] - PAPERS_PIVOT[i]) * PAPERS_SCALE, 2) for i in (0, 1)]


FLAT_IN_HAND = [round(PAPERS_POS[i] + (PAPERS_TOP[i] - PAPERS_FLAT_EDGE[i]) * PAPERS_SCALE, 2) for i in (0, 1)]  # 直拿的手改捏平放的邊時，紙在哪裡


def swap_grip(state, at, point):
    """手不動，紙在手裡換成平的或直的，改捏 point。"""
    return [dict(do="prop_release", id=PAPERS), dict(do="prop", id=PAPERS, state=state), dict(do="prop_move", id=PAPERS, to=at, time=0),
            hold(PAPERS, "rin", "back", point)]


def put_down(prop, to):
    """放開、平放在桌面上。"""
    return [dict(do="prop_release", id=prop), dict(do="prop", id=prop, state="flat"), dict(do="prop_move", id=prop, to=to, time=0)]


def bend(who, why):
    return pose(who, "stoop", pose_reason=why, pose_support="兩腳踩著廚房的地板。")


def homecoming(say):
    """CH4-4「答不出來」（約 50 秒）：老K在餐桌邊擦標籤 → 凜濕著、抱著原帳進門 → 他讓開靠門那一側，問帶傘了嗎 →
    她看著他，沒有回答（她的近景、他的近景，只有外套滴水的聲音）→ 她把帳本放到空白標籤下面，答的是帳 →
    他去替她拿乾外套，停在空著的掛鉤前（第二件濕外套不會再掛上去），沒拿外套就說「先吃飯」，往爐子走 →
    她把帳本從標籤底下抽回懷裡，站在原地。凜的平常臉就是內容卡要的那種看著他、不說話；老K的平常臉是疲倦的等，兩人都不另做表情。"""
    return (
        stage(STAGE_ID, SHOT["x"], SHOT["y"], zoom=SHOT["zoom"], feet=FLOOR), letterbox(),
        dict(actor("old_k", "old_k", K_WORK_X, FLOOR, facing=1, scale=SCALE), layer=0, hands_still=True),
        dict(do="prop_move", id=TAG, to=TAG_AT_CHEST, time=0),  # 標籤拿在胸前擦，不是放在背後的桌上
        reach("old_k", TAG_TOP, time=0, hand="back", prop=TAG), dict(hold(TAG, "old_k", "back", TAG_TOP), over_hand=True),
        *(reach("old_k", [K_WORK_X + x, FLOOR + y], time=0.42) for x, y in ((15.6, -66), (16.7, -62.7)) * 3),
        sfx("door_wood_open", -12), sfx("shop_bell", -20), wait(0.3),
        # 她抱著帳本從左邊的門洞進來，身上是濕的
        dict(do="prop_move", id=PAPERS, to=[RIN_START_X + PAPERS_HOLD[0], FLOOR + PAPERS_HOLD[1] + 11.8], time=0),
        dict(actor("rin", "rin", RIN_START_X, FLOOR, facing=1, scale=SCALE), layer=TABLE_SLOT + 1, hands_still=True),
        dict(do="prop_visible", id=PAPERS, visible=True),
        paper(PAPERS_TOP, time=0, prop=PAPERS), hold(PAPERS, "rin", "back", PAPERS_TOP),
        paper(PAPERS_HOLD, time=0, actor_space=True),
        move("rin", RIN_STOP_X, FLOOR, t=2.9, wait_for=False),
        wait(1.0),
        # 轉身前手先垂到身側（端在胸前轉，手肘會從背後露出來），轉過去再帶到身前、放到桌上
        let_go("old_k", wait_for=False, time=0.15), reach("old_k", [K_WORK_X + 4, FLOOR - 58], time=0.25, hand="back"), face("old_k", -1),
        reach("old_k", [K_WORK_X - 12, FLOOR - 62], time=0.3, hand="back"),
        wait(0.3),
        sfx("door_wood_close", -16),
        # 標籤放在桌上，他往桌子另一頭站，把靠門這一側讓給她
        bend("old_k", "餐桌只到大腿，彎腰把標籤放下。"), wait(0.35),
        reach("old_k", [TAG_POS[0], TAG_POS[1] - 9.9], time=0.4, hand="back"), *put_down(TAG, TAG_POS),
        let_go("old_k", hand="back", wait_for=False), pose("old_k", "idle"), wait(0.35),
        move("old_k", K_ASIDE_X, FLOOR, t=0.9), face("old_k", -1),
        wait(0.5),
        say("old_k", "帶傘了嗎？妳外套都濕了，先脫下來，我去拿乾的給妳。"),
        # 她沒有回答，也沒有坐下：她的近景，只聽得到外套滴水；再看他在等
        cam(**SHOT_RIN, t=0.0, feet=RIN_FEET), sfx("amb_drip", -20),
        wait(2.8),
        cam(**SHOT_K, t=0.0, feet=K_FEET),
        wait(2.0),
        cam(**SHOT, t=0.0, feet=FLOOR),
        wait(0.4),
        move("rin", RIN_X, FLOOR, t=0.5),
        paper([PAPERS_POS[0] - 3, 228], time=0.45, wait_for=False),
        bend("rin", "餐桌只到大腿，彎腰把帳本放下。"), wait(0.3), lean_on_table(), wait(0.2),
        # 紙的下緣碰到桌面就放平，一路捏著邊貼到桌上；手要離開時才鬆開
        paper(papers_spot(PAPERS_TOP), time=0.5), *swap_grip("flat", FLAT_IN_HAND, PAPERS_FLAT_EDGE), paper(papers_spot(PAPERS_FLAT_EDGE), time=0.25),
        dict(do="prop_move", id=TAG, to=TAG_ON_PAPERS, time=0.12), sfx("foley_paper", -18),
        # 兩隻手跟著起身才離開桌面，先放手的話會垂到桌子前面
        pose("rin", "idle"), wait(0.25), dict(do="prop_release", id=PAPERS), let_go("rin", hand="back", time=0.4, wait_for=False), let_go("rin", time=0.35, wait_for=False),
        wait(0.7),
        say("rin", "鷺姐她……，她沒有醒過來。"),
        wait(1.6),
        # 他去拿外套：經過她身後，停在掛鉤前，手碰到空著的那支（原本該掛第二件濕外套），放下
        cam(**SHOT_HOOK, t=2.6, feet=FLOOR),
        move("old_k", K_HOOK_X, FLOOR, t=2.9), face("old_k", -1),
        wait(0.5),
        reach("old_k", EMPTY_HOOK, time=0.7, angle=-1.63), wait(1.6), let_go("old_k", time=0.8), wait(0.8),
        # 外套沒拿，他就往爐子走
        face("old_k", 1), wait(0.3),
        say("old_k", "……妳先坐下來吃飯。她的我先幫她蓋起來。"),
        move("old_k", K_STOVE_X, FLOOR, t=4.6, wait_for=False),
        # 他還在往爐子走，她就把帳本從標籤底下抽回來，抱在懷裡，沒有坐下
        wait(2.4),
        paper([PAPERS_POS[0] - 6, 235], time=0.4, wait_for=False, via=True),  # 先伸平到帳本上方，身體跟著彎，再一次落下去捏
        bend("rin", "彎腰拿回桌上的帳本。"), wait(0.3), lean_on_table(), wait(0.25),
        # 先捏住邊平平地提起來，離桌一個紙高時才垂成直的
        paper(PAPERS_FLAT_EDGE, time=0.3, prop=PAPERS), hold(PAPERS, "rin", "back", PAPERS_FLAT_EDGE),
        dict(do="prop_move", id=TAG, to=TAG_POS, time=0.15), sfx("foley_paper", -20),
        paper(papers_spot(PAPERS_TOP), time=0.25), *swap_grip("default", PAPERS_POS, PAPERS_TOP),
        paper([PAPERS_POS[0], 226], time=0.2), let_go("rin", time=0.35, wait_for=False),
        pose("rin", "idle"), paper(PAPERS_HOLD, time=0.6, actor_space=True),
        reach("rin", PAPERS_HUG, time=0.5, actor_space=True, angle=-0.4, wait_for=False),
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
        (("old_k", "妳回來啦？今天怎麼這麼晚，湯我都熱三次了。鷺怎麼沒有跟妳一起回來？"),),
        when=all_of(may_return, negate(flag(HEARD))),
        options=(
            Option("sit", "跟老K說鷺沒有回來。", "ch4_t_homecoming",
                   "告訴他工廠裡發生的事。"),
            Option("later", "等一下再說。", None, "先在店裡休息一下。"),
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
        (("rin", "帳在我這裡。明天我要把店裡的帳本也拿出來對。"),),
        when=all_of(may_return, flag(HEARD)),
    )
    source.quests.append(Quest(
        "ch4_homecoming", "main", "把原帳帶回當舖",
        "帳抄回來了，鷺沒有醒過來。老K還在等你們回去吃飯。",
        "", HEARD,
        (QuestStep("回當舖找老K。", HEARD, "old_k"),),
        visible_flags=(ROOF_HEARD,),
    ))
