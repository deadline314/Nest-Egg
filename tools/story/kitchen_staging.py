"""Kitchen source-space anchors shared by stage construction and choreography.

Atlas regions keep the urn body fixed and the kettle lid on a physical hinge.
Coordinates refer to the padded source canvas, before Godot import reduction.
"""
from math import pi

PROP_DIR = "res://art/environment/scene_props/pawnshop_kitchen_contacts/"
KETTLE_SCALE = 34.0 / 823.0   # 連壺嘴寬約 0.18H（30 公分）；原本 50 有 44 公分，擺在桌上會擋住對面的人（NE-503）
URN_SCALE = 192.0 / 1248.0
BACKGROUND = dict(path="pawnshop_kitchen_contacts.png", pos=[-313.75, -176], width=1672, scale=.75)


def background_point(x, y):
    return [BACKGROUND["pos"][0] + x * BACKGROUND["scale"],
            BACKGROUND["pos"][1] + y * BACKGROUND["scale"]]


def background_rect(x, y, width, height):
    return background_point(x, y) + [width * BACKGROUND["scale"], height * BACKGROUND["scale"]]


# Baked surfaces measured in the immutable background source canvas.
FURNITURE = [
    dict(id="dining_table", kind="table", rect=background_rect(685, 489, 201, 146)),
    # back_x：椅背前緣（坐的人臀部後緣要靠到這裡，NE-502）
    dict(id="dining_chair", kind="seat", rect=background_rect(638.75, 553, 75, 82), back_x=168.0),  # 座墊上緣 y 238～240，取 238.75
    dict(id="dining_chair_far", kind="seat", rect=background_rect(858.33, 552, 74.67, 83), back_x=384.0),
    dict(id="kitchen_door", kind="door", rect=background_rect(1126.25, 283.75, 100, 362.5)),
]
MAT = background_point(754 + 1 / 3, 489)  # Clear table surface, left of the baked mug.
STOVE = background_point(548.75, 467.5)
DIAL = background_point(546, 486)
URN_POS = [470, 304]
OUTLET = [URN_POS[0] + (60 - 500) * URN_SCALE, URN_POS[1] + (700 - 1269) * URN_SCALE]
FILL_ACTOR_X = 365
HAND_K_X, HAND_RIN_X = 380, 276  # 看手的時候兩人站的地方
HAND_AT = [328, 168]
WALK_FLOOR = 311  # 有人從另一個人身邊走過時，前面那個離鏡頭近一點，兩人的腳不在同一條線上
CARRY = (25, -122)  # 提著壺走：手垂在身前、手肘微彎；人轉身時跟著換到另一側
KETTLE_GRIP = [350, 200]
LID_GRIP = [1380, 430]
LEVER_GRIP = [1091, 340]
LID_OPEN = 1.2
DIAL_OFF = .85
FILL_FOOT = [OUTLET[0] - (630 - 628) * KETTLE_SCALE, OUTLET[1] + 8 + (879 - 430) * KETTLE_SCALE]

# Chapter three meals at this table (hidden in chapter one). Sizes follow the actor scale 3.9
# (H = 58 × 3.9 ≈ 226): a rice bowl about 0.065H wide and a second bowl inverted as the cover.
BOWL_SCALE = 14.7 / 278
COVER_SCALE = 15.5 / 278
BOWL_POS = [MAT[0] - 6, MAT[1]]       # on the cleared mat, within reach of Rin sitting back in the dining chair
MEAL_KETTLE_POS = [326, MAT[1]]        # kettle at the far end of the table, in front of the baked mug
COVER_REST = [MAT[0] - 24, MAT[1]]      # where the lifted cover is set down, rim on the table
TABLE_SLOT = 1  # 餐桌前緣那一層在演員圖層裡的位置
# BG-118：紅水缸在演員的光下比牆亮一階、比人鮮豔；過場用缸身紅釉降過彩度的副本（tools/assets/build_morning_stages.py）。
URN_ATLAS = "urn_atlas_quiet"


def layers():
    def sprite(id, atlas, region, pivot, pos, scale, **extra):
        return dict(kind="sprite", id=id, path=PROP_DIR + atlas + ".png",
                    region=region, pivot=pivot, pos=pos, scale=scale,
                    source_width=1700 if atlas == "kettle_atlas" else 1180,
                    filter="linear", **extra)
    return [
        {"kind": "rect", "id": "kettle_mat", "rect": [MAT[0] - 20, MAT[1], 40, 2.7], "color": "#343a31"},
        sprite("water_urn", URN_ATLAS, [26, 18, 866, 1254], [474, 1251], URN_POS, URN_SCALE),
        sprite("urn_lever", URN_ATLAS, [1048, 250, 84, 204], [43, 162], [0, 0], URN_SCALE,
               parent_prop="water_urn", anchor=[130, 582], angle=-pi / 2),
        sprite("kettle", "kettle_atlas", [36, 54, 1004, 828], [592, 825], MAT, KETTLE_SCALE,
               states={"filled": {"path": PROP_DIR + "kettle_atlas.png"}}, initial_state="filled"),
        sprite("kettle_lid", "kettle_atlas", [1122, 408, 560, 218], [535, 146], [0, 0], KETTLE_SCALE * .944,
               parent_prop="kettle", anchor=[900, 385]),
        {"kind": "dial", "id": "stove_dial", "pos": DIAL, "radius": 5,
         "color": "#222a25", "pointer": "#d4ceb4", "angle": DIAL_OFF},
        {"kind": "rain", "id": "tap_water", "area": [OUTLET[0] - .3, OUTLET[1] + .5, .6, 5.2],
         "speed": [24, 36], "length": [2, 3], "count": 8, "wind": 0,
         "opacity": .8, "visible": False},
        {"kind": "poly", "id": "kettle_water", "points": [[OUTLET[0] + x, OUTLET[1] + 8 + y] for x, y in [(-8, 0), (-5, -1.3), (5, -1.3), (8, 0), (5, 1.2), (-5, 1.2)]], "color": "#829995", "visible": False},
        {"kind": "glow", "id": "stove_heat", "pos": STOVE, "radius": 14,
         "color": "#e3b16c", "intensity": .5, "alpha": .25, "visible": False},
        {"kind": "poly", "id": "stove_flame", "points": [[STOVE[0] + x, STOVE[1] + y] for x, y in [(-14, 0), (-12, -4), (-10, -1), (-7, -4), (-4, -1), (0, -4), (3, -1), (7, -4), (10, 0)]],
         "color": "#7ba6bd", "visible": False},
        # 餐桌的桌裙與靠鏡頭的兩支桌腳（從背景切出來，NE-502；不含桌面厚度，手伸到桌上時才不會被桌緣切斷）：夾在演員之間（NE-585），
        # 坐在桌邊的人 layer 比它小、站在或走過桌子前面的人 layer 比它大。同一場裡不開關，桌腳才不會忽然不見；沒有人坐的第一章不顯示。
        dict(kind="sprite", id="table_front", path="res://art/environment/stages/ch1_kitchen_table_front.png",
             pos=[196.25, 186.25], scale=.75, source_width=210, filter="linear", actor_slot=TABLE_SLOT, glow=False,
             support="背景餐桌切出的前景層", visible=False),
        dict(kind="sprite", id="meal_bowl", path="res://art/environment/scene_props/ali_kitchen_contacts/bowl.png",
             pivot=[139, 157], pos=BOWL_POS, scale=round(BOWL_SCALE, 5), source_width=278, filter="linear",
             support="放在餐桌上", visible=False),
        dict(kind="sprite", id="meal_cover", path="res://art/environment/scene_props/ali_kitchen_contacts/bowl.png",
             pivot=[139, 8], pos=[BOWL_POS[0], round(BOWL_POS[1] - 150 * BOWL_SCALE, 2)], angle=pi, scale=round(COVER_SCALE, 5),
             source_width=278, filter="linear", support="倒扣在飯碗上", visible=False),
    ]


def reach(actor, hand, prop=None, point=None, **extra):
    result = dict(do="reach", id=actor, hand=hand, time=.35,
                  contact=([73, 40] if actor == "rin" else [64, 39]), angle=pi / 2)
    if prop:
        result.update(space="prop", prop=prop, to=point)
    return result | extra


def release(actor, hand):
    return dict(do="reach", id=actor, hand=hand, release=True, time=.25)


def close_stove():
    return [
        dict(do="move", id="k", to=[HAND_K_X, 304], time=1.5, wait=False, then="idle"),  # 站到水缸旁，凜走回餐桌前才不會疊在他身上
        dict(do="move", id="rin", to=[110, 304], time=1.5, wait=True, then="idle"),
        dict(do="face", id="k", dir=-1),  # 轉回來看她關火，後面三句都是對著她說的
        reach("rin", "front", "stove_dial", [0, 0], follow_rotation=True),
        dict(do="prop_move", id="stove_dial", angle=DIAL_OFF, time=.3),
        dict(do="sfx", id="switch", volume=-10),
        dict(do="prop_visible", id="stove_flame", visible=False),
        dict(do="prop_visible", id="stove_heat", visible=False),
        release("rin", "front"),
        dict(do="move", id="rin", to=[HAND_RIN_X, WALK_FLOOR], time=1.8, wait=False, then="idle", ground_follows=True),
    ]


def show_hand():
    """「你手給我看」：老K把手伸過來，凜從下面托住。手停在兩人中間，隔著半個身體。"""
    return [
        dict(do="wait", time=0, after="rin"),
        reach("k", "front", to=[HAND_AT[0] + 4, HAND_AT[1]], angle=2.9, time=.6),
        reach("rin", "front", to=HAND_AT, angle=.1, time=.45),
        dict(do="wait", time=.5),
    ]


def take_hand_back():
    return [release("rin", "front") | dict(wait=False), release("k", "front") | dict(time=.45)]


def fill_kettle():
    # Source grip is on the left side of the black carrying handle. The other
    # hand is free to lift the lid and operate the tap; no hand swaps mid-carry.
    fill_grip = [FILL_FOOT[0] + (KETTLE_GRIP[0] - 628) * KETTLE_SCALE,
                 FILL_FOOT[1] + (KETTLE_GRIP[1] - 879) * KETTLE_SCALE]
    mat_grip = [MAT[0] + (KETTLE_GRIP[0] - 628) * KETTLE_SCALE,
                MAT[1] + (KETTLE_GRIP[1] - 879) * KETTLE_SCALE]
    return [
        dict(do="face", id="rin", dir=-1),
        dict(do="move", id="k", to=[110, 304], time=1.7, wait=True, then="idle"),
        dict(do="face", id="k", dir=-1),
        reach("k", "front", "kettle", KETTLE_GRIP),
        dict(do="prop_hold", id="kettle", actor="k", hand="front", point=KETTLE_GRIP),
        reach("k", "front", space="actor", to=[-20, -160], time=.25),
        reach("k", "front", space="actor", to=[-CARRY[0], CARRY[1]], time=.45),
        dict(do="face", id="k", dir=1),
        dict(do="move", id="k", to=[FILL_ACTOR_X, 304], time=1.8, wait=True, then="idle"),
        dict(do="face", id="rin", dir=1),
        dict(do="pose", id="k", pose="squat", pose_reason="蹲低以壺口對準水缸出水口", pose_support="雙腳仍在廚房地面304"),
        reach("k", "front", space="actor", to=[fill_grip[0] - FILL_ACTOR_X, fill_grip[1] - 304], time=.5),
        reach("k", "back", "kettle_lid", LID_GRIP, angle=0),
        dict(do="prop_move", id="kettle_lid", angle=LID_OPEN, time=.4),
        release("k", "back"),
        reach("k", "back", "urn_lever", LEVER_GRIP, angle=0),
        dict(do="prop_move", id="urn_lever", angle=0, time=.3),
        dict(do="prop_visible", id="tap_water", visible=True),
        dict(do="wait", time=1.4),
        dict(do="prop_visible", id="kettle_water", visible=True),
        dict(do="prop", id="kettle", state="filled"),
        dict(do="prop_visible", id="tap_water", visible=False),
        dict(do="prop_move", id="urn_lever", angle=-pi / 2, time=.3),
        release("k", "back"),
        reach("k", "back", "kettle_lid", LID_GRIP, angle=0),
        dict(do="prop_move", id="kettle_lid", angle=0, time=.4),
        dict(do="prop_visible", id="kettle_water", visible=False),
        release("k", "back"),
        dict(do="pose", id="k", pose="idle"),
        reach("k", "front", space="actor", to=list(CARRY), time=1.2),
        dict(do="face", id="k", dir=-1),
        dict(do="move", id="k", to=[200, 304], time=1.1, wait=True, then="idle"),
        dict(do="face", id="k", dir=1),
        reach("k", "front", space="stage", to=mat_grip, time=.4),
        dict(do="prop_release", id="kettle"),
        release("k", "front"),
        dict(do="move", id="k", to=[190, 304], time=.5, wait=True, then="idle"),
        dict(do="face", id="k", dir=1),
        dict(do="face", id="rin", dir=-1),
        dict(do="wait", time=3.0),
    ]
