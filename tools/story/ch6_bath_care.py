"""6.09 浴室的板凳（NE-570）：回當舖以後，凜把浴室準備好，照老K說的幫他。

凳子和乾衣都放到扶手旁，老K才過去；先準備再問他、先聽他說再去放，都做得完。他想歇一會兒，就到廚房等他叫。
照護只演三個地方：扶手旁的凳子、屏風外遞進去的浴巾、翻袖口的手。老K換衣服時整個人在屏風後面，凜背過身等；
換好以後他穿乾衣（old_k_robe），架子上掛的變成他的濕外套。凜先把外套掛在店門邊的話，整場也不穿外套。
舞台就是關卡的浴室（從那一區照下來），擺設讀地圖的位置，凳子和架子已經搬到扶手旁。
只有整場看完（他坐穩、換好衣服）才寫 CARED；提早離開什麼都不寫，擺好的東西留著。
"""
from __future__ import annotations

import json

from build_ch1_story import cam, face, fade, letterbox, move, pose, sfx, stage, wait
from ch1_closure import Option, Quest, QuestStep, all_of, flag, negate, say, set_flag
from ch5_anchor_agreement import AWAITING, CONSENT_STATUS
from ch2_stages import ROOT, Stage, _res_path, png_width
from ch6_pawnshop_night import ARRIVE, CARED, CLOTHES_SET, COUNTER_DONE, JACKET_HUNG, OLD_K_DRY, READY, RESTING, STOOL_SET, WAITING
from level_set import TILE, LevelSet
import towel_staging as towel_art

CALLED = "ch6_bath_called"               # 推得的旗標：老K沒有在歇，不用等他叫
REDEMPTION_OPEN = "ch6_redemption_open"   # 推得的旗標：第五章看過附頁，還在等老K同意
REDEMPTION_ASKED = "ch6_redemption_asked"

ANSWERED = "ch6_shen_call_answered"
ASKED = "ch6_bath_asked"                 # 老K說過浴室的凳子會滑
HOME = "ch6_home_visited"                # 第一次走進夜裡的當舖（「回當舖」的目標到這裡完成）
CARE = "ch6_t_bath_care"

STAGE_ID = "ch6_pawnshop_bath"
FLOOR, SCALE = 292, 2.0
BATH = "pawnshop_bathroom__"
STOOL_PROP, RACK_PROP, SCREEN_PROP = BATH + "bath_stool_basin", BATH + "heat_lamp_rack", "guest_book_room__folding_screen"
SET = LevelSet(STAGE_ID, floor=FLOOR, scale=SCALE, anchor=BATH + "clawfoot_tub", anchor_x=608.0)
GROUND_Y = 20 * TILE                     # 關卡的地面
PLATE_TOP = FLOOR - (GROUND_Y - SET.plate["rect"][1]) * SCALE
_REACTIONS = json.loads((ROOT / "data/environment/prop_reactions.json").read_text(encoding="utf-8"))
MOVED = {STOOL_PROP: _REACTIONS["ch6_bath_stool"]["move"]["offset"][0], RACK_PROP: _REACTIONS["ch6_bath_rack"]["move"]["offset"][0]}
STOOL, STOOL_FRONT, TOWEL, LEAF = "bath_stool", "bath_stool_front", "towel", "bath_door_leaf"
RACK, RACK_WET = "bath_rack", "bath_rack_wet"        # 掛著乾衣的架子；他換好以後掛著濕外套的同一個架子

STOOL_X = SET.at(STOOL_PROP, 10) + MOVED[STOOL_PROP] * SCALE     # 扶手下（凳子圖的左緣）
SEAT_X, SEAT_Y = STOOL_X + 15.0, FLOOR - 31.8                    # 座面中間
STOOL_AWAY = 20.0                                                # 他要凜推近之前，凳子離他多遠
RAIL_HOLD = [506.0, 221.0]                                       # 扶手上他抓的地方
SCREEN_X = SET.at(SCREEN_PROP, 12)                               # 屏風左緣
DOOR_X = SET.x(3.5 * TILE)                                       # 門的中間

K_RAIL, K_BEHIND, K_SEAT = 494.0, SCREEN_X + 26.0, SEAT_X
RIN_STOOL, RIN_SCREEN, RIN_CUFF, RIN_WATCH = 561.0, SCREEN_X - 40.0, SEAT_X - 52.0, 184.0
CARRY = [RIN_SCREEN + 14.0, 222.0]                               # 浴巾拿在身前
HANDOVER = [SCREEN_X - 12.0, 208.0]                              # 在屏風邊上換手：她握中間，他握右端
K_TOWEL = [400, 30]
TOWEL_SCALE = round(SCALE * towel_art.WORLD_WIDTH / towel_art.SOURCE[0], 4)
WRIST = [SEAT_X - 25.0, 212.0]                                  # 他坐著把手往前伸給她；高過她的腰
K_KNEE = [SEAT_X - 14.0, 245.0]                                  # 另一隻手擱在腿上
CUFF = dict(space="part", target_actor="k", part="arm_front_lower")   # 乾衣的袖口在前臂末端
RIN_PALM = [73, 40]

SHOT_RAIL = dict(x=540.0, y=214.0, zoom=2.0)
SHOT_DOOR = dict(x=190.0, y=196.0, zoom=1.5)
SHOT_TOWEL = dict(x=246.0, y=210.0, zoom=2.6)
SHOT_CUFF = dict(x=SEAT_X - 24.0, y=226.0, zoom=1.8)
FEET = 236.0


def _door_layers() -> list[dict]:
    """關卡那扇木門（照片裡沒有門，門是出入口自己畫的）：門洞、門框、門板；門板收起來就是開著。"""
    look = json.loads((ROOT / "data/environment/door_looks.json").read_text(encoding="utf-8"))["looks"]["wood"]
    width, height = 30 * SCALE, 63 * SCALE
    left, top = round(DOOR_X - width / 2, 1), round(FLOOR - height, 1)
    ox, oy, ow, oh = look["opening"]
    hole = [round(left + ox * width, 1), round(top + oy * height, 1), round((ow - ox) * width, 1), round((oh - oy) * height, 1)]
    layers = [dict(kind="rect", rect=hole, color="#1a120e", traces="門洞裡面的暗處，和關卡的門一樣")]
    for ident, path, x, y, across in ((None, look["frame"], left, top, width), (LEAF, look["leaf"], hole[0], hole[1], hole[2])):
        source = png_width(_res_path(path))
        layer = dict(kind="sprite", path=path, pos=[x, y], scale=round(across / source, 4), source_width=source, filter="linear",
                     support="裝在門洞上，和關卡同一扇門")
        layers.append({**layer, "id": ident} if ident else layer)
    return layers


def _placed(layer: dict) -> dict:
    """關卡的擺設：凳子和架子放在搬過去的位置；屏風畫在人前面，擋住換衣服的老K。"""
    name = str(layer.get("path", "")).rsplit("/", 1)[-1].removesuffix(".png").removesuffix("_glow")
    if name in MOVED:
        layer = {**layer, "pos": [round(layer["pos"][0] + MOVED[name] * SCALE, 1), layer["pos"][1]]}
    if name == STOOL_PROP:
        return {**layer, "id": STOOL}
    if str(layer.get("path", "")).endswith(RACK_PROP + ".png"):
        return {**layer, "id": RACK}
    if name == SCREEN_PROP:
        return {**layer, "depth": "front", "traces": "關卡裡同一座屏風；這場他在屏風後面換衣服"}
    return layer


def _with_wet_rack(layers: list[dict]) -> list[dict]:
    """架子後面緊接著放一層換好衣服以後的樣子（同一個大小、同一個位置），先藏著。"""
    out = []
    for layer in layers:
        out.append(layer)
        if layer.get("id") == RACK:
            out.append({**layer, "id": RACK_WET, "path": layer["path"].replace(RACK_PROP, RACK_PROP + "_wet"), "visible": False})
    return out


LAYERS = _with_wet_rack([_placed(layer) for layer in SET.layers(PLATE_TOP, walls=True)])
STAGE = Stage(
    ident=STAGE_ID, floor=FLOOR, scale=SCALE, shot=(SHOT_RAIL["x"], SHOT_RAIL["y"], SHOT_RAIL["zoom"]),
    layers=(
        {"kind": "gradient", "top": "#0c0a0a", "bottom": "#0c0a0a", "parallax": 0.0},
        *LAYERS,
        {**next(layer for layer in LAYERS if layer.get("id") == STOOL), "id": STOOL_FRONT, "depth": "front", "visible": False,
         "traces": "同一張凳子：凜跪在凳子旁推的時候，凳子在她前面"},
        dict(kind="steam", pos=[680.0, FLOOR - 38.0], size=[34, 58], strength=0.4, support="浴缸裡的熱水"),
        *_door_layers(),
        dict(kind="sprite", id=TOWEL, path=towel_art.TOWEL, pos=[0, 0], scale=TOWEL_SCALE, source_width=towel_art.SOURCE[0],
             filter="linear", states=towel_art.STATES, visible=False, support="凜手上的浴巾"),
    ),
    furniture=(dict(id="bath_stool_seat", kind="stool", plane="actor", rect=[STOOL_X, SEAT_Y, 30.0, FLOOR - SEAT_Y]),),
)


def _k(x: float, facing: int, kind="old_k", **extra) -> dict:
    return dict(do="actor", id="k", kind=kind, pos=[x, FLOOR], facing=facing, scale=SCALE, weapon="", speaker="old_k",
                hands_still=True, **extra)


def _rin(x: float, facing: int, **extra) -> dict:
    return dict(do="actor", id="rin", kind="rin", pos=[x, FLOOR], facing=facing, scale=SCALE, weapon="", hands_still=True,
                jacket_off_flag=JACKET_HUNG, **extra)


def _changed() -> tuple:
    """他換好衣服以後：架子上掛的是濕外套。"""
    return dict(do="prop_visible", id=RACK, visible=False), dict(do="prop_visible", id=RACK_WET, visible=True)


def _reach(who: str, to, time=0.5, hand="front", **extra) -> dict:
    step = dict(do="reach", id=who, hand=hand, to=list(to), time=time, wait=True, **extra)
    return {**step, "contact": RIN_PALM} if who == "rin" and "grip" not in extra else step


def _let_go(who: str, hand="front", time=0.3) -> dict:
    return dict(do="reach", id=who, hand=hand, release=True, time=time, wait=True)


def _stool_steps() -> tuple:
    """扶手旁：他抓著扶手站著，要凜把凳子推近一點；她單膝跪在凳子旁，扶著座面推到他手邊。"""
    top = round(FLOOR - 18 * SCALE, 1)
    far, near = STOOL_X + STOOL_AWAY, STOOL_X
    grip = [28.0, SEAT_Y - 2.0]          # 座面右邊（相對凳子左緣）
    return (
        stage(STAGE_ID, SHOT_RAIL["x"], SHOT_RAIL["y"], zoom=SHOT_RAIL["zoom"], fade_in=0.0, feet=FEET),
        dict(do="prop_visible", id=STOOL, visible=False), dict(do="prop_visible", id=STOOL_FRONT, visible=True),
        dict(do="prop_move", id=STOOL_FRONT, to=[far, top], time=0),
        _k(K_RAIL, 1), _rin(RIN_STOOL + 26.0, -1),
        _reach("k", RAIL_HOLD, 0.0),
        letterbox(), fade(0.0, 0.8), wait(0.6),
        say("old_k", "毛巾我自己拿就好。凳子……妳把凳子拉過來一點，地板會滑喔。"),
        move("rin", RIN_STOOL, FLOOR, t=0.8),
        pose("rin", "kneel", pose_reason="單膝跪在凳子旁，把它推到老K手邊。", pose_support="一腳和一膝在浴缸前的地磚上。"), wait(0.5),
        _reach("rin", [far + grip[0], grip[1]], 0.5), wait(0.5),
        sfx("felt_slide", -20),
        _reach("rin", [near + grip[0], grip[1]], 0.8) | {"wait": False},
        dict(do="prop_move", id=STOOL_FRONT, to=[near, top], time=0.8, wait=True), wait(0.5),
        _let_go("rin"),
        pose("rin", "idle"), wait(0.6),
        say("rin", "這樣可以嗎？你站不穩的話就跟我講，我扶你。"), wait(0.3),
        fade(1.0, 0.6),
    )


def _screen_steps() -> tuple:
    """屏風外：門框、屏風、遞進去的浴巾。她遞完就轉過身等。"""
    grip = towel_art.RIN_GRIP
    return (
        stage(STAGE_ID, SHOT_DOOR["x"], SHOT_DOOR["y"], zoom=SHOT_DOOR["zoom"], fade_in=0.0, feet=FEET),
        _k(K_BEHIND, -1), _rin(RIN_SCREEN, 1),
        dict(do="prop_move", id=TOWEL, to=[round(CARRY[0] - grip[0] * TOWEL_SCALE, 1), round(CARRY[1] - grip[1] * TOWEL_SCALE, 1)], time=0),
        dict(do="prop_visible", id=TOWEL, visible=True),
        dict(do="reach", id="rin", hand="front", space="prop", prop=TOWEL, to=grip, time=0.0, wait=True, grip=True),
        dict(do="prop_hold", id=TOWEL, actor="rin", hand="front", point=grip, follow_rotation=False),
        letterbox(), fade(0.0, 0.8), wait(0.8),
        cam(**SHOT_TOWEL, t=1.2, feet=FEET),
        dict(do="reach", id="rin", hand="front", to=HANDOVER, time=0.7, wait=True), wait(0.3),
        dict(do="reach", id="k", hand="front", space="prop", prop=TOWEL, to=K_TOWEL, time=0.8, wait=True), wait(0.3),
        dict(do="prop_release", id=TOWEL),
        dict(do="prop_hold", id=TOWEL, actor="k", hand="front", point=K_TOWEL, follow_rotation=False),
        _let_go("rin", time=0.4), sfx("brush_cloth", -18),
        _reach("k", [K_BEHIND + 2.0, HANDOVER[1] + 14.0], 0.8),
        dict(do="prop_visible", id=TOWEL, visible=False), dict(do="prop_release", id=TOWEL),
        cam(**SHOT_DOOR, t=1.4, feet=FEET),
        face("rin", -1), wait(1.0), sfx("brush_cloth", -20), wait(1.4), sfx("brush_cloth", -22), wait(0.8),
        fade(1.0, 0.6),
    )


def _cuff_steps() -> tuple:
    """他換好衣服坐在凳子上，把手往前伸；她站在他面前，一手翻他的袖口。兩人之間要看得到牆。"""
    def cuff(to, time):
        return dict(do="reach", id="rin", hand="front", to=to, time=time, wait=True, grip=True, **CUFF)
    return (
        stage(STAGE_ID, SHOT_CUFF["x"], SHOT_CUFF["y"], zoom=SHOT_CUFF["zoom"], fade_in=0.0, feet=FEET),
        dict(do="prop_visible", id=STOOL_FRONT, visible=False), dict(do="prop_visible", id=STOOL, visible=True),
        *_changed(),
        _k(K_SEAT, -1, kind=OLD_K_DRY, pose="sit", seat_sag=0.334, pose_reason="換好衣服，坐在扶手下的凳子上。", pose_support="坐在凳子座面上，兩腳踩著地磚。"),
        _rin(RIN_CUFF, 1),
        _reach("k", WRIST, 0.0, angle=3.0), _reach("k", K_KNEE, 0.0, hand="back", angle=2.4),
        cuff([70, 186], 0.0),
        letterbox(), fade(0.0, 0.8), wait(0.5),
        say("old_k", "妳幫我把袖子翻出來一下。……妳小時候穿衣服，手每次都卡在袖子裡面，一卡住就哭。"),
        cuff([68, 150], 0.6), sfx("brush_cloth", -20), wait(0.5),
        cuff([70, 184], 0.5), wait(0.5),
        _let_go("rin", time=0.4), wait(1.2),
        fade(1.0, 0.6),
    )


def _leave_steps() -> tuple:
    """門邊：他扶著門框自己走出去，她在後面看著。"""
    return (
        stage(STAGE_ID, SHOT_DOOR["x"], SHOT_DOOR["y"], zoom=SHOT_DOOR["zoom"], fade_in=0.0, feet=FEET),
        dict(do="prop_visible", id=LEAF, visible=False), *_changed(),
        _k(96.0, -1, kind=OLD_K_DRY), _rin(RIN_WATCH, -1),
        letterbox(), fade(0.0, 0.8), wait(0.3),
        move("k", 24.0, FLOOR, t=2.4),
        _reach("k", [DOOR_X + 27.0, 214.0], 0.6), wait(1.2),
        fade(1.0, 1.0),
    )


def care_steps() -> tuple[dict, ...]:
    return (fade(1.0, 0.0), *_stool_steps(), *_screen_steps(), *_cuff_steps(), *_leave_steps())


def home_quests(source) -> None:
    # 老K想先歇一下的時候才出現，排在前面；他叫了就收掉，目標回到浴室。
    source.quests.append(Quest(
        "ch6_bath_wait", "main", "等老K休息",
        "老K說他坐一下就好，好了會叫妳。", "", CALLED,
        (QuestStep("到廚房等老K叫妳。", CALLED, "bath_call"),),
        visible_flags=(RESTING,)))
    source.quests.append(Quest(
        "ch6_bath_care", "main", "浴室的凳子",
        "老K說浴室那張凳子會滑，他想自己來。", "", CARED,
        (QuestStep("聽老K說需要什麼，再到浴室幫他。", CARED, "old_k_bath"),),
        visible_flags=(HOME,), completion_requires_steps=True))
    source.quests.append(Quest(
        "ch6_counter_care", "main", "陪老K坐一會兒",
        "老K換好衣服，先回店裡了。", "", COUNTER_DONE,
        (QuestStep("回櫃台看老K坐好了沒，陪他坐一會兒。", COUNTER_DONE, "old_k_after"),),
        visible_flags=(CARED,), completion_requires_steps=True))


def add_bath_care(source, dispatch):
    home = flag(ANSWERED)
    source.add(ARRIVE, "6.09", when=home, mode="bubbles", completion=(set_flag(HOME),))
    source.add("ch6_t_bath_ask", "6.09", (("old_k", "我自己站得好好的喔。……是浴室那張凳子會滑啦。"),),
               when=all_of(home, negate(flag(ASKED))), mode="animated", completion=(set_flag(ASKED),), cancel_on_skip=True)
    source.add("ch6_t_bath_ask_revisit", "6.09", (("old_k", "凳子放好了嗎？妳也幫我拿一套乾的衣服過去喔。"),),
               when=flag(ASKED), mode="animated")
    # 第五章的附頁寫著「等待本人同意」：凜問一次，他還沒決定（ST-88）
    source.add("ch6_t_redemption_ask", "6.09", (
        ("rin", "那張紙的事你想好了沒？你忘掉的那些，要不要拿回來？"),
        ("old_k", "還沒想好啦。要四十八萬，妳留著買房子比較實在。"),
    ), when=all_of(flag(ASKED), flag(REDEMPTION_OPEN), negate(flag(REDEMPTION_ASKED))), mode="animated",
               completion=(set_flag(REDEMPTION_ASKED),))
    dispatch["old_k_shop"] = ["ch6_t_redemption_ask", "ch6_t_bath_ask_revisit", "ch6_t_bath_ask"]

    for name, done, line in (("bath_stool", STOOL_SET, "這樣坐下去就不會晃了。"),
                             ("bath_rack", CLOTHES_SET, "放在這裡，他坐著應該就拿得到了。")):
        ident = f"ch6_t_{name}"
        # 凜走過去、手扶上去、推到扶手旁（data/cutscene/world_prop_actions.json），放好了才說話。
        source.add(ident, "6.09", steps=[dict(do="world_action", id=f"{name}_haul"), say("rin", line)], when=all_of(home, negate(flag(done))), mode="animated",
                   completion=(set_flag(done),), cancel_on_skip=True)
        dispatch[name] = [ident]

    # 可做可不做：先把濕外套掛在門邊。掛好的樣子看得到，不另外寫說明。
    source.add("ch6_t_jacket_hang", "6.09", steps=[dict(do="world_action", id="jacket_hang")], when=all_of(home, negate(flag(JACKET_HUNG))), mode="animated",
               completion=(set_flag(JACKET_HUNG),), cancel_on_skip=True)
    dispatch["jacket_rack"] = ["ch6_t_jacket_hang"]

    waiting = all_of(flag(STOOL_SET), flag(CLOTHES_SET), negate(flag(CARED)))
    source.add("ch6_t_bath_offer", "6.09", (("old_k", "妳看，我自己就可以走過來喔。"),), when=flag(WAITING), options=(
        Option("care", "照他說的幫他。", CARE, "陪他坐下，換好乾衣服。"),
        Option("rest", "先讓他休息一下。", "ch6_t_bath_rest", "乾衣服放在扶手旁邊，去廚房等他叫。"),
        Option("leave", "再看看浴室。", None, "先走開，等一下再扶他。"),
    ), cancel_choice_on_back=True)
    source.add(CARE, "6.09", steps=care_steps(), when=waiting, mode="animated", completion=(set_flag(CARED),), cancel_on_skip=True)
    source.add("ch6_t_bath_rest", "6.09", (("old_k", "那我先坐著休息一下。妳去廚房等，我好了再叫妳喔。"),), when=flag(WAITING), mode="animated",
               completion=(set_flag(RESTING),), cancel_on_skip=True)
    dispatch["old_k_bath"] = ["ch6_t_bath_offer"]
    source.add("ch6_t_bath_resting", "6.09", (("old_k", "我還沒有好啦，妳先去廚房等。"),), when=flag(RESTING), mode="animated")
    dispatch["old_k_rest"] = ["ch6_t_bath_resting"]
    source.add("ch6_t_bath_called", "6.09", (("old_k", "我好了喔！妳跑去哪裡了？"),), when=flag(RESTING), mode="animated",
               completion=(set_flag(RESTING, False),), cancel_on_skip=True)
    dispatch["bath_call"] = ["ch6_t_bath_called"]
    home_quests(source)


DERIVED = {
    READY: all_of(flag(STOOL_SET), flag(CLOTHES_SET)),
    CALLED: negate(flag(RESTING)),
    REDEMPTION_OPEN: flag(CONSENT_STATUS, AWAITING),
    WAITING: all_of(flag(STOOL_SET), flag(CLOTHES_SET), negate(flag(RESTING)), negate(flag(CARED))),
}
FLAG_DEFAULTS = {CARED: False, COUNTER_DONE: False}
