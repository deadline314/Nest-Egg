"""CH5-3 同一個數字（ST-71；設計 CUTSCENE_PLAN CH5-3）：葉在當舖櫃台開出保密要約，約 45 秒（要約加拒簽）。

480,000 第三次換了意思：晴岸一間房子的價錢、記憶的贖回費，現在是封口費。現有台詞照用，補上舞台與鏡頭：
- 要約：凜走過來時，那張要約已經平放在她平常站著寫本子的位置（櫃台前 x≈300，序章起凜都在這裡寫），葉站在旁邊。
  三句台詞各切到說話的人；最後切到要約的特寫，480,000 和凜的代碼 R-0417、空著的簽名線，選項在這張紙上出現。
  要約是有選項的場景，故事合約（tools/story/story_contracts.py）只准選項前有舞台、演員與台詞，
  所以換鏡頭用重新載入同一個舞台，紙用舞台的初始位置擺好，不在這裡做手的動作。
- 拒簽：凜把紙推回葉那一側，說完；葉用指尖把它再推回凜寫本子的位置，說桌上的文件可以再看。凜轉身，紙留在櫃台上
  （關卡裡那份文件之後仍在桌上可以讀，葉也還在店裡）。
特寫由 tools/assets/build_ch5_offer_insert.py 畫，和 CH5-2 的附頁特寫同一種紙、同一種字。
"""
from __future__ import annotations

from dataclasses import replace

from build_ch1_story import actor, cam, face, fade, letterbox, move, sfx, stage, wait
from ch2_stages import Stage, derived

STAGE_ID = "ch5_offer_counter"
INSERT_ID = "ch5_offer_insert"
FLOOR = 348
RIN_SCALE, YE_SCALE = 3.4, 3.6        # 葉和第三章辦公室一樣與老 K 同一個縮放
SHEET = "offer_sheet"
SHEET_ART = "res://art/environment/stages/ch4_homecoming_ledger_flat.png"   # 平放在櫃台上的紙（第四章、CH5-2 同一張）
SHEET_SCALE = 0.21
# 紙在貼圖的 y 60～87、樞紐 84：放在 y 204 時紙落在 199～205，正好是櫃台前緣（y 203 起）上面看得到的櫃面
RIN_SPOT = [305.0, 204.0]         # 凜平常站著寫本子的位置前面（shop_staging：凜站 x=300 寫字）
SHEET_BACK = [284.0, 204.0]       # 凜推回葉那一側
SHEET_GRIP = [48.0, 60.0]         # 手按在紙上（貼圖像素）
SHEET_PIVOT = [48.0, 84.0]
YE_X, RIN_X = 250.0, 400.0        # 葉站在紙的左邊（她那一側），凜在右邊（店門那一側）
RIN_CLEAR_X = 352.0               # 說完退半步，讓出紙前面的位置
RIN_PUSH_X = 324.0                # 凜走到紙旁邊把它推回去（手在櫃面高度往前約 40 像素以內搆得到）
DOWN = 1.63
RIN_PALM, YE_PALM = [73, 40], [64, 39]

SHOT_WIDE = dict(x=320.0, y=290.0, zoom=0.88)   # 店面遠景；腳底在對話框之上（人在櫃台前，腳看得到）
# 說話的人的中景。對話框在下方時，畫面裡每個人胸口以上都要在框的上緣之上（TextBoxPlacement 的檢查），
# 這兩個人身高約 200，zoom 1.8 時沒有一個鏡頭高度同時放得下頭和框，所以用 1.5、鏡頭中心 226（頭頂離黑邊約 12 像素）
SHOT_YE = dict(x=262.0, y=226.0, zoom=1.5)
SHOT_RIN = dict(x=388.0, y=226.0, zoom=1.5)
TALK_FEET = 210.0
SHOT_COUNTER = dict(x=296.0, y=196.0, zoom=2.2)  # 沒有台詞：櫃台面、紙和手
COUNTER_FEET = 219.0

INSERT_POS, INSERT_SCALE = (64.0, 36.0), 0.4
FIGURE_FOCUS = (INSERT_POS[0] + 640 * INSERT_SCALE, INSERT_POS[1] + 330 * INSERT_SCALE)
OFFER_ART = "res://art/environment/scene_props/ch5_offer/ch5_offer__page.png"


def _layers() -> tuple[dict, ...]:
    return (
        {"kind": "sprite", "id": SHEET, "path": SHEET_ART, "pos": list(RIN_SPOT), "scale": SHEET_SCALE,
         "pivot": list(SHEET_PIVOT), "source_width": 96, "filter": "linear", "modulate": "#c7b795",
         "support": "平放在櫃台面上（紙在 y 199～205），被手推著沿櫃台滑"},
        {"kind": "window_rain", "windows": [[606.0, 70.0, 90.0, 250.0]], "inside": True},
    )


STAGE = derived(STAGE_ID, "ch1_pawnshop_front", _layers(), scale=RIN_SCALE,
                shot=(SHOT_WIDE["x"], SHOT_WIDE["y"], SHOT_WIDE["zoom"]))
STAGE = replace(STAGE, layers=tuple({**layer, "visible": True} if layer.get("id") == "shop_counter_front" else layer
                                    for layer in STAGE.layers))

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
    if prop:
        step.update(space="prop", prop=prop)
    return step


def _let_go(who, time=0.3, wait_for=True):
    return dict(do="reach", id=who, hand="front", release=True, time=time, wait=wait_for)


def _slide(who: str, to, time: float, volume: float = -18.0) -> tuple:
    """手按在紙上、沿著櫃台推過去、放開；紙平放停在 to。"""
    return (
        _reach(who, SHEET_GRIP, time=0.4, prop=SHEET),
        dict(do="prop_hold", id=SHEET, actor=who, hand="front", point=SHEET_GRIP, follow_rotation=False),
        sfx("felt_slide", volume),
        # 拿著的紙跟著手走：手移到紙在終點時握著的那一點
        _reach(who, [to[0] + (SHEET_GRIP[0] - SHEET_PIVOT[0]) * SHEET_SCALE, to[1] + (SHEET_GRIP[1] - SHEET_PIVOT[1]) * SHEET_SCALE],
               time=time),
        dict(do="prop_release", id=SHEET),
        dict(do="prop_move", id=SHEET, to=list(to), time=0),
        _let_go(who, 0.35),
    )


def _cast() -> tuple:
    return (
        dict(actor("ye", "ye", YE_X, FLOOR, facing=1, scale=YE_SCALE), layer=2, hands_still=True),
        dict(actor("rin", "rin", RIN_X, FLOOR, facing=-1, scale=RIN_SCALE), layer=2, hands_still=True),
    )


def _shot(shot: dict, fade_in: float, feet: float = FLOOR) -> tuple:
    """換鏡頭＝重新載入舞台（選項前只准舞台、演員、台詞）：紙在凜寫本子的位置，兩人站回原位。"""
    scene = stage(STAGE_ID, shot["x"], shot["y"], zoom=shot["zoom"], fade_in=fade_in, feet=feet)
    scene["props"] = {SHEET: {"pos": list(RIN_SPOT)}}
    return (scene, *_cast())


def offer_steps(say, lines) -> tuple:
    """要約已經在凜寫本子的位置 → 三句台詞各給說話的人 → 要約特寫，選項出現在這張紙上。"""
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
    """凜把紙推回葉那一側 → 葉用指尖再推回來 → 凜轉身，紙留在櫃台上。"""
    (rin_who, rin), (ye_who, ye) = lines
    return (
        *_shot(SHOT_WIDE, 0.4),
        letterbox(),
        wait(0.4),
        cam(**SHOT_COUNTER, t=0.0, feet=COUNTER_FEET),
        move("rin", RIN_PUSH_X, FLOOR, t=0.7), face("rin", -1),
        *_slide("rin", SHEET_BACK, 0.8),
        cam(**SHOT_RIN, t=0.0, feet=TALK_FEET),
        say(rin_who, rin),
        cam(**SHOT_COUNTER, t=0.0, feet=COUNTER_FEET),
        move("rin", RIN_CLEAR_X, FLOOR, t=0.6) | {"facing": -1},   # 退半步，葉的手才不會推到凜胸前
        *_slide("ye", RIN_SPOT, 0.9, volume=-20.0),
        cam(**SHOT_YE, t=0.0, feet=TALK_FEET),
        say(ye_who, ye),
        # 凜轉身；紙留在她寫本子的位置
        face("rin", 1), wait(0.5),
        move("rin", RIN_X + 20.0, FLOOR, t=1.4, wait_for=False),   # 走開兩步，紙露出來
        cam(**SHOT_COUNTER, t=2.6, feet=COUNTER_FEET),
        wait(2.8),
        fade(1.0, 1.2),
    )
