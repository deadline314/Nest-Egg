"""S08租攤視窗：窗口畫在市集的雨景裡（BG-115），職員坐在窗裡，真正持章、觸紙、放回與收手。"""
from __future__ import annotations

import json
import math
from pathlib import Path

from build_ch1_story import actor
from guest_ticket_staging import PAPER_FIT

ROOT = Path(__file__).resolve().parents[2]
ART = "res://art/environment/scene_props/rent_window_contacts/"
FLOOR = 340.0
ACTOR_SCALE = 2.4
# BG-115：窗口畫在白天雨景的市集裡（market_rent_window，1536×864）。縮放讓右邊的門約 1.1 倍身高、
# 櫃台約 0.6 倍身高（一公尺）；街上的人踩在人行道中間（原畫 y=706）。
PAINTING = "res://art/environment/scenes/market_rent_window_set.webp"  # BG-115 複審：偏藍綠、補了燈籠（build_market_day_details.py）
PAINT_SCALE = 0.65
PAINT_POS = [-40.0, FLOOR - 706 * PAINT_SCALE]
FRONT_RECT = (556, 440, 934, 700)  # 與 tools/assets/build_rent_window_painted.py 相同


def paint_point(x, y):
    return [PAINT_POS[0] + x * PAINT_SCALE, PAINT_POS[1] + y * PAINT_SCALE]


COUNTER_Y = paint_point(0, 576)[1]  # 原畫櫃台面
# 原畫裡擋雨的東西（BG-107 的擋雨面）：大樓二樓的水泥雨遮蓋住整個窗口與門口，左右攤子各有帆布棚；
# 雨遮以下不落雨，沿前緣滴水。
RAIN_SHELTERS = tuple(
    {"x": [round(paint_point(x0, 0)[0], 1), round(paint_point(x1, 0)[0], 1)], "top": round(paint_point(0, top)[1], 1), "drip": "edge"}
    for x0, x1, top in ((432, 1148, 310), (0, 398, 360), (1132, 1536, 377)))
COUNTER_X0, COUNTER_X1 = paint_point(564, 0)[0], paint_point(923, 0)[0]
# 章與紙的大小沿用原本的窗口比例（章高約 0.07 倍身高）。
WINDOW_X = 350.0
WINDOW_SCALE = ACTOR_SCALE * 38.4 / 308
CLERK_X = 399.0
CLERK_SAG = 0.384  # NE-530：臀部量到辦公椅座面上（seat_contact_scan --solve）
# 辦公室地板比街面高一階，職員坐著時櫃台在胸口（原本的櫃台離地板 54，這張畫的櫃台離街面 84）；
# 墊高的地板和椅腳都在櫃台下的牆後面。
OFFICE_FLOOR = round(COUNTER_Y + 54.0, 1)
# 椅子比一般辦公椅矮一成（座面約 0.24H，仍比櫃台低 0.15H）：坐正時頭頂不碰窗口的捲門下緣（NE-550 遮擋檢查）
CHAIR_SCALE = 22.0 * ACTOR_SCALE / 245
SEAT_SOURCE_POINT = [245 - 158.5, 163.5]  # 245×330原圖中已核對的椅墊上表面像素中心（alpha245），鏡像後的 x
# 椅墊中心維持在原本的位置（x≈395），椅背在職員身後（右邊）。
CHAIR_POS = [CLERK_X - 38.0 + (158.5 - SEAT_SOURCE_POINT[0]) * CHAIR_SCALE, OFFICE_FLOOR - 330 * CHAIR_SCALE]
SEAT_Y = CHAIR_POS[1] + SEAT_SOURCE_POINT[1] * CHAIR_SCALE
HAND_POINT = [68.5, 22.5]
STAMP_GRIP = [23.5, 12.5]
STAMP_BASE = [23.5, 50.5]
STAMP_SCALE = WINDOW_SCALE * 0.7  # 章高約 0.07 倍身高；窗口原圖的章放大成了 17 公分
STAMP_REST = [WINDOW_X + (35 + STAMP_BASE[0]) * WINDOW_SCALE - STAMP_BASE[0] * STAMP_SCALE,
              COUNTER_Y - STAMP_BASE[1] * STAMP_SCALE]
PAPER_SCALE = PAPER_FIT * ACTOR_SCALE * 9.0 / 96.0
PAPER_X = 368.0
PAPER_POINT = [48.0, 43.0]
PAPER_STATE = json.loads((ROOT / "assets_src/pipeline/guest_book_contacts-receipt.json").read_text(encoding="utf-8"))["states"][-1]
PAPER_PATH = "res://" + PAPER_STATE["path"]
PAPER_POS = [PAPER_X, COUNTER_Y - PAPER_STATE["material_bottom_pixel_centre"] * PAPER_SCALE]
STAMP = "rent_contract_stamp"
PAPER = "rent_contract_copy"
MARK = "rent_contract_mark"


def _point(pos, point, scale):
    return [pos[0] + point[0] * scale, pos[1] + point[1] * scale]


STAMP_REST_GRIP = _point(STAMP_REST, STAMP_GRIP, STAMP_SCALE)
PAPER_CONTACT = _point(PAPER_POS, PAPER_POINT, PAPER_SCALE)
PRESS_GRIP = [PAPER_CONTACT[i] - (STAMP_BASE[i] - STAMP_GRIP[i]) * STAMP_SCALE for i in range(2)]


def layers():
    return (
        dict(kind="sprite", id="rent_window_painting", path=PAINTING, pos=PAINT_POS, scale=PAINT_SCALE,
             source_width=1536, filter="linear"),
        # 椅子在窗裡、櫃台下，只露出椅背的上緣。
        dict(kind="sprite", id="rent_clerk_chair", path=ART + "clerk_chair_facing_left.png",
             pos=CHAIR_POS, scale=CHAIR_SCALE,
             source_width=245, filter="linear", glow=False),
        # 同一張畫切出的櫃台與窗下的牆（窗洞挖空），蓋在職員前面；凜站在窗外，不在這塊範圍裡。
        dict(kind="sprite", id="rent_window_front", path=ART + "window_painted_front.png",
             pos=paint_point(FRONT_RECT[0], FRONT_RECT[1]), scale=PAINT_SCALE,
             source_width=FRONT_RECT[2] - FRONT_RECT[0], filter="linear", glow=False, depth="front",
             lighting="baked"),  # 和背景同一張畫，同樣不受舞台燈影響，才接得上
        dict(kind="sprite", id=PAPER, path=PAPER_PATH, pos=PAPER_POS, scale=PAPER_SCALE,
             source_width=96, filter="linear", visible=False, glow=False, depth="front", lighting="physical"),
        dict(kind="sprite", id=MARK, path=ART + "contract_mark.png", pos=[0, 0], scale=PAPER_SCALE,
             source_width=96, filter="linear", visible=False, glow=False, depth="front", parent_prop=PAPER, anchor=[0, 0]),
        dict(kind="sprite", id=STAMP, path=ART + "stamp.png", pos=STAMP_REST, scale=STAMP_SCALE,
             source_width=49, filter="linear", glow=False, depth="front", lighting="physical"),
    )


def furniture():
    return (
        dict(id="rent_counter", kind="table", rect=[COUNTER_X0, COUNTER_Y, COUNTER_X1 - COUNTER_X0, FLOOR - COUNTER_Y], plane="back",
             exempt="服務窗口的櫃台，比桌面高一截：窗外的人站著在腰上，窗裡坐著的人在胸口"),
        dict(id="rent_clerk_seat", kind="seat", rect=[CLERK_X - 15, SEAT_Y, 35, OFFICE_FLOOR - SEAT_Y], plane="actor",
             support="窗裡墊高的辦公室地板"),
    )


def opening_steps(*, revisit=False):
    clerk = actor("window_clerk", "ch2_window_clerk", CLERK_X, OFFICE_FLOOR, facing=-1, scale=ACTOR_SCALE,
                  speaker="window_clerk", pose="sit", weapon="", pose_reason="職員坐在租攤窗口內核對合約。",
                  pose_support=f"辦公椅座面 x=384～419、y={SEAT_Y:.1f}；雙腳踩在窗裡墊高的辦公室地板 y={OFFICE_FLOOR:.1f}。")
    clerk["seat_sag"] = CLERK_SAG
    return (clerk, dict(do="prop_visible", id=PAPER, visible=not revisit),
            dict(do="prop_visible", id=MARK, visible=False), dict(do="wait", time=.65))


def _reach(to=None, **fields):
    step = dict(do="reach", id="window_clerk", hand="front", time=.4, wait=True, **fields)
    if to is not None:
        step.update(to=to, contact=HAND_POINT, angle=math.pi)
    return step


def stamp_steps():
    hover = [PRESS_GRIP[0], PRESS_GRIP[1] - 9]
    return (
        _reach(STAMP_REST_GRIP),
        dict(do="prop_hold", id=STAMP, actor="window_clerk", hand="front", point=STAMP_GRIP, follow_rotation=False),
        _reach(hover),
        _reach(PRESS_GRIP),
        dict(do="sfx", id="mat_wood", volume=-12.0, jitter=0.0),
        dict(do="prop_visible", id=MARK, visible=True),
        dict(do="wait", time=.18),
        _reach(hover),
        _reach(STAMP_REST_GRIP),
        dict(do="prop_release", id=STAMP),
        _reach(release=True),
        dict(do="wait", time=.2),
    )
