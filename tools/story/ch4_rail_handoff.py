"""CH4-3 沒有歡迎回來（全作中點，ST-70；設計 CUTSCENE_PLAN CH4-3、SCRIPT_CH04 §10）。

舊廠清理戰打到一半，鷺倒在固定欄杆旁。凜跪下來，從欄杆柱上取下夾著的復原終端，捧到鷺手邊讓她按掌墊；
燈照習慣開口數次數，終端回「無法執行復原」，螢幕轉紅，沒有成功音。燈停住。鷺把凜的手推開，
從外套裡拿出辦公室的掛牌交給她，說原帳在樓上。沒有音樂，只有天窗漏下來的雨。

舞台（abandoned_factory 背景，地面 y=352，演員縮放 2.6 ≈ 89 舞台像素／公尺），由左到右：
固定欄杆 x190～441（立柱約在 205、266、366、431，在演員後面）→ 鷺坐在地上、背靠欄杆（slump）→
凜從右邊跑進來，跪在鷺的靴子前；終端夾在她身後那根立柱。天窗漏下的雨落在欄杆左邊。
終端是同一張貼圖只取機身（立柱那一段不畫）；轉紅時換成紅色那一張（tools/assets/build_rail_terminal_denied.py）。

手搆得到的範圍（縮放 2.6，逐點試 place_hand 量）：鷺坐靠著，肩在腳底點的 (-40, -53)，手最遠約 45；
凜雙膝跪（kneel_both），肩在 (-12, -62)，手最遠約 40。終端與掛牌交接的點都放在兩人肩膀的這個距離內。
"""
from __future__ import annotations

from build_ch1_story import actor, cam, fade, letterbox, move, pose, sfx, stage, wait
from ch1_closure import say
from ch2_stages import ROOT, Stage, background, floor_extension, png_width, prop_layer

STAGE_ID = "ch4_rail_handoff"
SCENE = "abandoned_factory"
FLOOR = 352.0
SCALE = 2.6
M = 89.0   # 舞台像素／公尺（凜約 1.7 公尺 ≈ 152）

RAIL_X = 190.0
RAIL_FLOOR = FLOOR - 10.0   # 欄杆立在演員後面一點（腳板落在這條線）
EGRET_X = 300.0             # 骨盆的位置；上身往左靠在欄杆上
RIN_START_X = 720.0
RIN_X = 356.0               # 跪坐在鷺的靴子前（骨盆在腳底點、膝蓋在前面約 26），身後就是夾著終端的立柱

# 終端：機身在貼圖 y 0～136（以下是立柱，不畫）；以機身中心為支點。掌墊中心在貼圖 (50, 95)，凜握右側 (92, 80)。
TERM_TEX_W = png_width(ROOT / "art/environment/scene_props/abandoned_factory/abandoned_factory__rail_terminal.png")
TERM_SCALE = SCALE * 12.4 / TERM_TEX_W
TERM_REGION = [0.0, 0.0, float(TERM_TEX_W), 136.0 * TERM_TEX_W / 99.0]
TERM_PIVOT = [TERM_TEX_W * 0.5, TERM_REGION[3] * 0.5]
TERM_PLATE = [50.0 * TERM_TEX_W / 99.0, 95.0 * TERM_TEX_W / 99.0]
TERM_GRIP = [92.0 * TERM_TEX_W / 99.0, 80.0 * TERM_TEX_W / 99.0]


def _term_point(center, tex):
    return [center[0] + (tex[0] - TERM_PIVOT[0]) * TERM_SCALE, center[1] + (tex[1] - TERM_PIVOT[1]) * TERM_SCALE]


EGRET_PALM = [298.0, 316.0]                       # 鷺的手按掌墊的地方（終端捧在她大腿前，凜的頭才不會擋在中間）
TERM_ON_POST = [356.0, 288.0]                     # 夾在 x366 的立柱側面
TAKE_X = 373.0                                     # 站在立柱前先把終端取下來，再走過去跪下（跪下後立柱在她背後，搆不到）
TERM_CARRIED = [TERM_ON_POST[0] - (TAKE_X - RIN_X), TERM_ON_POST[1] - 14.0]
TERM_LOWERED = [TERM_CARRIED[0] - 8.0, TERM_CARRIED[1] + 36.0]   # 她蹲下時終端跟著放低，停在胸前
TERM_SIDE = [TERM_GRIP[0], TERM_GRIP[1] * 0.3]     # 站著時握機身側面偏上
TERM_AT_HAND = [EGRET_PALM[0] - (TERM_PLATE[0] - TERM_PIVOT[0]) * TERM_SCALE,
                EGRET_PALM[1] - (TERM_PLATE[1] - TERM_PIVOT[1]) * TERM_SCALE]
# 從凜手上掉下來，仰躺在兩人膝前的地上（畫在演員前面，落地看得見）；躺平後高度是機身寬的一半
TERM_ON_FLOOR = [312.0, FLOOR + 6.0 - TERM_TEX_W * TERM_SCALE * 0.5]
TERM_DROPPED_ANGLE = -1.45

# 掛牌（common 的員工掛牌 54×130，支點在中心）：從鷺外套裡拿出來，遞到兩人中間
BADGE_POCKET = [268.0, 318.0]    # 外套內袋（胸口下方）
BADGE_HANDOFF = [304.0, 310.0]
BADGE_HELD = [RIN_X - 22.0, FLOOR - 48.0]
BADGE_GRIP_EGRET = [27.0, 10.0]   # 鷺捏著掛繩的扣環
BADGE_GRIP_RIN = [27.0, 72.0]     # 凜接住卡片

RIN_TOUCH = [318.0, 320.0]       # 終端落地後，凜的手放在鷺立起來的膝蓋上（她跪在靴子前，搆不到肩）

TERMINAL, TERMINAL_RED, BADGE, COUNT_CARD = "rail_terminal", "rail_terminal_denied", "office_badge", "count_card"
TERMINAL_DROPPED = "rail_terminal_dropped"   # 同一張紅色貼圖，掉落後畫在演員前面
# 鏡頭（y 是鏡頭中心；特寫的 y 都在腳底線限制之上，播放時不會被往下推）
# 背景圖寬 x -64～704、往下補了地面到 y 496：遠景放大不能低於 0.92（x 300 時左右兩邊都還在圖上，上下黑邊等高）
SHOT_FAR = dict(x=300, y=240, zoom=0.92)      # 開場：整段欄杆、天窗的雨，鷺一個人坐在那裡
SHOT_EGRET = dict(x=290, y=312, zoom=1.15)    # 慢慢推近到鷺
SHOT_OPEN = dict(x=300, y=250, zoom=0.92)     # 收尾拉回的遠景
SHOT_WIDE = dict(x=330, y=262, zoom=1.0)      # 凜跑進來
SHOT_HANDS = dict(x=340, y=312, zoom=1.2)     # 終端在兩人之間
SHOT_COUNT = SHOT_HANDS                       # 終端螢幕的特寫卡蓋滿這個鏡頭
SHOT_FACES = dict(x=305, y=325, zoom=1.8)     # 轉紅之後：推到兩人臉的高度
SHOT_FLOOR = dict(x=315, y=330, zoom=2.2)     # 終端落地：低一點、近一點，看得到地板
SHOT_BADGE = dict(x=300, y=328, zoom=2.0)     # 手與掛牌

SLUMP_REASON = "清理戰打到一半，鷺被打倒，坐在地上背靠固定欄杆，起不來。"
SLUMP_SUPPORT = "臀部與大腿貼著廠房地板 y352，背靠欄杆；近側腳掌踩地、遠側腿伸直靴跟著地。"
KNEEL_REASON = "凜雙膝跪在鷺的靴子前、上身前傾，把終端捧到她手邊，不跨過她。"
KNEEL_SUPPORT = "兩膝與腳背都在廠房地板 y352，臀部坐在腳跟上。"


def _terminal(prop_id: str, art: str, visible: bool, front: bool = False) -> dict:
    layer = {"kind": "sprite", "id": prop_id, "path": f"res://art/environment/scene_props/{SCENE}/{art}.png",
            "pos": [round(TERM_ON_POST[0], 2), round(TERM_ON_POST[1], 2)], "scale": round(TERM_SCALE, 4), "filter": "linear",
            "source_width": TERM_TEX_W, "region": [round(v, 2) for v in TERM_REGION], "pivot": [round(v, 2) for v in TERM_PIVOT],
            "glow": True, "visible": visible, "support": "夾在欄杆柱子側面，之後落在地上"}   # 在兩人後面：鷺按掌墊的手、凜握著的手都畫在機身前
    if front:
        layer["depth"] = "front"
    return layer


def _count_card() -> dict:
    """終端螢幕的特寫（tools/assets/build_ch4_terminal_insert.py）：剛好蓋滿 SHOT_COUNT，畫在演員前面，平常透明。"""
    zoom = SHOT_COUNT["zoom"]
    return {"kind": "sprite", "id": COUNT_CARD, "path": "res://art/environment/scene_props/ch4_terminal/ch4_terminal__count.png",
            "source_width": 1280, "filter": "linear", "pos": [SHOT_COUNT["x"] - 320.0 / zoom, SHOT_COUNT["y"] - 180.0 / zoom],
            "scale": 0.5 / zoom, "lighting": "baked", "depth": "front"}


def _badge() -> dict:
    """辦公室的掛牌（common 的員工掛牌）：先收在鷺的外套裡（不顯示），她拿出來時才看得到；
    遞的時候在兩人的手之間，畫在演員前面（凜低著頭，頭髮會蓋住它）。"""
    layer = dict(prop_layer("common", "common__staff_badge", 0.0, 0.0, SCALE), id=BADGE, visible=False, depth="front")
    layer["pos"] = list(BADGE_POCKET)
    layer["pivot"] = [27.0, 65.0]
    layer["support"] = "收在鷺的外套裡，之後拿在兩人手上"
    return layer


STAGE = Stage(
    ident=STAGE_ID, floor=FLOOR, scale=SCALE, shot=(SHOT_WIDE["x"], SHOT_WIDE["y"], SHOT_WIDE["zoom"]),
    layers=(
        {"kind": "gradient", "top": "#0d1418", "bottom": "#1a2024", "parallax": 0.0},
        background(SCENE, modulate="#9aa6ad"),
        floor_extension(SCENE, modulate="#9aa6ad"),
        # 天窗破口漏下來的雨（欄杆左邊，落到地上）
        {"kind": "rain", "id": "skylight_rain", "area": [150.0, -36.0, 70.0, FLOOR + 2.0 + 36.0], "count": 70, "opacity": 0.34,
         "wind": -0.06, "color": "#b9c6cf"},
        {"kind": "motes", "id": "skylight_mist", "count": 16, "color": "#cfdbe4", "opacity": 0.22, "area": [140, 200, 110, 150],
         "drift": [-1, 6], "size": 1.2},
        prop_layer(SCENE, "abandoned_factory__gallery_railing", RAIL_X, RAIL_FLOOR, SCALE),
        _terminal(TERMINAL, "abandoned_factory__rail_terminal", True),
        _terminal(TERMINAL_RED, "abandoned_factory__rail_terminal_denied", False),
        _terminal(TERMINAL_DROPPED, "abandoned_factory__rail_terminal_denied", False, front=True),
        {"kind": "glow", "id": "terminal_glow", "pos": TERM_ON_POST, "radius": 46, "color": "#7fe3ee", "intensity": 0.7,
         "additive": True, "alpha": 0.35, "pulse": 0.5, "pulse_depth": 0.25},
        {"kind": "glow", "id": "terminal_glow_red", "pos": TERM_ON_FLOOR, "radius": 46, "color": "#ff5a5a",
         "intensity": 0.7, "additive": True, "alpha": 0.0},
        _badge(),
        _count_card(),
    ),
    # 燈光（stage_lighting.json 的三盞：天窗的冷光、終端的青光、終端的紅光）：idle 待機、reading 掌墊亮起、denied 轉紅
    # count：同一個讀取中的燈，加上螢幕特寫卡
    light_states=(
        ("idle", {"lights": [1.0, 0.6, 0.0], "layers": {"terminal_glow": 0.35, "terminal_glow_red": 0.0, COUNT_CARD: 0.0}}),
        ("reading", {"lights": [1.0, 1.3, 0.0], "layers": {"terminal_glow": 0.8, "terminal_glow_red": 0.0, COUNT_CARD: 0.0}}),
        ("count", {"lights": [1.0, 1.3, 0.0], "layers": {"terminal_glow": 0.8, "terminal_glow_red": 0.0, COUNT_CARD: 1.0}}),
        ("denied", {"lights": [1.0, 0.0, 1.0], "layers": {"terminal_glow": 0.0, "terminal_glow_red": 0.55, COUNT_CARD: 0.0}}),
    ),
    furniture=({"id": "gallery_railing", "kind": "guard_rail",
                "rect": [RAIL_X, RAIL_FLOOR - 31.5 * SCALE, 96.6 * SCALE, 31.5 * SCALE]},),
)


def _reach(who, to, time=0.5, hand="front", angle=0.0, wait_for=True):
    return dict(do="reach", id=who, hand=hand, to=[round(to[0], 1), round(to[1], 1)], time=time, wait=wait_for, angle=angle)


def _grab(who, prop, grip, time=0.5, wait_for=True, angle=0.0):
    """手扣在道具上：之後道具移動，手跟著走。"""
    return dict(do="reach", id=who, hand="front", space="prop", prop=prop, to=[round(grip[0], 2), round(grip[1], 2)],
                time=time, wait=wait_for, angle=angle)


def _let_go(who, hand="front", time=0.35, wait_for=True):
    return dict(do="reach", id=who, hand=hand, release=True, time=time, wait=wait_for)


def _show(prop_id, visible=True):
    return dict(do="prop_visible", id=prop_id, visible=visible)


def _prop_to(prop, to, time, wait_for=True):
    return dict(do="prop_move", id=prop, to=[round(to[0], 2), round(to[1], 2)], time=time, wait=wait_for)


def _lights(state, time):
    return dict(do="fx", kind="lights", state=state, time=time)


def _face(who, expression):
    """換鷺的表情（角色外觀的 eye_states.expressions；hurt＝閉眼、嘴抿成一條線，空字串＝她平常的笑）。姿勢不變。"""
    return dict(pose(who, "slump", pose_reason=SLUMP_REASON, pose_support=SLUMP_SUPPORT), expression=expression)


def _look_up(who="egret"):
    """鷺垂著的頭慢慢抬起來看凜，停兩秒多，再垂回去（npc_animations 的 look_up_slow）。"""
    return dict(do="gesture", id=who, name="look_up_slow")


def handoff_steps():
    """鷺倒在欄杆旁 → 凜跑進來跪下 →「妳把手給我」→ 凜從立柱取下終端，捧到鷺手邊，鷺按上掌墊 → 燈開口數次數（螢幕特寫）→
    終端轉紅、無法復原 → 推到兩人臉的高度停住 → 再按一次又轉紅 → 鷺推開凜的手，終端落地（地上的近景）→ 凜的手放到鷺膝上 →
    鷺抬頭，從外套裡拿出掛牌遞給凜（手與掛牌的近景）→「原帳在樓上。妳自己看。」→ 凜接過來 → 拉回遠景。"""
    return (
        # 先蓋黑再換舞台：鷺在淡入前就坐好，不會等畫面亮了才冒出來
        fade(1.0, 0.0),
        stage(STAGE_ID, SHOT_FAR["x"], SHOT_FAR["y"], zoom=SHOT_FAR["zoom"], fade_in=0.0, feet=FLOOR),
        _lights("idle", 0.0),
        dict(actor("egret", "egret", EGRET_X, FLOOR, facing=1, scale=SCALE, pose="slump",
                   pose_reason=SLUMP_REASON, pose_support=SLUMP_SUPPORT), layer=0, hands_still=True, expression="hurt"),
        letterbox(), fade(0.0, 1.8),
        # 只有雨聲：從遠處慢慢推近到垂著頭的鷺
        cam(**SHOT_EGRET, t=7.0), wait(7.4),
        # 腳步聲先到；切回較寬的鏡頭，凜從右邊跑進來，看清楚之後放慢，走到鷺腳邊跪下
        dict(actor("rin", "rin", RIN_START_X, FLOOR, facing=-1, scale=SCALE), layer=2, hands_still=True),
        cam(**SHOT_WIDE, t=0.0),
        dict(move("rin", RIN_X + 90.0, FLOOR, t=1.45), pose="run"),
        move("rin", TAKE_X, FLOOR, t=0.8),
        _grab("rin", TERMINAL, TERM_SIDE, time=0.45, angle=2.4),
        dict(_prop_to(TERMINAL, TERM_CARRIED, 0.95), wait=False),
        wait(0.25),   # 終端先離開立柱她才起步，不然身體會走到手的前面
        move("rin", RIN_X, FLOOR, t=0.95),
        pose("rin", "kneel_both", pose_reason=KNEEL_REASON, pose_support=KNEEL_SUPPORT),
        _grab("rin", TERMINAL, TERM_GRIP, time=1.0, wait_for=False),
        _prop_to(TERMINAL, TERM_LOWERED, 1.0),
        _look_up(), wait(1.0),
        cam(**SHOT_HANDS, t=2.2),
        say("rin", "我現在就幫妳接線，很快就好了。"),
        wait(0.5),
        # 終端捧到鷺的手邊；鷺慢慢抬手按上掌墊
        _prop_to(TERMINAL_RED, TERM_AT_HAND, 0.0, wait_for=False),
        _prop_to(TERMINAL, TERM_AT_HAND, 1.3),
        _reach("egret", EGRET_PALM, time=1.6),
        sfx("beep", -20), _lights("reading", 0.5),
        wait(1.2),
        # 螢幕的特寫：燈照習慣數次數，螢幕上就是那個數字
        cam(**SHOT_COUNT, t=0.0), _lights("count", 0.25), wait(0.6),
        say("lamp", "這是第兩百一十……"),
        wait(0.4),
        _lights("reading", 0.25), wait(0.3),
        # 回到兩人之間：螢幕轉紅；沒有成功音
        _show(TERMINAL_RED), _show(TERMINAL, False), _lights("denied", 0.15),
        say("factory_terminal", "無法執行復原。"),
        # 推到兩人臉的高度，停住，誰都不說話
        cam(**SHOT_FACES, t=2.4), wait(4.6),
        # 凜不放手，再按一次：螢幕亮回青色一下，又轉紅
        _reach("egret", [EGRET_PALM[0] - 1.0, EGRET_PALM[1] - 4.0], time=0.4), _reach("egret", EGRET_PALM, time=0.3, wait_for=False),
        _show(TERMINAL), _show(TERMINAL_RED, False), _lights("reading", 0.2), wait(0.9),
        _show(TERMINAL_RED), _show(TERMINAL, False), _lights("denied", 0.15),
        wait(2.2),
        # 鷺把手抽回來，推開凜捧著終端的手；終端從凜手上掉到地上（地上的近景，金屬落地聲）
        _reach("egret", [EGRET_PALM[0] + 6.0, EGRET_PALM[1] + 5.0], time=0.35, wait_for=False),
        _let_go("rin", time=0.5, wait_for=False),
        _prop_to(TERMINAL, TERM_ON_FLOOR, 0.0, wait_for=False),
        _prop_to(TERMINAL_DROPPED, TERM_AT_HAND, 0.0, wait_for=False), _show(TERMINAL_DROPPED), _show(TERMINAL_RED, False),
        cam(**SHOT_FLOOR, t=0.0),
        dict(_prop_to(TERMINAL_DROPPED, TERM_ON_FLOOR, 0.3), angle=TERM_DROPPED_ANGLE),
        sfx("land_metal", -8),
        _let_go("egret", time=0.9),
        wait(1.4),
        # 拉開一點：凜的手從終端移到鷺的膝上
        cam(**SHOT_HANDS, t=1.6),
        _reach("rin", RIN_TOUCH, time=1.0), wait(1.2),
        # 鷺抬起頭，從外套裡拿出掛牌，遞給凜（手與掛牌的近景）
        _look_up(), wait(1.0),
        _reach("egret", [BADGE_POCKET[0] + 1.0, BADGE_POCKET[1] - 3.0], time=1.0), _show(BADGE),
        _grab("egret", BADGE, BADGE_GRIP_EGRET, time=0.2), wait(0.3),
        cam(**SHOT_BADGE, t=1.4),
        _prop_to(BADGE, BADGE_HANDOFF, 1.4),
        wait(0.4),
        _face("egret", ""),   # 交掛牌這一拍才笑一下
        say("egret", "原帳就在樓上。小鬼妳先上去好不好？我……，我在這裡休息一下。"),
        wait(1.0),
        _grab("rin", BADGE, BADGE_GRIP_RIN, time=0.9), wait(0.3),
        _let_go("egret", time=1.6, wait_for=False),
        wait(0.6),
        _prop_to(BADGE, BADGE_HELD, 1.1),
        _face("egret", "hurt"),
        wait(1.4),
        # 拉回遠景：兩個人和地上的紅光，天窗的雨一直下
        cam(**SHOT_OPEN, t=4.5), wait(4.8),
        fade(1.0, 2.5),
    )


def add_rail_handoff(source, dispatch, *, when, completion):
    """取代原本疊在關卡上的 ch4_t_egret_handoff：同一個 id、觸發與完成旗標，改成舞台演出。"""
    dispatch["egret_at_rail"] = ["ch4_t_egret_handoff"]
    source.add("ch4_t_egret_handoff", "10", steps=handoff_steps(),
               when=when, mode="animated", completion=completion, silence_music=True)

