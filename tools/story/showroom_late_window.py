"""C16 晚窗：凜把座椅從西曬的光帶移到內側。"""
from __future__ import annotations

from build_ch1_story import actor, contact_shadow, face, move, stage, wait

STAGE = "ch3_late_window"
FLOOR = 305
SHOT = (368, 242, 1.1)
# BG-119：畫好的午後房間（tools/assets/build_clearwater_rooms.py）。左邊是西窗，陽光斜進來在地板上鋪一條光帶，
# 光帶在演員腳底那一排是 x 170～503，最亮的一段在 218～413：椅子原本在最亮處，拉到內側就落進光帶變淡的尾巴。縮放讓天花板約是凜的 1.5 倍高。
ROOM = "res://art/environment/scenes/clearwater_late_window_room.webp"
ROOM_SCALE = 0.39
ROOM_POS = [62, round(285 - 617 * ROOM_SCALE, 2)]  # 原圖牆腳在 y 617，放在演員腳底後面 20
ART = "res://art/environment/scene_props/clearwater/"
CHAIR = "late_window_chair"
CHAIR_SOURCE = "clearwater__window_chair.png"
CHAIR_WIDTH = 249
CHAIR_HEIGHT = 240
CHAIR_SCALE = 0.36
TABLE_POS = [290, FLOOR - 233 * CHAIR_SCALE]
TABLE_REGION = [0, 0, 82, CHAIR_HEIGHT]
CHAIR_REGION = [83, 0, CHAIR_WIDTH - 83, CHAIR_HEIGHT]
CHAIR_REST = [340, FLOOR - CHAIR_HEIGHT * CHAIR_SCALE]
CHAIR_PULL = 100  # 從光帶最亮處拉到光帶尾巴（椅寬 60）
CHAIR_SHADE = [CHAIR_REST[0] + CHAIR_PULL, CHAIR_REST[1]]
CHAIR_BACK = [234.5, 30.5]
RIN_REST_X = 411  # 手搭椅背（椅子左緣 + 71）
RIN_FINISH_X = RIN_REST_X + CHAIR_PULL
LIN_X = 600
PULL_TIME = 1.1  # 倒退拖著椅子走 100，慢一點


def _furniture(ident: str, kind: str, pos: list, scale: float, bounds: tuple[int, ...], **support) -> dict:
    # Bounds are visible alpha extents in the selected sprite region.
    left, top, right, bottom = bounds
    return dict(id=ident, kind=kind, **support,
                rect=[round(value, 3) for value in (pos[0] + left * scale, pos[1] + top * scale,
                                                   (right - left) * scale, (bottom - top) * scale)])


# 椅腳與邊桌落地處的接觸陰影（BG-119）。椅子被拖走時原位的陰影關掉、拖到的位置另一組打開
FLOOR_SHADE = "#2a1d1450"
LEG_SHADE = "#21160fc0"
CHAIR_LEGS_X = (351.5, 397.2)   # 椅子在原位時兩隻腳的 x（量自貼圖底緣）
TABLE_BASE = (303.85, 11.0)     # 邊桌圓座的中心與半寬


def _chair_shadows(prefix: str, shift: float, visible: bool) -> list[dict]:
    y = FLOOR - 0.3
    legs = [x + shift for x in CHAIR_LEGS_X]
    return [contact_shadow(f"{prefix}_floor", sum(legs) / 2, y, 27.0, 1.8, FLOOR_SHADE, visible),
            *(contact_shadow(f"{prefix}_leg{i}", x, y, 3.4, 0.9, LEG_SHADE, visible) for i, x in enumerate(legs))]


REST_SHADOWS = _chair_shadows("late_window_chair_shadow", 0.0, True)
SHADE_SHADOWS = _chair_shadows("late_window_chair_shadow_pulled", CHAIR_PULL, False)


def _show(shadows: list[dict], visible: bool) -> list[dict]:
    return [dict(do="prop_visible", id=s["id"], visible=visible) for s in shadows]


def definition() -> dict:
    return {
        "camera": {"pos": list(SHOT[:2]), "zoom": SHOT[2]},
        "floor": FLOOR,
        "furniture": [
            _furniture("late_window_side_table", "table", TABLE_POS, CHAIR_SCALE, (0, 64, 76, 233)),
            _furniture(CHAIR, "high_back_chair", CHAIR_REST, CHAIR_SCALE, (5, 0, 166, 240), plane="actor"),
        ],
        "layers": [
            dict(kind="gradient", top="#d9d4cc", bottom="#b9aa96"),
            # 白牆稍微壓一點；白頭髮靠演員的環境光比牆暗一階分開（NE-251，見 stage_lighting.json）
            dict(kind="sprite", path=ROOM, source_width=1536, pos=ROOM_POS, scale=ROOM_SCALE,
                 filter="linear", glow=False, modulate="#d6d0c8"),
            contact_shadow(None, TABLE_BASE[0], FLOOR - 0.3, TABLE_BASE[1] + 4.0, 1.8, FLOOR_SHADE, True),
            contact_shadow(None, TABLE_BASE[0], FLOOR - 0.3, TABLE_BASE[1], 1.0, LEG_SHADE, True),
            *REST_SHADOWS,
            *SHADE_SHADOWS,
            dict(kind="sprite", path=ART + CHAIR_SOURCE, source_width=CHAIR_WIDTH,
                 region=TABLE_REGION, pos=TABLE_POS, scale=CHAIR_SCALE, filter="linear", glow=False,
                 modulate="#d2c1a5", furniture_ref="late_window_side_table"),
            dict(kind="sprite", id=CHAIR, path=ART + CHAIR_SOURCE, source_width=CHAIR_WIDTH,
                 region=CHAIR_REGION, pos=CHAIR_REST, scale=CHAIR_SCALE, filter="linear", depth="front",
                 glow=False, modulate="#d2c1a5", furniture_ref=CHAIR),
        ],
    }


def opening() -> list[dict]:
    return [
        stage(STAGE, *SHOT, fade_in=0.25, feet=FLOOR),
        actor("rin", "rin", RIN_REST_X, FLOOR, facing=-1, scale=2.4),
        actor("lin", "lin", LIN_X, FLOOR, facing=-1, scale=2.26),
    ]


def move_chair() -> list[dict]:
    return [
        dict(do="reach", id="rin", hand="front", space="prop", prop=CHAIR, to=CHAIR_BACK,
             contact=[96.5, 37.5], angle=2.25, time=0.35, wait=True),
        dict(move("rin", RIN_FINISH_X, FLOOR, t=PULL_TIME, wait_for=False), wait=False),
        face("rin", -1),
        *_show(REST_SHADOWS, False),   # 拖動時椅腳離地一點，原位陰影先收掉
        dict(do="prop_move", id=CHAIR, to=CHAIR_SHADE, time=PULL_TIME, wait=True),
        *_show(SHADE_SHADOWS, True),
        dict(do="sfx", id="mat_wood", volume=-18.0, jitter=0.0),
        wait(0.16),
        dict(do="reach", id="rin", hand="front", release=True, time=0.28, wait=True),
    ]
