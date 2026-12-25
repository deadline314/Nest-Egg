"""CH5-3 同一個數字（ST-71，NE-575 改演在關卡的店面；設計 CUTSCENE_PLAN CH5-3）：葉在當舖的工作桌開出保密要約，約 45 秒。

480,000 第三次換了意思：晴岸一間房子的價錢、記憶的贖回費，現在是封口費。
- 要約：那張要約已經放在工作桌的紙疊上，就是關卡裡玩家之後讀它的地方；凜在桌子左邊，葉站在桌子右邊（關卡的位置）。
  三句台詞各切到說話的人；最後切到要約的特寫，480,000 和凜的代碼 R-0417、空著的簽名線，選項在這張紙上出現。
  要約是有選項的場景，故事合約（tools/story/story_contracts.py）只准選項前有舞台、演員與台詞，
  所以換鏡頭用重新載入同一個舞台，紙用舞台的初始位置擺好，不在這裡做手的動作。
- 拒簽：凜走到桌邊，彎腰把紙往葉那一側推一張紙的寬度，退回去說完；葉走近，用指尖把它推回紙疊上，說桌上的文件可以再看。
  凜轉身，紙留在原處（關卡裡那份文件之後仍在桌上可以讀，葉也還在店裡）。
桌面只到大腿，兩個人都要彎腰才碰得到（站位用 tools/s13_contact_probe 量）。
特寫由 tools/assets/build_ch5_offer_insert.py 畫，和 CH5-2 的附頁特寫同一種紙、同一種字。
"""
from __future__ import annotations

from build_ch1_story import actor, cam, face, fade, letterbox, move, pose, sfx, stage, wait
from ch2_stages import Stage
from shop_level import FEET, FLOOR, SCALE, lean_on_counter, off_counter, shop_layers, shop_stage

STAGE_ID = "ch5_offer_counter"
INSERT_ID = "ch5_offer_insert"
SHEET = "offer_sheet"
SHEET_ART = "res://art/environment/stages/ch4_homecoming_ledger_flat.png"   # 平放的紙（第四章、CH5-2 同一張）
SHEET_SCALE = 0.16                # 約 20 公分寬（凜 1.7 公尺 ≈ 116 像素）
SHEET_SPOT = [420.0, 250.0]       # 工作桌的紙疊上（關卡 62 欄）
SHEET_BACK = [434.0, 252.0]       # 凜推回葉那一側
SHEET_GRIP = [48.0, 60.0]         # 手按在紙上（貼圖像素）
SHEET_PIVOT = [48.0, 84.0]
RIN_X, YE_X = 344.0, 522.0        # 桌子左邊、右邊
RIN_PUSH_X, YE_PUSH_X = 416.0, 447.0   # 彎腰推紙時站的地方；手要落在膝蓋前面，不然看起來像撐著膝蓋
DOWN = 1.4
RIN_PALM, YE_PALM = [73, 40], [64, 39]

SHOT_WIDE = dict(x=432.0, y=214.0, zoom=1.5)
SHOT_YE = dict(x=514.0, y=230.0, zoom=2.2)
SHOT_RIN = dict(x=352.0, y=230.0, zoom=2.2)
TALK_FEET = 252.0
SHOT_TABLE = dict(x=430.0, y=230.0, zoom=2.2)    # 沒有台詞：桌面、紙和手

INSERT_POS, INSERT_SCALE = (64.0, 36.0), 0.4
FIGURE_FOCUS = (INSERT_POS[0] + 640 * INSERT_SCALE, INSERT_POS[1] + 330 * INSERT_SCALE)
OFFER_ART = "res://art/environment/scene_props/ch5_offer/ch5_offer__page.png"


_LEVEL, _SHOP = shop_layers("ch5_pawnshop_offer")

STAGE = shop_stage(STAGE_ID, (
    *_SHOP,
    {"kind": "sprite", "id": SHEET, "path": SHEET_ART, "pos": list(SHEET_SPOT), "scale": SHEET_SCALE,
     "pivot": list(SHEET_PIVOT), "source_width": 96, "filter": "linear", "modulate": "#c7b795",
     "support": "arms_workbench"},
), SHOT_WIDE, furniture=(dict(id="arms_workbench", kind="table", rect=[378.0, 253.0, 101.0, 39.0],
                                 exempt="工作桌照關卡同一個大小，和擺設的登記一樣"),))

INSERT = Stage(
    ident=INSERT_ID, floor=330.0, scale=1.0, shot=(320.0, 180.0, 1.0),
    layers=(
        {"kind": "gradient", "top": "#100c08", "bottom": "#241a10", "parallax": 0.0},
        {"kind": "sprite", "id": "offer_page", "path": OFFER_ART, "pos": list(INSERT_POS), "scale": INSERT_SCALE,
         "source_width": 1280, "filter": "linear", "lighting": "baked"},
    ),
)


def _reach(who, to, time=0.4, prop=None, wait_for=True):
    step = dict(do="reach", id=who, hand="front", to=list(to), time=time, wait=wait_for, angle=DOWN,
                contact=RIN_PALM if who == "rin" else YE_PALM)
    if who == "rin":
        step["grip"] = False  # 攤開手按著推，不是捏起來
    if prop:
        step.update(space="prop", prop=prop)
    return step


def _let_go(who, time=0.3, wait_for=True):
    return dict(do="reach", id=who, hand="front", release=True, time=time, wait=wait_for)


def _slide(who: str, x: float, to, time: float, volume: float = -18.0) -> tuple:
    """站在 x，彎腰，空著的手撐桌面，另一手按在紙上、沿著桌面推過去、放開，站直；紙平放停在 to。"""
    return (
        pose(who, "stoop", pose_reason="彎下來推桌上的紙。", pose_support="兩腳踩著店裡的地板，空著的手撐在桌上。"), wait(0.3),
        lean_on_counter(who, x), wait(0.4),
        _reach(who, SHEET_GRIP, time=0.4, prop=SHEET),
        dict(do="prop_hold", id=SHEET, actor=who, hand="front", point=SHEET_GRIP, follow_rotation=False),
        sfx("felt_slide", volume),
        # 拿著的紙跟著手走：手移到紙在終點時握著的那一點
        _reach(who, [to[0] + (SHEET_GRIP[0] - SHEET_PIVOT[0]) * SHEET_SCALE, to[1] + (SHEET_GRIP[1] - SHEET_PIVOT[1]) * SHEET_SCALE],
               time=time),
        dict(do="prop_release", id=SHEET),
        dict(do="prop_move", id=SHEET, to=list(to), time=0),
        off_counter(who), _let_go(who, 0.35), pose(who, "idle"), wait(0.4),
    )


def _cast() -> tuple:
    return (
        dict(actor("ye", "ye", YE_X, FLOOR, facing=-1, scale=SCALE), hands_still=True),
        dict(actor("rin", "rin", RIN_X, FLOOR, facing=1, scale=SCALE), hands_still=True),
    )


def _shot(shot: dict, fade_in: float, feet: float = FEET) -> tuple:
    """換鏡頭＝重新載入舞台（選項前只准舞台、演員、台詞）：紙在紙疊上，兩人站回原位。"""
    scene = stage(STAGE_ID, shot["x"], shot["y"], zoom=shot["zoom"], fade_in=fade_in, feet=feet)
    scene["props"] = {SHEET: {"pos": list(SHEET_SPOT)}}
    return (scene, *_cast())


def offer_steps(say, lines) -> tuple:
    """要約已經在桌上 → 三句台詞各給說話的人 → 要約特寫，選項出現在這張紙上。"""
    (ye1_who, ye1), (rin_who, rin), (ye2_who, ye2) = lines
    insert = stage(INSERT_ID, FIGURE_FOCUS[0], FIGURE_FOCUS[1] + 30.0, zoom=1.35, fade_in=0.5)
    return (
        *_shot(SHOT_WIDE, 1.2),
        say(ye1_who, ye1),
        *_shot(SHOT_RIN, 0.0, TALK_FEET),
        say(rin_who, rin),
        *_shot(SHOT_YE, 0.0, TALK_FEET),
        say(ye2_who, ye2),
        insert,   # 同一個 480,000，凜的代碼和空著的簽名線
    )


def decline_steps(say, lines) -> tuple:
    """凜把紙推回葉那一側 → 葉用指尖再推回來 → 凜轉身，紙留在桌上。"""
    (rin_who, rin), (ye_who, ye) = lines
    return (
        *_shot(SHOT_WIDE, 0.4),
        letterbox(),
        wait(0.4),
        dict(cam(**SHOT_TABLE, t=1.0, feet=TALK_FEET), wait=False),
        move("rin", RIN_PUSH_X, FLOOR, t=1.0),
        *_slide("rin", RIN_PUSH_X + 2.0, SHEET_BACK, 0.8),
        dict(cam(**SHOT_RIN, t=0.9, feet=TALK_FEET), wait=False),
        move("rin", RIN_X, FLOOR, t=1.0), face("rin", 1), wait(0.2),
        say(rin_who, rin),
        cam(**SHOT_WIDE, t=0.0, feet=FEET),
        wait(0.6),
        dict(cam(**SHOT_TABLE, t=1.1, feet=TALK_FEET), wait=False),
        move("ye", YE_PUSH_X, FLOOR, t=1.1),
        *_slide("ye", YE_PUSH_X - 6.0, SHEET_SPOT, 0.9, volume=-20.0),
        dict(cam(**SHOT_YE, t=1.0, feet=TALK_FEET), wait=False),
        move("ye", YE_X, FLOOR, t=1.1), face("ye", -1), wait(0.2),
        say(ye_who, ye),
        # 凜轉身走開；紙留在桌上
        cam(**SHOT_WIDE, t=0.0, feet=FEET),
        face("rin", -1), wait(0.5),
        move("rin", RIN_X - 60.0, FLOOR, t=1.8, wait_for=False),
        cam(**SHOT_TABLE, t=2.6, feet=TALK_FEET),
        wait(2.8),
        fade(1.0, 1.2),
    )
