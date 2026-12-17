"""CH5-1 調查現場（ST-71；設計 CUTSCENE_PLAN CH5-1）：第五章一進當舖時的開場，約 35 秒。

深夜，店裡只亮著櫃台上的吊燈，門外在下雨。老 K 說樓下又在滲水，打開櫃台後面的鐵門下樓；凜站在櫃台後面聽，
他的腳步一階一階變小，直到聽不見。她把櫃台的抽屜一格一格拉開，越拉越快；再轉向貨架，把綁在架緣的標籤一張張翻過來：
前兩張寫著老 K 的字，第三張只剩印好的格線。她捏著那張空白標籤不動，樓下傳來一聲管子的悶響，她放手，淡出。
只有老 K 一句台詞；她在查他，這件事交給動作。之後對照四張標籤、盤點板的部分照舊在關卡裡做。
"""
from __future__ import annotations

from dataclasses import replace

from build_ch1_story import actor, cam, face, fade, letterbox, move, sfx, stage, wait
from ch1_closure import say
from ch2_stages import derived

STAGE_ID = "ch5_shop_search"
FLOOR = 348
RIN_SCALE, K_SCALE = 3.4, 3.6          # 和第一章店面同一套（櫃台後是第 0 組，櫃台前緣夾在中間）
ART = "res://art/environment/scene_props/ch5_shop/ch5_shop__tag_%s.png"

K_X = 150.0               # 櫃台後左邊，靠著往地下室的鐵門
K_DOOR_X = 0.0            # 走到門口
K_GONE_X = -60.0          # 進門以後
RIN_X = 400.0             # 櫃台後右邊，收銀抽屜在她身前
# 櫃台裡面的抽屜把手：她面向左、往左一格一格拉（櫃台前緣擋住，只看到手伸下去）；(站的位置, 把手)
DRAWERS = ((400.0, (378.0, 240.0)), (374.0, (352.0, 244.0)), (348.0, (326.0, 240.0)))
DOWN = 1.63               # 手往櫃台裡伸的方向（同第四章回到當舖伸向桌面）
PULL = 12.0               # 拉開的距離（往她自己那邊，面向左所以是 +x）
TAG_Y = 176.0             # 貨架下層的架緣
TAGS = (("tag_a", 306.0, "written"), ("tag_b", 270.0, "written"), ("tag_c", 234.0, "blank"))
TAG_PIVOT, TAG_SCALE = [32.0, 0.0], 0.16   # 約 7×13 公分（凜 1.7 公尺 ≈ 200 像素）
RIN_PALM = [73, 40]
TAG_GRIP = [32, 70]       # 捏著標籤下半部（貼圖像素）

# 兩人都在櫃台後面，腳被櫃台擋住：遠景的地面線用櫃台上緣附近，鏡頭往上拍到吊燈與整面貨架
SHOT_WIDE = dict(x=300.0, y=215.0, zoom=0.88)
WIDE_FEET = 262.0
SHOT_RIN = dict(x=380.0, y=178.0, zoom=2.6)            # 凜的臉，聽樓下的腳步
RIN_FEET = 196.0
SHOT_WORK = dict(x=320.0, y=172.0, zoom=1.9)           # 她、櫃台上緣與後面的貨架：拉抽屜、翻標籤；櫃台前緣只留一條
WORK_FEET = 198.0
SHOT_TAG = dict(x=250.0, y=180.0, zoom=3.0)            # 空白的那張和她的臉
TAG_FEET = 197.0


def _layers() -> tuple[dict, ...]:
    tags = tuple({"kind": "sprite", "id": ident, "path": ART % "back", "pos": [x, TAG_Y], "scale": TAG_SCALE,
                  "pivot": TAG_PIVOT, "source_width": 64, "filter": "linear",
                  "states": {face: {"path": ART % face}},
                  "support": "用細繩綁在貨架下層的架緣，垂在架子前面"} for ident, x, face in TAGS)
    return tags + (
        {"kind": "window_rain", "windows": [[606.0, 70.0, 90.0, 250.0]], "inside": True},   # 門右邊的玻璃窗外在下雨
    )


STAGE = derived(STAGE_ID, "ch1_pawnshop_front", _layers(), scale=RIN_SCALE,
                shot=(SHOT_WIDE["x"], SHOT_WIDE["y"], SHOT_WIDE["zoom"]))
STAGE = replace(STAGE, layers=tuple({**layer, "visible": True} if layer.get("id") == "shop_counter_front" else layer
                                    for layer in STAGE.layers))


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
    """走到那一格前，手伸進櫃台拉開抽屜：伸下去、拉向自己、放開。"""
    x, y = handle
    return (move("rin", stand, FLOOR, t=0.3), face("rin", -1),
            _reach([x, y], time=0.3, angle=DOWN), sfx("drawer_pull", -14), _reach([x + PULL, y], time=0.26, angle=DOWN),
            _let_go(0.18), wait(pause))


def _flip(ident: str, x: float, face_state: str, look: float) -> tuple:
    """走到那張標籤前、捏住、翻過來看。"""
    return (move("rin", x + 34.0, FLOOR, t=0.5), face("rin", -1),
            _reach(TAG_GRIP, time=0.35, prop=ident), sfx("foley_paper", -20),
            dict(do="prop", id=ident, state=face_state), wait(look))


K_LINE = "樓下又在滲水，我下去看看。妳先去睡吧。"


def search_steps():
    return (
        fade(1.0, 0.0),
        stage(STAGE_ID, SHOT_WIDE["x"], SHOT_WIDE["y"], zoom=SHOT_WIDE["zoom"], fade_in=0.0, feet=WIDE_FEET),
        dict(actor("old_k", "old_k", K_X, FLOOR, facing=1, scale=K_SCALE), layer=0, hands_still=True),
        dict(actor("rin", "rin", RIN_X, FLOOR, facing=-1, scale=RIN_SCALE), layer=0, hands_still=True),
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
        wait(1.6),
        # 抽屜一格一格拉開，越拉越快
        cam(**SHOT_WORK, t=0.0, feet=WORK_FEET),
        wait(0.4),
        *_drawer(*DRAWERS[0], 0.8),
        *_drawer(*DRAWERS[1], 0.4),
        *_drawer(*DRAWERS[2], 0.5),
        # 轉向貨架，把標籤一張張翻過來
        *_flip("tag_a", TAGS[0][1], TAGS[0][2], 1.0), _let_go(0.2),
        *_flip("tag_b", TAGS[1][1], TAGS[1][2], 0.6), _let_go(0.2),
        *_flip("tag_c", TAGS[2][1], TAGS[2][2], 0.8),
        # 第三張只剩格線：她慢慢放手，標籤垂回原處，鏡頭推到那張空白和她的臉
        _let_go(0.9),
        cam(**SHOT_TAG, t=1.8, feet=TAG_FEET),
        wait(2.6),
        sfx("mat_metal", -30), wait(2.2),    # 樓下的管子悶響一聲，他還在下面
        fade(1.0, 1.4),
    )
