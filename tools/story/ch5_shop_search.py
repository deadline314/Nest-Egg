"""CH5-1 調查現場（ST-71，NE-575 改演在關卡的店面；設計 CUTSCENE_PLAN CH5-1）：第五章一進當舖時的開場，約 35 秒。

深夜，店裡只亮著櫃台和押品架上的燈。老K說樓下又在滲水，打開櫃台左邊的鐵門下樓；凜站在櫃台後面聽，
他的腳步一階一階變小，直到聽不見。她把櫃台的抽屜一格一格拉開，越拉越快；再走到左邊的押品架，把架緣的標籤一張張翻過來：
前兩張寫著老K的字，第三張只剩印好的格線。切到三張標籤的特寫（架上只有幾個像素寬，有字和空白要在特寫裡才分得出來；
tools/assets/build_ch5_tags_insert.py 畫，和第四章的便條同一種紙、同一支藍色原子筆），停一拍，鏡頭慢慢靠向空白的那張；
再切回她的臉，她慢慢放手，樓下傳來一聲管子的悶響，淡出。
老K一句、凜一句；她在查他，這件事交給動作。凜那一句接第四章鷺的承諾（ST-75）：第三章告訴過鷺備份的事，才有「一起去問他」。之後店裡跳電、拿燈找痕跡的部分在關卡裡做（NE-586），用的是同一座架子和櫃台。
"""
from __future__ import annotations

from build_ch1_story import actor, cam, face, fade, letterbox, move, pose, sfx, stage, wait
from ch1_closure import say
from ch2_stages import Stage
from shop_level import BEHIND_COUNTER, COUNTER, FLOOR, SCALE, shop_layers, shop_stage

STAGE_ID = "ch5_shop_search"
ART = "res://art/environment/scene_props/ch5_shop/ch5_shop__tag_%s.png"
INSERT_ID = "ch5_tags_insert"
INSERT_ART = "res://art/environment/scene_props/ch5_shop/ch5_shop__tags_close.png"
INSERT_POS, INSERT_SCALE = (64.0, 36.0), 0.4
INSERT_RIGHT = INSERT_POS[0] + 1280 * INSERT_SCALE
BLANK_FOCUS = (INSERT_POS[0] + 950 * INSERT_SCALE, INSERT_POS[1] + 420 * INSERT_SCALE)   # 空白的那張（貼圖 950, 420）

DOOR = "basement_door__locked_iron_door"
ON_COUNTER = ("pawnshop_front__locked_ledger_box", "pawnshop_front__fee_ledger_flat")
# 櫃台和檯面上的東西夾在演員之間：凜站在櫃台後面（第 0 組），腿被櫃台擋住
LEVEL, _SHOP = shop_layers("ch5_pawnshop_shelves", replace={
    DOOR: {"id": "basement_door", "actor_slot": 3, "states": {"open": {"path": "res://art/environment/scene_props/basement_door/basement_door__iron_doorway_open.png"}}},
    COUNTER: {"actor_slot": 1}, **{ident: {"actor_slot": 1} for ident in ON_COUNTER}})

K_X = -96.0               # 鐵門右邊，牆上的樂器前面
K_DOOR_X = -170.0         # 走到門口
K_GONE_X = -214.0         # 進門以後
RIN_X = 252.0             # 櫃台後面的右端
# 櫃台裡面的抽屜：她面向左、往左一格一格拉（櫃台擋住，只看到她彎腰、手伸下去）；(站的位置, 把手)
DRAWERS = ((252.0, (240.0, 246.0)), (216.0, (204.0, 246.0)), (180.0, (168.0, 246.0)))
DOWN = 1.6                # 手往櫃台裡伸的方向
PULL = 8.0                # 拉開的距離（往她自己那邊，面向左所以是 +x）
TAG_Y = 208.0             # 押品架第四層的架緣，手抬到胸口的高度
TAGS = (("tag_a", -392.0, "written"), ("tag_b", -428.0, "written"), ("tag_c", -464.0, "blank"))
TAG_PIVOT, TAG_SCALE = [32.0, 0.0], 0.09   # 約 8 公分寬（凜 1.7 公尺 ≈ 116 像素）
TAG_STAND = 20.0          # 站在標籤右邊多遠
RIN_PALM = [73, 40]
TAG_GRIP = [32, 70]       # 捏著標籤下半部（貼圖像素）

SHOT_WIDE = dict(x=32.0, y=205.0, zoom=1.3)
WIDE_FEET = 236.0
SHOT_RIN = dict(x=198.0, y=216.0, zoom=2.6)            # 凜的臉，聽樓下的腳步
RIN_FEET = 235.0
SHOT_WORK = dict(x=162.0, y=220.0, zoom=2.0)           # 她和櫃台：一格一格拉抽屜
WORK_FEET = 244.0
SHOT_SHELF = dict(x=-385.0, y=212.0, zoom=1.7)         # 押品架和她：翻標籤
SHELF_FEET = 241.0
SHOT_TAG = dict(x=-452.0, y=212.0, zoom=2.8)           # 空白的那張和她的臉
TAG_FEET = 229.0

STAGE = shop_stage(STAGE_ID, (
    *_SHOP,
    *({"kind": "sprite", "id": ident, "path": ART % "back", "pos": [x, TAG_Y], "scale": TAG_SCALE,
       "pivot": TAG_PIVOT, "source_width": 64, "filter": "linear", "states": {side: {"path": ART % side}},
       "support": "用細繩綁在押品架的架緣，垂在架子前面"} for ident, x, side in TAGS),
), SHOT_WIDE)


INSERT = Stage(
    ident=INSERT_ID, floor=330.0, scale=1.0, shot=(320.0, 180.0, 1.0),
    layers=(
        {"kind": "gradient", "top": "#0c0806", "bottom": "#1a120c", "parallax": 0.0},
        {"kind": "sprite", "id": "tags_close", "path": INSERT_ART, "pos": list(INSERT_POS), "scale": INSERT_SCALE,
         "source_width": 1280, "filter": "linear", "lighting": "baked"},
    ),
)


def _reach(to, time=0.4, prop=None, wait_for=True, angle=None) -> dict:
    step = dict(do="reach", id="rin", hand="front", to=list(to), time=time, wait=wait_for, contact=RIN_PALM)
    if prop:
        step.update(space="prop", prop=prop)
    if angle is not None:
        step["angle"] = angle
    return step


def _let_go(time=0.3, wait_for=True) -> dict:
    return dict(do="reach", id="rin", hand="front", release=True, time=time, wait=wait_for)


def _door(state: str) -> dict:
    return dict(do="prop", id="basement_door", state=state)


def _drawer(stand: float, handle, pause: float) -> tuple:
    """走到那一格前，彎腰把手伸進櫃台拉開抽屜：伸下去、拉向自己、放開，站直。"""
    x, y = handle
    return (move("rin", stand, BEHIND_COUNTER, t=0.4), face("rin", -1),
            pose("rin", "stoop", pose_reason="彎下來拉櫃台裡的抽屜。", pose_support="兩腳踩著櫃台後面的地板。"), wait(0.45),
            _reach([x, y], time=0.3, angle=DOWN), sfx("drawer_pull", -14), _reach([x + PULL, y], time=0.26, angle=DOWN),
            _let_go(0.18), pose("rin", "idle"), wait(pause))


def _flip(ident: str, x: float, face_state: str, look: float) -> tuple:
    """走到那張標籤前、捏住、翻過來看。"""
    return (move("rin", x + TAG_STAND, FLOOR, t=0.5), face("rin", -1),
            _reach(TAG_GRIP, time=0.35, prop=ident), sfx("foley_paper", -20),
            dict(do="prop", id=ident, state=face_state), wait(look))


def _back_to_tag() -> tuple:
    """從特寫切回店裡（換舞台會清掉演員與道具狀態）：三張都翻成正面，凜站在第三張前面、手捏著它。"""
    scene = stage(STAGE_ID, SHOT_TAG["x"], SHOT_TAG["y"], zoom=SHOT_TAG["zoom"], fade_in=0.0, feet=TAG_FEET)
    scene["props"] = {ident: {"state": state} for ident, _x, state in TAGS}
    return (
        scene,
        dict(actor("rin", "rin", TAGS[2][1] + TAG_STAND, FLOOR, facing=-1, scale=SCALE), layer=0, hands_still=True),
        _reach(TAG_GRIP, time=0.0, prop="tag_c"),
    )


TOLD_EGRET = "ch3_told_egret_trade"
K_LINE = "樓下好像又在漏水了，我下去看一下。妳先去睡喔。"


def search_steps():
    return (
        fade(1.0, 0.0),
        stage(STAGE_ID, SHOT_WIDE["x"], SHOT_WIDE["y"], zoom=SHOT_WIDE["zoom"], fade_in=0.0, feet=WIDE_FEET),
        dict(actor("old_k", "old_k", K_X, FLOOR, facing=1, scale=SCALE), layer=0, hands_still=True),
        dict(actor("rin", "rin", RIN_X, BEHIND_COUNTER, facing=-1, scale=SCALE), layer=0, hands_still=True),
        letterbox(), fade(0.0, 1.4),
        wait(0.8),
        say("old_k", K_LINE),
        # 他開門下樓
        face("old_k", -1), move("old_k", K_DOOR_X, FLOOR, t=2.2),
        sfx("door_steel_open", -14), _door("open"), wait(0.5),
        move("old_k", K_GONE_X, FLOOR, t=0.9), {"do": "remove", "id": "old_k"},
        sfx("door_steel_close", -16), _door("default"),
        # 她聽著，腳步一階一階變小
        cam(**SHOT_RIN, t=0.0, feet=RIN_FEET),
        *(step for db in (-16, -19, -22, -25, -28, -31) for step in (sfx("step_concrete", db), wait(0.5))),
        wait(1.2),
        {"do": "branch", "when": {"flag": TOLD_EGRET, "equals": True},
         "steps": [say("rin", "鷺姐本來說好，今天要陪我一起去問他的。")], "else_steps": [say("rin", "……他每次要下樓，都說是在漏水。")]},
        wait(0.6),
        # 抽屜一格一格拉開，越拉越快
        cam(**SHOT_WORK, t=0.0, feet=WORK_FEET),
        wait(0.4),
        *_drawer(*DRAWERS[0], 0.8),
        *_drawer(*DRAWERS[1], 0.4),
        *_drawer(*DRAWERS[2], 0.5),
        # 走到左邊的押品架，把標籤一張張翻過來
        dict(cam(SHOT_WIDE["x"] - 102.0, SHOT_WIDE["y"], zoom=SHOT_WIDE["zoom"], t=1.6, feet=WIDE_FEET), wait=False),
        move("rin", -40.0, BEHIND_COUNTER, t=1.8),
        actor("rin", "rin", -300.0, FLOOR, facing=-1, scale=SCALE) | {"layer": 0, "hands_still": True},
        cam(**SHOT_SHELF, t=0.0, feet=SHELF_FEET),
        move("rin", TAGS[0][1] + TAG_STAND, FLOOR, t=0.7),
        *_flip("tag_a", TAGS[0][1], TAGS[0][2], 1.0), _let_go(0.2),
        *_flip("tag_b", TAGS[1][1], TAGS[1][2], 0.6), _let_go(0.2),
        *_flip("tag_c", TAGS[2][1], TAGS[2][2], 0.5),
        # 她看到的：三張並排，兩張有他的字，第三張只剩格線；停一拍，靠向空白的那張
        stage(INSERT_ID, 320, 180, zoom=1.25, fade_in=0.0),   # 1.25：特寫圖（512 寬）剛好填滿畫面
        wait(1.4),
        cam(min(BLANK_FOCUS[0], INSERT_RIGHT - 320.0 / 1.6), BLANK_FOCUS[1], zoom=1.6, t=2.4, wait_for=True),   # 不推出圖外
        wait(0.6),
        # 切回她的臉：手還捏著那張空白，慢慢放手，標籤垂回原處
        *_back_to_tag(),
        wait(0.5),
        _let_go(0.9),
        wait(1.6),
        sfx("mat_metal", -30), wait(2.2),    # 樓下的管子悶響一聲，他還在下面
        fade(1.0, 1.4),
    )
