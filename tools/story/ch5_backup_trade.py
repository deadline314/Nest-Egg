"""CH5-2 是我想付（ST-71；設計 CUTSCENE_PLAN CH5-2）。

地下室，錨椅旁。凜站在錨椅右邊，老K從樓梯口過來，把手擱在椅背上（他在這張椅子上坐過四十次）。
現有十句台詞照用，順序不變；台詞之間用沒有台詞的近景停住。最後一拍他走到放附頁的小桌子，手指壓著贖回附頁，
鏡頭切到附頁特寫：480,000，受錨者那一欄印著凜的代碼 R-0417，錨人那一欄的代碼和簽名都空著；
他在特寫上說還沒決定要不要贖回，鏡頭停在空著的那一欄，淡出。
附頁特寫由 tools/assets/build_ch5_appendix_insert.py 畫（只有代碼與數字，不用翻譯）。
「只問交換的條件」的短版用同一個舞台：只有那兩句，和同一個附頁收尾。

舞台就是關卡的地下室檔案間（NE-502，使用者決定以關卡為準）：背景是從那一區照下來的鐵櫃牆和燈光，擺設照地圖的位置放大 2.6 倍。
由左到右：老K起點（樓梯那一側，x110）→ 吊燈正下方的錨椅（左緣 x210，椅背在左邊）→ 讀取頭盔的支架 → 凜（面向左）
→ 煤油暖爐 → 放附頁的小桌子（關卡第 44 欄，玩家之後在同一張桌上讀附頁）→ 第 48 欄放生活筆記的桌子。
桌上立著翻開的帳本，贖回附頁靠在它前面；桌子矮，老K要彎腰才按得到它（站位範圍用 s13_contact_probe 量）。
台詞鏡頭最多 1.2 倍（腳底線限制下凜的頭才不會被上面的黑邊切掉），更近的都是沒有台詞的近景，另給腳底線。
"""
from __future__ import annotations

from build_ch1_story import actor, cam, face, fade, letterbox, move, pose, sfx, stage, wait
from ch2_stages import Stage
from level_set import LevelSet

STAGE_ID = "ch5_backup_trade"
INSERT_ID = "ch5_appendix_insert"
LEVEL_ID = "ch5_basement_archive"
FLOOR = 320.0
SCALE = 2.6
K_SCALE = round(SCALE * 3.6 / 3.4, 3)   # 老K比凜高一點（和當舖同一個比例）

K_START_X = 110.0         # 樓梯口
CHAIR_X = 210.0           # 錨椅左緣；椅背在左邊，面向右
K_CHAIR_X = 192.0         # 站在椅背後面，手擱在椅背上
RIN_X = 404.0             # 頭盔支架的右邊，不擋住它
CHAIR_BACK = [222.0, 226.0]        # 椅背上緣（貼圖約 (25, 5)）

SET = LevelSet(LEVEL_ID, floor=FLOOR, scale=SCALE, anchor="basement__anchor_chair", anchor_x=CHAIR_X)
TABLE_X = SET.at("basement__notebook_desk", 44)    # 放附頁的小桌子左緣
TABLE_TOP = FLOOR - 29 * SCALE                     # 桌面後緣離地 29（ch5_anchor_layout：貼圖上半是桌燈）
K_TABLE_X = TABLE_X - 20.0         # 彎腰時手搆得到附頁的範圍 591～638，靠左站才不擋住它
PAPER_WIDTH = 38.0                 # 附頁立在桌面上、靠著翻開的帳本（帳本 45.5×31.2）；下緣蓋住桌面前半的筆記
PAPER_POS = [round(TABLE_X + 1.5, 1), round(TABLE_TOP - 27.0, 1)]
PAPER_PRESS = [round(TABLE_X + 10.0, 1), round(TABLE_TOP - 19.0, 1)]
BULB = [230.0, 31.0]                               # 照片裡錨椅正上方的吊燈
HEATER = [round(SET.at("basement__kerosene_heater", 41) + 27.0, 1), 300.0]
K_PALM = [64, 39]

# 鏡頭（y 是鏡頭中心）
WIDE_FEET = 268.0         # 全景沒有台詞，腳底可以低一點，人和上面的吊燈一起放在畫面中間
SHOT_WIDE = dict(x=480, y=206, zoom=0.7)       # 整間檔案間：吊燈下的椅子和兩個人在左邊三分之一，右邊是暖爐和兩張小桌子
SHOT_RIN = dict(x=342, y=280, zoom=1.2)        # 凜說話（錨椅和頭盔在她左邊）
SHOT_K = dict(x=262, y=280, zoom=1.2)          # 老K說話（錨椅在他右邊）
SHOT_TWO = dict(x=300, y=282, zoom=1.15)       # 兩個人隔著錨椅
SHOT_TABLE = dict(x=520, y=282, zoom=1.2)      # 老K走到桌邊，凜在左邊，中間是暖爐
CLOSE_RIN = dict(x=425, y=208, zoom=2.1)       # 凜的臉（沒有台詞）；帶到前面的頭盔與背後暖爐的光
CLOSE_K = dict(x=214, y=184, zoom=2.6)         # 老K的臉，手在椅背上（沒有台詞）
RIN_FEET = 214.0
K_FEET = 203.0

# 附頁特寫鋪在舞台中間 512×288（同第四章帳本特寫）；錨人那一欄在貼圖 x 660～980、y 470～660。
# 鏡頭對準欄位中間偏下（貼圖 y 600），整欄才會停在台詞框上面
INSERT_POS, INSERT_SCALE = (64.0, 36.0), 0.4
ANCHOR_FOCUS = (INSERT_POS[0] + 820 * INSERT_SCALE, INSERT_POS[1] + 495 * INSERT_SCALE)   # 錨點欄（build_ch5_appendix_insert.ANCHOR_FOCUS）
ANCHOR_ZOOM = 1.7
# 鏡頭停在空著的錨點欄，但不推出特寫圖外（21:9 畫幅：看得到 640×274 的 1/zoom）
ANCHOR_CAM = (min(ANCHOR_FOCUS[0], INSERT_POS[0] + 1280 * INSERT_SCALE - 320.0 / ANCHOR_ZOOM),
              min(ANCHOR_FOCUS[1], INSERT_POS[1] + 720 * INSERT_SCALE - 137.0 / ANCHOR_ZOOM))
APPENDIX_ART = "res://art/environment/scene_props/ch5_appendix/ch5_appendix__page.png"
SHEET_ART = "res://art/environment/scene_props/ch5_appendix/ch5_appendix__sheet.png"
PAPER = "appendix_paper"

STAGE = Stage(
    ident=STAGE_ID, floor=FLOOR, scale=SCALE, shot=(SHOT_WIDE["x"], SHOT_WIDE["y"], SHOT_WIDE["zoom"]),
    layers=(
        {"kind": "gradient", "top": "#000000", "bottom": "#000000", "parallax": 0.0},
        *SET.layers(-96.0),
        # 光已經照在背景裡，這兩層只讓吊燈和暖爐的光微微地晃
        {"kind": "glow", "pos": BULB, "radius": 130, "color": "#ffd59a", "intensity": 0.6, "additive": True,
         "alpha": 0.22, "pulse": 0.04, "pulse_depth": 0.1},
        {"kind": "glow", "pos": HEATER, "radius": 60, "color": "#ff9a4a", "intensity": 0.5, "additive": True,
         "alpha": 0.3, "pulse": 0.7, "pulse_depth": 0.15},
        {"kind": "sprite", "id": PAPER, "path": SHEET_ART, "pos": PAPER_POS, "scale": round(PAPER_WIDTH / 156.0, 4),
         "source_width": 156, "filter": "linear", "support": "立在小桌子的桌面上，靠著翻開的帳本"},
    ),
    furniture=({"id": "anchor_chair", "kind": "high_back_chair", "rect": [CHAIR_X, round(FLOOR - 39.0 * SCALE, 1), round(31.3 * SCALE, 1), round(39.0 * SCALE, 1)]},),
)

INSERT = Stage(
    ident=INSERT_ID, floor=330.0, scale=1.0, shot=(320.0, 180.0, 1.0),
    layers=(
        {"kind": "gradient", "top": "#100c08", "bottom": "#241a10", "parallax": 0.0},
        {"kind": "sprite", "id": "appendix", "path": APPENDIX_ART, "pos": list(INSERT_POS), "scale": INSERT_SCALE,
         "source_width": 1280, "filter": "linear", "lighting": "baked"},
    ),
)

FACT = "葉說她要樣本，我就把妳的備份賣給她。她答應我不來查這張椅子，這樣妳死了，我還可以叫妳回來。"
DECISION = "我忘掉的那些可以拿回來。可是拿回來，妳死掉的那四十次，我也全部都要再想起來。……妳讓我想一想。"


def _reach(who, to, time=0.5, wait_for=True, angle=0.0):
    return dict(do="reach", id=who, hand="front", to=[round(to[0], 1), round(to[1], 1)], time=time, wait=wait_for,
                angle=angle, contact=K_PALM)


def _let_go(who, time=0.5, wait_for=True):
    return dict(do="reach", id=who, hand="front", release=True, time=time, wait=wait_for)


def _open(say_steps_k_at_chair: bool):
    """淡入地下室：凜在錨椅右邊；老K在樓梯口（長版）或已經站在椅背後面（短版）。"""
    k_x = K_CHAIR_X if say_steps_k_at_chair else K_START_X
    return (
        fade(1.0, 0.0),
        stage(STAGE_ID, SHOT_WIDE["x"], SHOT_WIDE["y"], zoom=SHOT_WIDE["zoom"], fade_in=0.0, feet=WIDE_FEET),
        dict(actor("old_k", "old_k", k_x, FLOOR, facing=1, scale=K_SCALE), layer=0, hands_still=True),
        dict(actor("rin", "rin", RIN_X, FLOOR, facing=-1, scale=SCALE), layer=1, hands_still=True),
        letterbox(), fade(0.0, 1.6), wait(1.6),
    )


def _appendix_ending(say):
    """老K走到放附頁的小桌子（從凜身後經過），手指壓著附頁 → 附頁特寫 → 鏡頭停在錨人那一欄，他說還沒決定。"""
    return (
        cam(**SHOT_TABLE, t=4.2, feet=FLOOR),
        move("old_k", K_TABLE_X, FLOOR, t=4.4), face("old_k", 1),
        pose("old_k", "stoop", pose_reason="桌子只到膝蓋上面，彎腰才按得到桌上的附頁。", pose_support="兩腳踩在地下室的地上，手指壓在靠著帳本的附頁上。"),
        wait(0.9),
        _reach("old_k", PAPER_PRESS, time=0.6, angle=0.9), sfx("foley_paper", -16),
        wait(1.0),
        stage(INSERT_ID, 320, 180, zoom=1.0, fade_in=0.5),
        wait(1.6),
        cam(ANCHOR_CAM[0], ANCHOR_CAM[1], zoom=ANCHOR_ZOOM, t=2.4, wait_for=True),
        wait(0.4),
        say("old_k", DECISION),
        wait(2.6),
        fade(1.0, 1.6),
    )


def explain_steps(say):
    """長版（問他為什麼把資料交出去）：十句台詞照原順序。"""
    return (
        *_open(False),
        cam(**SHOT_RIN, t=0.0), wait(0.4),
        say("rin", "桌上那本筆記，寫的都是我的事。你每天都在問我的那句，怎麼沒有寫上去？"),
        cam(**SHOT_K, t=0.0), wait(0.3),
        say("old_k", "那句我不會忘記，不用寫。"),
        wait(0.6),
        cam(**CLOSE_RIN, t=0.0, feet=RIN_FEET), wait(2.2),
        cam(**SHOT_RIN, t=0.0, feet=FLOOR), wait(0.3),
        say("rin", "那我的備份呢？……你拿去跟他們換了什麼？"),
        # 他走到錨椅後面，手擱在椅背上
        cam(**SHOT_TWO, t=2.0),
        move("old_k", K_CHAIR_X, FLOOR, t=2.0), face("old_k", 1),
        _reach("old_k", CHAIR_BACK, time=0.6), sfx("brush_cloth", -22),
        wait(0.6),
        say("old_k", FACT),
        cam(**CLOSE_RIN, t=0.0, feet=RIN_FEET), wait(2.6),
        cam(**CLOSE_K, t=0.0, feet=K_FEET), wait(1.8),
        cam(**SHOT_K, t=0.0, feet=FLOOR), wait(0.3),
        say("old_k", "坐那張椅子是我自己願意的，妳不要覺得是妳害的喔。"),
        cam(**SHOT_RIN, t=0.0), wait(0.3),
        say("rin", "我又沒有叫你這樣做。"),
        cam(**SHOT_K, t=0.0), wait(0.3),
        say("old_k", "妳也從來沒有問過我，是誰幫妳付的啊。"),
        # 沒有人說話；他的手離開椅背，她轉向放附頁的桌子
        cam(**SHOT_WIDE, t=0.0, feet=WIDE_FEET),
        _let_go("old_k", time=0.6, wait_for=False),
        wait(1.4), face("rin", 1), wait(1.8),
        cam(**SHOT_RIN, t=0.0), wait(0.3),
        say("rin", "那現在要怎麼辦？"),
        cam(**SHOT_K, t=0.0), wait(0.3),
        say("old_k", "妳就繼續去賺妳的錢啊。妳不是說要買房子嗎？"),
        wait(0.8),
        *_appendix_ending(say),
    )


def summary_steps(say):
    """短版（只問交換的條件）：同一個舞台，只有那兩句。"""
    return (
        *_open(True),
        _reach("old_k", CHAIR_BACK, time=0.0),
        cam(**SHOT_TWO, t=0.0), wait(0.4),
        say("old_k", FACT),
        cam(**CLOSE_RIN, t=0.0, feet=RIN_FEET), wait(2.2),
        cam(**SHOT_WIDE, t=0.0, feet=WIDE_FEET),
        _let_go("old_k", time=0.6, wait_for=False), wait(0.8), face("rin", 1), wait(0.6),
        *_appendix_ending(say),
    )
