"""晴岸接待桌沿用窗格、桌面與核閱文本，在櫃檯蓋收件章。"""
from __future__ import annotations

from build_ch1_story import actor, contact_shadow, stage, wait
from guest_ticket_staging import PAPER_FIT
from rent_window_staging import ART, PAPER_PATH, PAPER_POINT, PAPER_STATE, STAMP_BASE, STAMP_GRIP

STAGE = "ch3_showroom_reception"
FLOOR = 285
# 玻璃幕牆的牆腳在演員腳底後面一段（NE-502：原本牆腳和腳底在同一條線，人像貼在玻璃上、沒有地板）。
WALL_BASE = 262
SHOT = (325, 247, 1.25)
# BG-119：畫好的接待大廳（qwen 管線 clearwater_reception）：左邊是白框玻璃幕牆、玻璃雙開門和兩根白柱，早上的光從左邊進來，
# 地板是會反光的淺色木頭。和晨窗同一棟樓的白牆淺木；門高約凜的 1.4 倍。
HALL = "res://art/environment/scenes/clearwater_reception.webp"
HALL_SCALE = 0.45
HALL_POS = [40, round(WALL_BASE - 617 * HALL_SCALE, 2)]  # 原圖牆腳在 y 617
RIN_SCALE = 2.19
# 林與凜站在同一條地面線上：林的身高是凜的 0.89 倍，和看房的兩段（晨光、午後窗邊）一致（NE-496）。
LIN_SCALE = 2.06
# 林小姐站在接待桌後面：腳底比桌子底緣往後（畫面上往上）3 像素，鞋子落在內縮的踢腳後面，不從桌底露出來。
LIN_Y = FLOOR - 3
DESK_SCALE = 34.5 * RIN_SCALE / 276
DESK_POS = [300, FLOOR - 276 * DESK_SCALE]
TABLE_Y = DESK_POS[1] + 95 * DESK_SCALE
PAPER = "showroom_posted_notice"
STAMP = "showroom_receipt_stamp"
MARK = "showroom_receipt_mark"
PAPER_SCALE = 0.24 * PAPER_FIT
STAMP_SCALE = 0.25
PAPER_POS = [329, TABLE_Y - PAPER_STATE["material_bottom_pixel_centre"] * PAPER_SCALE]
STAMP_POS = [352 - STAMP_BASE[0] * STAMP_SCALE, TABLE_Y - STAMP_BASE[1] * STAMP_SCALE]
REST = [STAMP_POS[i] + STAMP_GRIP[i] * STAMP_SCALE for i in range(2)]
PRESS = [PAPER_POS[i] + PAPER_POINT[i] * PAPER_SCALE - (STAMP_BASE[i] - STAMP_GRIP[i]) * STAMP_SCALE for i in range(2)]
HOVER = [PRESS[0], PRESS[1] - 7]
# 接待椅（同一套窗邊椅鏡像成椅背在左，凜面向林小姐坐）：高 65（登記的 30 世界像素 × 2.19），座面在圖高 135/240。
CHAIR_PATH = "res://art/environment/stages/ch3_reception_chair.png"
# 椅座約 0.27H（比例表 0.25～0.30）：原本 0.22H 太矮，坐下時膝蓋比臀部高很多
CHAIR_SCALE = 78 / 240
CHAIR_POS = [235, FLOOR - 78]
SEAT_Y = round(CHAIR_POS[1] + 135 * CHAIR_SCALE, 2)
SEAT_RECT = [round(CHAIR_POS[0] + 26 * CHAIR_SCALE, 2), SEAT_Y, round(120 * CHAIR_SCALE, 2), round(FLOOR - SEAT_Y, 2)]
RIN_SEAT_X = 250   # 面向右坐：臀部後緣靠到椅背（x 243.5），腳落在接待桌前的地板上
RIN_SAG = 0.536    # 骨盆最低點落在座面上（seat_contact_scan --solve）
SIT_REASON = "林小姐請她先坐一下，凜坐在接待桌前的椅子上等收件章。"
SIT_SUPPORT = "接待椅座面 y=%.1f、x %.0f～%.0f；雙腳落在展示層地面 y=285。" % (SEAT_Y, SEAT_RECT[0], SEAT_RECT[0] + SEAT_RECT[2])


# 椅腳與接待桌落地處的接觸陰影（BG-119）：一圈淡的地面遮蔽加每隻腳底一點深色，腳在 x（量自貼圖底緣）
FLOOR_SHADE = "#2a1d1450"
LEG_SHADE = "#21160fc0"
CHAIR_LEGS_X = (237.0, 278.2)
DESK_BASE = (343.4, 41.5)   # 接待桌底座中心與半寬


def floor_shadows() -> list[dict]:
    y = FLOOR - 0.3
    return [
        contact_shadow(None, sum(CHAIR_LEGS_X) / 2, y, 25.0, 1.8, FLOOR_SHADE, True),
        *(contact_shadow(None, x, y, 3.4, 0.9, LEG_SHADE, True) for x in CHAIR_LEGS_X),
        contact_shadow(None, DESK_BASE[0], y, DESK_BASE[1] + 5.0, 2.2, FLOOR_SHADE, True),
        contact_shadow(None, DESK_BASE[0], y, DESK_BASE[1], 1.1, LEG_SHADE, True),
    ]


# 接待桌檯面上的東西（花瓶、書、平板、鈴、卡片）各自落在木頭檯面上的接觸陰影：x 是貼圖裡底部的左右端，檯面在圖高 97
DESK_TOP_ITEMS = ((28, 47), (51, 99), (134, 223), (229, 250), (255, 278))
DESK_TOP_SHADE = "#3a2a1a70"


def desk_top_shadows() -> list[dict]:
    y = DESK_POS[1] + 97 * DESK_SCALE + 0.15
    return [dict(contact_shadow(None, DESK_POS[0] + (a + b) / 2 * DESK_SCALE, y, (b - a) / 2 * DESK_SCALE + 0.8, 0.7, DESK_TOP_SHADE, True),
                 depth="front", traces="接待桌檯面上的東西落在木頭檯面的接觸陰影（BG-119）") for a, b in DESK_TOP_ITEMS]


def definition() -> dict:
    return {
        "camera": {"pos": list(SHOT[:2]), "zoom": SHOT[2]},
        "floor": FLOOR,
        # 接待椅的椅背前緣在座面左端；接待桌是落地的實心前板，腳伸不進去（solid）
        "furniture": [{"id": "reception_chair", "kind": "seat", "rect": SEAT_RECT, "back_x": round(CHAIR_POS[0] + 26 * CHAIR_SCALE, 2)},
                      {"id": "reception_desk", "kind": "counter", "rect": [DESK_POS[0], round(TABLE_Y, 2), round(320 * DESK_SCALE, 2), round(FLOOR - TABLE_Y, 2)], "solid": True, "plane": "back", "exempt": "接待櫃台由程式畫的平塗舞台組成，高度另列重畫清單"}],
        "layers": [
            dict(kind="gradient", top="#dfe3e6", bottom="#c9b79c"),
            # 白牆稍微壓一點；白頭髮靠演員的環境光比牆暗一階分開（NE-251，見 stage_lighting.json）
            dict(kind="sprite", path=HALL, pos=HALL_POS, scale=HALL_SCALE, source_width=1536, filter="linear",
                 glow=False, modulate="#d0d2d4"),
            *floor_shadows(),
            dict(kind="sprite", path=CHAIR_PATH, pos=CHAIR_POS, scale=round(CHAIR_SCALE, 5), source_width=166,
                 filter="linear", glow=False, modulate="#d2c1a5"),
            dict(kind="sprite", path="res://art/environment/scene_props/clearwater/clearwater__reception_desk.png",
                 pos=DESK_POS, scale=DESK_SCALE, source_width=320, filter="linear", depth="front", glow=False,
                 modulate="#f2ede4"),
            *desk_top_shadows(),
            dict(kind="sprite", id=PAPER, path=PAPER_PATH, pos=PAPER_POS, scale=PAPER_SCALE,
                 source_width=96, filter="linear", depth="front", glow=False, lighting="physical"),
            dict(kind="sprite", id=MARK, path=ART + "contract_mark.png", pos=[0, 0], scale=PAPER_SCALE,
                 source_width=96, filter="linear", depth="front", parent_prop=PAPER, anchor=[0, 0], visible=False),
            dict(kind="sprite", id=STAMP, path=ART + "stamp.png", pos=STAMP_POS, scale=STAMP_SCALE,
                 source_width=49, filter="linear", depth="front", glow=False, lighting="physical"),
        ],
    }


def steps() -> list[dict]:
    touch = dict(do="reach", id="lin", hand="front", contact=[86.5, 19.5], angle=2.1, time=0.33, wait=True)
    return [
        stage(STAGE, *SHOT, fade_in=0.25, feet=FLOOR),
        actor("rin", "rin", RIN_SEAT_X, FLOOR, facing=1, scale=RIN_SCALE, pose="sit", seat_sag=RIN_SAG,
              pose_reason=SIT_REASON, pose_support=SIT_SUPPORT),
        # 收件章放回原處時在她身前（原本 351 正好在章的上方，手肘往後翻，NE-502）；蓋章的三個點都在可伸範圍內（323～366）。
        actor("lin", "lin", 362, LIN_Y, facing=-1, scale=LIN_SCALE),
        dict(touch, space="prop", prop=STAMP, to=STAMP_GRIP),
        dict(do="prop_hold", id=STAMP, actor="lin", hand="front", point=STAMP_GRIP),
        dict(touch, to=HOVER),
        dict(touch, to=PRESS, time=0.18),
        dict(do="sfx", id="mat_wood", volume=-12.0, jitter=0.0),
        dict(do="prop_visible", id=MARK, visible=True),
        wait(0.24),
        dict(touch, to=HOVER, time=0.18),
        dict(touch, to=REST),
        dict(do="prop_release", id=STAMP),
        dict(do="reach", id="lin", hand="front", release=True, time=0.31, wait=True),
    ]
