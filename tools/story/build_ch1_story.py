#!/usr/bin/env python3
"""第一章正式劇本來源入口（ST-9）。

最高製作稿：design/13-story-v2/CH01_CLOSURE_SCRIPT.md。
完整分支／段尾結果／11個任務語義在 ch1_closure.py，經
ch1_runtime_backend.py 轉譯為正式資料；不能把明確購買或取物
變成預設代選與 set_flags，也不能發出未知 handler。

CPU檢查：python tools/story/build_ch1_story.py --check-closure-source
正式重建：python tools/story/build_ch1_story.py
build() 另外提供舊稿舞台與保留場景，供正式轉譯器使用。
"""
import argparse
import json
import math
import os
import sys

try:
    from . import meal_staging
    from .level_set import TILE, LevelSet
    from .ch1_closure import ProductionNotReady, build_source, compile_production, source_report
except ImportError:
    import meal_staging
    from level_set import TILE, LevelSet
    from ch1_closure import ProductionNotReady, build_source, compile_production, source_report

ROOT = os.path.join(os.path.dirname(__file__), '..', '..')
OUT = os.path.join(ROOT, 'data', 'story', 'ch1_kasa.json')
STAGE_DIR = os.path.join(ROOT, 'data', 'cutscene', 'stages')

CHAPTER = {
    "id": "ch1_kasa",
    "title": "第一章　傘",
    "subtitle": "沉港市・下層港區",
    "end_title": "第一章　傘　完",
    "teaser": "下一章　鷺",
}

# 新的講者（凜、老K沿用舊檔裡的定義）。頭像先借用現有的圖，之後換成正式立繪。
SPEAKERS = {
    "egret": {"name": "鷺", "color": "#ffb066", "portrait": "res://art/portraits/egret.png"},
    "lamp": {"name": "燈", "color": "#8fe39a", "portrait": "res://art/portraits/lamp.png"},
    "ali": {"name": "阿梨", "color": "#ff8fc0", "portrait": "res://art/portraits/ali.png"},
    "voice": {"name": "錄音", "color": "#9ad7ff", "portrait": "res://art/portraits/system.png", "formal": True},
    # 港區街道的場景人物（ST-59）：市集口的安全段，提示牌說「有人發傳單、有人聊天」的那兩個人。
    "flyer": {"name": "發傳單的人", "color": "#c9b8e0", "portrait": "res://art/portraits/flyer_mother.png"},
    "dock_worker": {"name": "夜班工人", "color": "#c8b090", "portrait": "res://art/portraits/night_worker.png"},
    # 倉庫守衛的聲音（NE-606）：隔著他們的後門聽到，人不出現。
    "wh_guard_b": {"name": "倉庫的另一個守衛", "color": "#b8c4cc", "portrait": "res://art/portraits/system.png"},
    # 食堂櫃台那一小段（ST-90）：下班的守衛提著鞋子來買東西。
    "canteen_cook": {"name": "食堂的人", "color": "#d8b48a", "portrait": "res://art/portraits/system.png"},
    "dog_handler": {"name": "顧狗的工人", "color": "#c8b090", "portrait": "res://art/portraits/night_worker.png"},
    "socks_guard": {"name": "下班的守衛", "color": "#c8b090", "portrait": "res://art/portraits/night_worker.png"},
}

# ---------------------------------------------------------------------------
# 舞台：BG-11 的場景立繪（1536×864）縮成 0.5 倍鋪滿，腳底線依各張圖的地面位置而定
# ---------------------------------------------------------------------------
# 舞台是 BG-11 的場景立繪（1536×864）縮成 0.5 倍鋪滿（-64,-36 起，涵蓋 -64..704 × -36..396）。
# 立繪裡家具是真實比例，所以角色的縮放要照畫面比例（每個場景不同，量自畫面上的桌椅、櫃台、欄杆高度）；
# 坐姿以量到的座位高度算：y = 座面 + (坐姿髖高 - 骨盆半高) × 縮放（髖高是各骨架坐著時髖部離腳底的高度）。
# 舞台座標除了立繪還有：腳底的地面線、各演員的縮放、預設的鏡頭（對話框在畫面下緣約 22%，所以腳底要落在畫面約 70% 以上）。
STAGES = {
    # 舞台 id: (場景立繪, 底色上, 底色下, 雨, 光暈, 額外圖層)；背景是關卡照片的（LEVEL_SETS）沒有立繪與光暈。
    'ch1_rooftop': ('rooftop', '#06101f', '#0c1c33', True, [560, 40, 200, '#ffd77a'], []),
    'ch1_revival_room': ('revival_room', '#d8e4ee', '#f4f8fb', False, [320, 60, 260, '#8fd8ff'], []),
    'ch1_revival_lounge': (None, '#07090d', '#07090d', False, None, []),
    'ch1_dawn_noodle_stall': (None, '#07090d', '#07090d', True, None, 'stall'),
}
# 立繪的色調與光暈強度（沒列的用原圖與預設光暈）。全白的房間要把背景壓到比白髮暗一階並改用冷色光暈，
# 頭髮與臉才不會和窗糊成一片（NE-251；量測：tools/ne251_wake_probe.tscn 的 washed 要低於 5%）。
STAGE_TONE = {
    'ch1_revival_room': {'modulate': '#b4c6d4', 'glow_alpha': 0.22},
}
# 地面線（腳底 y）與座位（座面 y；沒有就是 None）。
FLOOR = {
    'ch1_rooftop': 262,
    'ch1_revival_room': 280, 'ch1_revival_lounge': 254, 'ch1_dawn_noodle_stall': 300,
}
# 立繪裡畫好的家具（ST-10）：讓場景檢查知道坐的地方、家具大小與是否落地（規則與比例表見 data/cutscene/stage_proportions.json）。
# rect＝[x, 頂面 y, 寬, 高]（舞台座標，量自立繪）；plane＝actor 時站著的演員不能和它重疊。
# 天氣線 BG-107 對每個舞台調的雨（當時直接改在舞台檔上，NE-500 寫回這裡）。
RAIN_LAYER = {
    'ch1_rooftop': {'opacity': 0.45},
    'ch1_dawn_noodle_stall': {'opacity': 0.55, 'rain': 0.3, 'color': '#56677f', 'wind': -0.1,
                              'shelters': [{'x': [398, 508], 'top': 190, 'drip': 'edge'}]},  # 攤車的鐵皮棚
}
STALL_TABLE = 'dawn_noodle_stall__noodle_bowls_table'
BAR_X = 127   # 吧台左緣：中間那張凳子剛好在凜坐的位置
FURNITURE = {
    # 屋頂：水塔左邊那個電箱（頂面 y≈200、底邊 y≈232，NE-500 疊格線量）。劇本 C1-03 鷺坐在水塔邊，坐的就是它。
    'ch1_rooftop': [{"id": "roof_utility_box", "kind": "seat", "rect": [520, 203, 42, 29], "support": "立在女兒牆前的碎石屋頂上（背景那一層，比演員的地面線遠 30 像素）"}],
    # 診間的復原檢查台：量自立繪（台面 y≈194、台座落在地面 280、x 243～388）。比一般診療台高，凜坐在邊緣腳懸空是劇本要的。
    # high：檢查台比小腿高，坐著腳懸空是正常的（NE-530 的坐姿檢查不要求腳踩地，但要是彎膝的坐姿）。
    'ch1_revival_room': [{"id": "exam_table", "kind": "treatment_bed", "rect": [243, 194, 145, 86], "high": True}],
    # 量自立繪（ST-10，2026-10-12；把立繪縮成舞台座標後疊格線量）。演員的縮放要讓家具落在比例表內。
    # 復原館：關卡那座吧台放大兩倍（NE-687；檯面 y≈178、五張吧台凳座面 y≈203），左緣在 BAR_X。都在演員後面那一層。
    # 凜坐中間那張（x 233～259），面向站在吧台邊的阿梨（劇本 C1-12：凜走進來，坐下）。
    'ch1_revival_lounge': [{"id": "bar_counter", "kind": "counter", "rect": [BAR_X, 178, 249, 76]},
                           *({"id": f"bar_stool_{i}", "kind": "bar_stool", "rect": [round(BAR_X + x), 203, 28, 51]}
                             for i, x in enumerate((15, 59, 104, 149, 193), 1))],
}
# 演在關卡裡的地方：背景是那一區照下來的，擺設照地圖的位置（NE-687）。(照片, 對齊用的擺設, 它的左緣, 關卡像素放大幾倍＝凜的縮放)
LEVEL_SETS = {
    'ch1_revival_lounge': ('ch1_lounge_bar', 'revival_lounge__bar_counter', BAR_X, 2.0),
    'ch1_dawn_noodle_stall': ('ch1_stall_night', STALL_TABLE, meal_staging.TABLE_X, 1.7),
}
# 吧台檯面在立繪裡是 y 178～184 的一條；東西放在中間，不放在後緣（放後緣看起來像浮在檯面後面）。
COUNTER_Y = 181.5


def contact_shadow(ident, x, y, half_width, half_height=1.1, color="#16050cb0", visible=False):
    """東西貼地（或貼檯面）處的扁橢圓接觸陰影。東西拿起來或移走時用 prop_visible 關掉，放下的位置另放一塊。"""
    shadow = {"kind": "poly", "id": ident} if ident else {"kind": "poly"}
    shadow.update(color=color, visible=visible, points=[
        [round(x + half_width * math.cos(i * math.tau / 16), 2), round(y + half_height * math.sin(i * math.tau / 16), 2)]
        for i in range(16)])
    return shadow


def counter_shadow(ident, x, half_width):
    """檯面上東西底下的接觸陰影。"""
    return contact_shadow(ident, x, COUNTER_Y - 0.2, half_width)


# Crop only the pot above the stove, with its base on the lounge counter.
LOUNGE_POT = {
    "kind": "sprite", "id": "ali_lounge_soup_pot",
    "path": "res://art/environment/scene_props/ali_kitchen/ali_kitchen__soup_stove.png",
    "pos": [294, COUNTER_Y], "region": [0, 0, 168, 100], "pivot": [84, 100],
    "scale": 0.17, "source_width": 181, "filter": "linear", "visible": False,
    "modulate": "#cab7bc",
}
# Keep the bowl separate from the other guest-room props in the atlas.
LOUNGE_BOWL = {
    "kind": "sprite", "id": "ali_lounge_soup_bowl",
    "path": "res://art/environment/scene_props/guest_book_contacts/chen_soup_props.png",
    "pos": [266, COUNTER_Y], "region": [2, 52, 82, 41], "pivot": [41, 41],
    # NE-500：碗口約一個頭寬（真碗約 15 公分），原本 0.24 是頭寬的 1.6 倍。
    "scale": 0.16, "source_width": 128, "filter": "linear", "visible": False,
    "modulate": "#edc9c0",
}
# Mug cut from the existing clinic atlas; only the closing uses it.
LOUNGE_CUP = {
    "kind": "sprite", "id": "ali_lounge_closing_cup",
    "path": "res://art/environment/scene_props/revival_room_contacts/clinic_atlas.png",
    "pos": [296, COUNTER_Y], "region": [131, 776, 396, 328], "pivot": [198, 315],
    "scale": 0.024, "source_width": 1254, "filter": "linear", "visible": False,
    "modulate": "#a67c6e", "depth": "front",
}
LOUNGE_POT_TO, LOUNGE_CUP_SHIFT = 282, 9  # 阿梨把鍋推到這裡；收杯子往自己那側移這麼多
LOUNGE_SHADOWS = [
    counter_shadow("ali_lounge_pot_shadow", LOUNGE_POT["pos"][0], 12.5),
    counter_shadow("ali_lounge_pot_shadow_pushed", LOUNGE_POT_TO, 12.5),
    counter_shadow("ali_lounge_bowl_shadow", LOUNGE_BOWL["pos"][0], 5.0),
    counter_shadow("ali_lounge_cup_shadow", LOUNGE_CUP["pos"][0], 5.0),
    counter_shadow("ali_lounge_cup_shadow_moved", LOUNGE_CUP["pos"][0] + LOUNGE_CUP_SHIFT, 5.0),
]
# 阿梨的油紙傘（劇本 C1-12「角落靠著一把油紙傘」，不解釋）：只裁傘，不要陶甕；靠在吧台左端外側。
LOUNGE_UMBRELLA = {
    "kind": "sprite", "id": "ali_lounge_paper_umbrella",
    "path": "res://art/environment/scene_props/ali_kitchen/ali_kitchen__patched_umbrella.png",
    "pos": [119, 252], "region": [18, 0, 108, 276], "pivot": [38, 274], "angle": 0.2,
    "scale": 0.195, "source_width": 152, "filter": "linear", "modulate": "#93706a",
    "support": "斜靠在吧台左端",
}


# 演員縮放：{舞台: {骨架: 縮放}}。同一個舞台上的人高度大致一致。
SCALE = {
    'ch1_rooftop': {'rin': 2.2, 'night_worker': 2.3},
    'ch1_revival_room': {'rin': 2.5},
    # 復原館的吧台只有 72 像素高：2.4 時吧台只到大腿（0.51 個身高）、吧台凳到膝蓋；2.0 時吧台約 0.62 個身高。
    'ch1_revival_lounge': {'rin': 2.0, 'nurse': 2.3},
    'ch1_dawn_noodle_stall': {'rin': 1.7, 'nurse': 1.9},
}
# 各骨架坐姿時髖部離腳底的高度（縮放 1 時）與骨盆半高。數字用 `godot --headless --path . res://tools/rig_pose_report.tscn` 量（NPC 動畫器的坐姿用 IK 把腳平放在地上，髖高由資料的比例決定）；換了坐姿資料要重量。
HIP_SIT = {'rin': 17.41, 'old_k': 16.87, 'nurse': 16.35, 'night_worker': 16.0, 'resident': 15.98}
PELVIS = 3.5


def actor_scale(stage_id, kind):
    return SCALE[stage_id][kind]


def sit_y(stage_id, kind, seat_y):
    """坐在座面 seat_y 上時，腳底（演員原點）的 y。"""
    return round(seat_y + (HIP_SIT[kind] - PELVIS) * actor_scale(stage_id, kind), 1)


def stall_layers(scale):
    """宵夜麵攤的矮桌：地圖那一件拆成桌子和兩張塑膠凳，凜坐的那張從桌邊拉出來。
    桌子與碗筷照 meal_staging 的量測（吃麵的手勢對著碗）；攤車、燈籠、貓由關卡的擺設負責。"""
    d = 'res://art/environment/scene_props/dawn_noodle_stall/dawn_noodle_stall__%s.png'
    floor = FLOOR['ch1_dawn_noodle_stall']
    table = {"kind": "sprite", "id": "noodle_table", "path": d % 'noodle_bowls_table_stage',
             "pos": [meal_staging.TABLE_X, round(floor - meal_staging.TABLE_HEIGHT * scale, 1)],
             "scale": round(scale * meal_staging.TABLE_WIDTH / meal_staging.TABLE_SOURCE_WIDTH, 4), "level_prop": STALL_TABLE,
             "filter": "linear", "glow": False, "source_width": meal_staging.TABLE_SOURCE_WIDTH,
             # Bowl contacts stay in the frozen 304px source canvas after import/resize.
             "states": {"eaten": {"path": d % 'noodle_table_empty_stage'}}}
    return meal_staging.stools(floor, scale, d % 'noodle_bowls_table') + [table] + meal_staging.layers(floor, scale)


def level_layers(stage_id):
    """背景照片和照片範圍裡的擺設；麵攤的矮桌由 stall_layers 拆開來放。"""
    plate, anchor, x, scale = LEVEL_SETS[stage_id]
    level = LevelSet(plate, floor=FLOOR[stage_id], scale=scale, anchor=anchor, anchor_x=x)
    top = FLOOR[stage_id] - (20 * TILE - level.plate["rect"][1]) * scale
    layers = [layer for layer in level.layers(top, walls=True) if not layer["path"].endswith(f"/{STALL_TABLE}.png")]
    for layer in layers:
        if layer["path"].endswith("__hanging_lantern.png"):   # 關卡裡它的光只開六成；舞台沒有這個設定，疊上去會變成一顆白球
            layer["glow"] = False
    return layers


def write_stage(stage_id, scene, top, bottom, rain, glow, extra):
    tone = STAGE_TONE.get(stage_id, {})
    furniture = [dict(item) for item in FURNITURE.get(stage_id, [])]
    layers = [{"kind": "gradient", "top": top, "bottom": bottom, "parallax": 0.0}]
    layers += level_layers(stage_id) if stage_id in LEVEL_SETS else [
        {"kind": "sprite", "path": f"res://art/environment/scenes/{scene}.webp", "pos": [-64, -36.0], "scale": .5,
         "filter": "linear", "source_width": 1536},  # 原設計寬度；保留縮圖快取下的舞台比例。不能開 life。
        {"kind": "glow", "pos": [glow[0], glow[1]], "radius": glow[2], "color": glow[3], "intensity": 0.7, "additive": True,
         "alpha": tone.get('glow_alpha', 0.35), "pulse": 0.06, "pulse_depth": 0.2},
    ]
    if 'modulate' in tone:
        layers[1]["modulate"] = tone['modulate']
    if stage_id == 'ch1_revival_lounge':
        layers += [dict(LOUNGE_UMBRELLA)] + [dict(shadow) for shadow in LOUNGE_SHADOWS]
        for prop, kind in ((LOUNGE_POT, "soup_pot"), (LOUNGE_BOWL, "cup"), (LOUNGE_CUP, "cup")):
            layers.append(dict(prop, furniture_ref=prop["id"]))
            x, y = prop["pos"]
            width, height = prop["region"][2:]
            px, py = prop["pivot"]
            scale = prop["scale"]
            furniture.append({"id": prop["id"], "kind": kind,
                              "rect": [round(x - px * scale, 2), round(y - py * scale, 2),
                                       round(width * scale, 2), round(height * scale, 2)],
                              "support": "bar_counter"})
    if stage_id == 'ch1_revival_room':
        try:
            from . import clinic_staging
        except ImportError:
            import clinic_staging
        layers.extend(clinic_staging.layers())
        furniture.extend(clinic_staging.furniture())
    if extra == 'stall':
        scale = SCALE[stage_id]['rin']
        layers.extend(stall_layers(scale))
        # 座面在骨盆下方（坐姿的髖高決定它的高度）。
        seat = meal_staging.SEAT_Y
        bx = meal_staging.BENCH_X
        furniture.append({"id": "stool", "kind": "seat", "rect": [bx, round(seat, 1), meal_staging.BENCH_WIDTH, round(FLOOR[stage_id] - seat, 1)], "plane": "actor"})
    if rain:
        layers.append({"kind": "rain", "depth": "front", **RAIN_LAYER.get(stage_id, {'opacity': 0.35})})
    layers.append({"kind": "motes", "count": 24, "color": "#cfe0ff", "opacity": 0.3, "area": [0, 30, 640, 280], "drift": [2, -3], "size": 1.1, "seed": 7})
    data = {"camera": {"pos": [320, 180], "zoom": 1.0}, "floor": FLOOR[stage_id], "layers": layers}
    if furniture:
        data["furniture"] = furniture
    # 舞台檔一律 UTF-8（Windows 預設編碼會寫成 cp950，NE-500 曾因此把中文的 support 寫壞）。
    with open(os.path.join(STAGE_DIR, f'{stage_id}.json'), 'w', encoding='utf-8', newline='\n') as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write('\n')


# ---------------------------------------------------------------------------
# 步驟
# ---------------------------------------------------------------------------

def say(speaker, text, ja=None, en=None, style=None):
    step = {"do": "say", "speaker": speaker, "text": text}
    if style:
        step["style"] = style
    if ja or en:
        step["ja"] = ja or ""
        step["en"] = en or ""
        step["transcreate"] = True
    return step


def wait(t=0.5):
    return {"do": "wait", "time": t}


def cam(x, y, zoom=1.0, t=1.2, wait_for=False, feet=None):
    """feet：從這一步起最低的腳底 y 改成這個值（例如演員從檢查台下來、站回地板）。"""
    if feet is not None:
        _camera_floor[0] = feet
    step = {"do": "camera", "pos": [x, clamp_camera_y(y, zoom)], "zoom": zoom, "time": t}
    if wait_for:
        step["wait"] = True
    return step


def actor(ident, kind, x, y, facing=1, scale=2.0, speaker=None, pose=None, loop=None, weapon="", pose_reason=None, pose_support=None, seat_sag=None):
    step = {"do": "actor", "id": ident, "kind": kind, "pos": [x, y], "facing": facing, "scale": scale, "weapon": weapon}
    if seat_sag is not None:
        step["seat_sag"] = seat_sag
    if speaker:
        step["speaker"] = speaker
    if pose:
        step["pose"] = pose
    if loop:
        step["loop"] = loop
    if pose_reason:
        step["pose_reason"] = pose_reason
    if pose_support:
        step["pose_support"] = pose_support
    return step


def pose(ident, name, loop=None, pose_reason=None, pose_support=None):
    step = {"do": "pose", "id": ident, "pose": name}
    if loop is not None:
        step["loop"] = loop
    if pose_reason:
        step["pose_reason"] = pose_reason
    if pose_support:
        step["pose_support"] = pose_support
    return step


def move(ident, x, y, t=1.5, wait_for=True, pose_name=None, then=None, pose_reason=None, pose_support=None):
    """then：走到之後的姿勢（預設站著）；坐下的移動要寫 then='sit'，不然到了又站起來。"""
    step = {"do": "move", "id": ident, "to": [x, y], "time": t}
    if then:
        step["then"] = then
    if wait_for:
        step["wait"] = True
    if pose_name:
        step["pose"] = pose_name
    if pose_reason:
        step["pose_reason"] = pose_reason
    if pose_support:
        step["pose_support"] = pose_support
    return step


def face(ident, direction):
    return {"do": "face", "id": ident, "dir": direction}


def fx(kind, t=0.5, **kw):
    step = {"do": "fx", "kind": kind, "time": t}
    step.update(kw)
    return step


def sfx(ident, volume=-8):
    return {"do": "sfx", "id": ident, "volume": volume}


def fade(to=1.0, t=0.9):
    return {"do": "fade", "to": to, "time": t}


# 過場開著寬銀幕黑邊，對話框移到下黑邊之上，框頂約在 233／360（CutsceneChecker.FEET_MAX_SCREEN_Y）：
# 演員的腳底在畫面上的位置要在這條線之上，否則腳被框蓋住（舊值 266 是沒有黑邊時的框頂，ST-10 修正）。
# 鏡頭的畫面中心 y 因此不能太靠上：腳底畫面 y = 180 + (地面線 − 鏡頭 y) × 縮放 ≤ FEET_MAX_Y（留 3 像素邊距）。
FEET_MAX_Y = 229.7
_camera_floor = [None]


def clamp_camera_y(y, zoom):
    """鏡頭中心 y 的下限：讓目前舞台的腳底線落在對話框之上（沒有登記地面線的舞台不限制）。"""
    floor = _camera_floor[0]
    if floor is None:
        return y
    return max(y, round(floor - (FEET_MAX_Y - 180.0) / zoom, 1))


def stage(stage_id, x=320, y=180, zoom=1.0, fade_in=1.2, feet=None):
    """feet：這場戲裡最低的腳底 y。演員不站在地板上（坐在檢查台邊、腳懸空）時要給，
    鏡頭才不會為了讓沒人踩的地板露出來而往下壓、把頭切進上方黑邊。沒給就用舞台的地面線。"""
    _camera_floor[0] = FLOOR.get(stage_id) if feet is None else feet
    return {"do": "scene", "id": stage_id, "pos": [x, clamp_camera_y(y, zoom)], "zoom": zoom, "fade": fade_in}


def narrate(lines, t=2.4, at=None):
    """at：[左緣, 上緣, 最寬]，畫面像素；不給就放在畫面正中央。"""
    step = {"do": "narrate", "lines": lines, "time": t}
    if at:
        step["at"] = at
    return step


def title(text, sub, t=2.6, color="#35e0ff", x=0.0):
    step = {"do": "title", "text": text, "sub": sub, "time": t, "color": color}
    if x:
        step["x"] = x   # 標題左右移（畫面像素），落在舞台安靜的那一塊
    return step


def letterbox(on=True, t=0.6):
    return {"do": "letterbox", "on": on, "time": t}


def spaced(steps):
    """連續台詞超過 3 句時，自動插入短停頓（過場檢查器的限制）。"""
    out = []
    run = 0
    for step in steps:
        if step["do"] == "say":
            if run >= 3:
                out.append(wait(0.35))
                run = 0
            run += 1
        else:
            run = 0
        out.append(step)
    return out


SCENES = {}
RESPAWN = []
DEATH_SCENES = []


def animated(scene_id, steps, then=None, flags=None, budget=None):
    """budget：預估秒數上限（過場檢查器會估計並比對，見 CutsceneChecker.estimate_seconds）。"""
    scene = {"mode": "animated", "pose_policy": "supported"}
    if budget:
        scene["budget"] = budget
    if then:
        scene["then"] = then
    if flags:
        scene["set_flags"] = flags
    scene["steps"] = spaced(steps)
    SCENES[scene_id] = scene


def lines_scene(scene_id, mode, lines, then=None, flags=None, bark=False):
    """mode：radio（通訊面板）、bubbles（地圖氣泡，bark＝戰鬥短句 ≤16 字）、dialogue（人物對話，玩家主動）、cinematic。"""
    scene = {"mode": mode}
    if bark:
        scene["bark"] = True
    if then:
        scene["then"] = then
    if flags:
        scene["set_flags"] = flags
    scene["lines"] = [{"speaker": s, "text": t} for s, t in lines]
    SCENES[scene_id] = scene


def overlay_line(scene_id, speaker, text):
    """人物回訪的一句話：疊在地圖上的對話框（和第一章正式稿的回訪一樣），人物互動不能用通訊或氣泡。"""
    overlay_lines(scene_id, [(speaker, text)])


def overlay_lines(scene_id, lines):
    """疊在地圖上的短對話框：人物回訪或可以讀的物件（一到兩句）。"""
    SCENES[scene_id] = {"mode": "animated", "overlay": True, "steps": [{"do": "say", "speaker": s, "text": t} for s, t in lines]}


# ---------------------------------------------------------------------------
# 序幕與當舖（H1）
# ---------------------------------------------------------------------------

def build():
    """Populate the published SCENES API; new closure is an explicit opt-in."""
    SCENES.clear()
    RESPAWN.clear()
    DEATH_SCENES.clear()
    # 晚飯（廚房，進門就開始）：老K站在桌邊。氣泡不鎖操作；說完才寫旗標，樓梯才會開（出入口 S）。
    lines_scene('ch1_b_dinner', 'bubbles', [
        ('old_k', "今天的飯煮好了喔。"),
        ('rin', "這是今天的四十信用點。"),
        ('old_k', "我都已經切那麼小塊了。"),
        ('rin', "還是看得到。"),
    ], flags=['ch1_dinner_done'])
    lines_scene('ch1_t_oldk_1', 'dialogue', [
        ('old_k', "妳這個月跑第幾趟了？"),
        ('rin', "九趟。"),
        ('old_k', "妳是在趕什麼啦。"),
        ('rin', "別人接得比我多。"),
        ('old_k', "他們接得再多，家裡有人煮好飯在等嗎？坐下來吃啦。"),
    ])
    lines_scene('ch1_t_oldk_2', 'dialogue', [
        ('old_k', "記得回來吃飯。"),
        ('rin', "知道啦。"),
        ('old_k', "外面的水又漲了，走路看路喔。"),
    ])

    # 老K對死亡的反應（累計死亡 1 次、4 次以上時換句子）
    lines_scene('ch1_t_oldk_d1', 'dialogue', [
        ('old_k', "…又死了？"),
        ('rin', "我只是路過而已。"),
        ('old_k', "臉都白成這樣了還路過。湯在鍋裡喔。"),
    ])
    lines_scene('ch1_t_oldk_d4', 'dialogue', [
        ('old_k', "這是這個月第幾次了？"),
        ('rin', "你別數啦。"),
        ('old_k', "我不數怎麼知道米要買多少。"),
    ])

    # 屋頂：鷺在等。到達時氣泡，差事是玩家主動的人物對話（說完旗標 ch1_heard_brief，前門才開）。
    lines_scene('ch1_b_roof', 'bubbles', [
        ('egret', "小鬼，妳遲到三分鐘。"),
        ('rin', "老K在吃飯。"),
        ('egret', "那老頭永遠在吃飯。"),
    ])
    lines_scene('ch1_t_egret_1', 'dialogue', [
        ('egret', "這次要去碼頭倉庫，拿回保險箱裡存著帳目的資料盤。"),
        ('egret', "看門狗是倉庫的保全機甲，牠的脾氣可不好。"),
        ('rin', "是誰委託的？"),
        ('egret', "是天穹那邊要的，我沒追問來路，你也別問。"),
        ('rin', "你不跟我去？"),
        ('egret', "我今晚要去看一個人，下次再跟你說。"),
        ('egret', "你可別一個人死，連陪你喝酒的人都沒有。"),
        ('egret', "看到那座塔沒有？塔頂能看到真的太陽。"),
    ], flags=['ch1_heard_brief'])
    lines_scene('ch1_t_egret_2', 'dialogue', [
        ('egret', "晴岸？有太陽的那邊欸。妳發財啦？"),
        ('rin', "還早。"),
        ('egret', "妳要買給誰？"),
        ('rin', "反正不是我。"),
        ('egret', "老頭子喔。他連二樓都懶得爬，妳要他搬到天上去？"),
        ('rin', "他說他不搬。"),
        ('egret', "他嘴上說不要的東西，最後都收得好好的。妳帶他去看一次就知道了。"),
    ])

    # 出門「帶傘了嗎」（ST-68，CUTSCENE_PLAN.md CH1-1）：全作的情感核心第一次由老K當面問。
    # 原本是凜走上街時的兩句轉述氣泡；同一個街口觸發點（凜第一次踏上街就播，只播一次），演的是剛才在店門口那一刻。
    # 傘桶、門與雨聲是過場線要補的舞台需求（CH01_STAGING_REQUESTS.md）。
    # 走位照 CH01_STAGING_REQUESTS.md（NE-500，shop_staging.umbrella_at_the_door）。
    import shop_staging
    animated('ch1_b_street_in', shop_staging.umbrella_at_the_door(say, wait, fade), budget=20.0)
    # 市集口的兩個人（ST-59）：走過時聽見他們聊收帳通知；可以上前說話，回訪、凜死過、打通路障後各有一句新的（一句話用疊在地圖上的對話框）。
    lines_scene('ch1_b_street_chatter', 'bubbles', [
        ('dock_worker', "收帳的把市集封起來了，菜車今天只能從碼頭那邊繞。"),
        ('flyer', "十四號的門口又被貼催繳單了，這個月都第三張了欸。"),
        ('dock_worker', "他們的人還站在路口，你從後面繞過去啦。"),
    ])
    lines_scene('ch1_t_street_flyer', 'dialogue', [
        ('flyer', "這張給妳啦。禮拜天傍晚，回音派會在港口廣場講道。"),
        ('rin', "上面說醒過來的人都只是回音，妳真的相信嗎？"),
        ('flyer', "妳翻到背面看，那行是我兒子偷偷寫的。他爸復原過兩次，他說爸爸還是爸爸。"),
        ('flyer', "我哪管那麼多，發完這一疊就有一碗湯可以喝，那碗湯是真的。"),
    ])
    overlay_line('ch1_t_street_flyer_revisit', 'flyer', "傳單妳都拿了，怎麼還站在這裡陪我淋雨？快走啦。")
    overlay_line('ch1_t_street_flyer_died', 'flyer', "妳臉怎麼這麼白，是不是才剛醒？來，先到屋簷下躲一下雨。")
    overlay_line('ch1_t_street_flyer_open', 'flyer', "路口那幾個都被打倒了？那十四號他們家今晚可以好好睡了。")
    lines_scene('ch1_t_street_worker', 'dialogue', [
        ('dock_worker', "菜車過不來，我今晚沒東西可以搬，錢也不用領了。"),
        ('rin', "他們要封到什麼時候？"),
        ('dock_worker', "有人肯付錢，他們就會開了啊。可是大家都在等別人先付。"),
    ])
    overlay_line('ch1_t_street_worker_revisit', 'dock_worker', "妳要去碼頭嗎？那間倉庫的燈一整晚都沒關，妳自己小心一點。")
    overlay_line('ch1_t_street_worker_died', 'dock_worker', "妳身上都是消毒水的味道，是不是才剛醒？先坐一下，這裡沒有人會趕妳。")
    overlay_line('ch1_t_street_worker_open', 'dock_worker', "菜車進來了欸！我把這些搬完，今晚就有錢可以領了。")
    # 宵夜麵攤出口頂上的鐵皮棚，地圖線做的「野貓角落」（要從凳子堆旁的矮雨棚爬上去才看得到）。
    overlay_lines('ch1_t_stall_cat_bowl', [
        ('label', "鐵皮棚上擺著一只缺口的碗，碗底還剩一點麵湯。"),
        ('label', "旁邊的鐵皮用粉筆寫著：灰貓每天天亮的時候會過來，不要趕牠，湯裡面不要放蔥。"),
    ])
    lines_scene('ch1_g06_lamp', 'radio', [
        ('lamp', "喂喂，聽得到嗎？我是燈，今晚我幫妳看路。市集被收帳人封起來了，我們改走碼頭。"),
        ('rin', "你太大聲了。"),
    ])
    lines_scene('ch1_g06_tip_slide', 'radio', [
        ('lamp', "快用滑的！妳在滑的時候，他們打不到妳。"),
    ])
    lines_scene('ch1_g06_tip_blade', 'radio', [
        ('lamp', "那麼近就用刀啦，等妳瞄準都天亮了。"),
    ])
    lines_scene('ch1_g06_tip_collector', 'radio', [
        ('lamp', "穿黃衣服的是收帳人，專門幫人討債。小心，他們打人很痛。"),
    ])
    lines_scene('ch1_g06_clear', 'radio', [
        ('lamp', "倉庫在最裡面，還要走一段。妳無聊的話，我講笑話給妳聽。"),
    ])
    # 鎖場開始時凜的戰鬥短句（≤16 字、≤2 句）
    lines_scene('ch1_k_plaza', 'bubbles', [('rin', "廣場有人。")], bark=True)
    lines_scene('ch1_k_blockade', 'bubbles', [('rin', "收帳的，好幾個。")], bark=True)
    lines_scene('ch1_k_vault', 'bubbles', [('rin', "保險箱前面站了人。")], bark=True)
    lines_scene('ch1_k_walkway', 'bubbles', [('rin', "上面也有。")], bark=True)
    # 第一次撿到武器時播一次（玩法線的武器取得資料指到這些場景，NE-433）
    lines_scene('ch1_rifle_pickup', 'bubbles', [('rin', "裡面還有子彈，借我用一下。")], bark=True)

    # 倉庫：看門狗、水位謎、保險箱（都是廣播或氣泡）
    lines_scene('ch1_g07_dog', 'radio', [
        ('lamp', "看門狗在大廳最裡面，好像在睡覺。"),
        ('rin', "牠有多大隻？"),
    ])
    # 看門狗的提示（NE-606）：都是本來就在的東西，沒有人說該怎麼打。閒聊在街上的守衛後門外聽到；哨子那條路過關後，在裡面那扇後門再聽到一次。
    lines_scene('ch1_b_canteen_boots', 'bubbles', [('canteen_cook', "鞋子不要放我桌上啦。")])
    lines_scene('ch1_b_canteen_boots_forgot', 'bubbles', [('socks_guard', "喔，我忘記穿回去了。")])
    lines_scene('ch1_b_dog_wound_up', 'bubbles', [('dog_handler', "你怎麼又繞進去了。")])
    lines_scene('ch1_b_noodle_guard_up', 'bubbles', [('wh_guard', "誰啊，我麵才剛加辣椒欸！")])   # 後門外吃麵的守衛被驚動（NE-682）
    lines_scene('ch1_b_hall_guards_shoes', 'bubbles', [
        ('wh_guard', "等一下換我們巡了，鞋子記得脫喔。"),
        ('wh_guard_b', "地板很冰欸。老高昨天踩到釘子，咬著袖子走完一整圈。"),
        ('wh_guard', "他後來有去看醫生嗎？"),
        ('wh_guard_b', "有啊，回來就跟老闆要錢買厚襪子。"),
    ])
    # 看門狗換階段（ST-98）：牠不說話，說話的是後門外那兩個守衛，隔著門聽到的。
    lines_scene('ch1_b_dog_blind_door', 'bubbles', [
        ('wh_guard', "裡面怎麼那麼大聲？"),
        ('wh_guard_b', "牠的燈又壞了啦。"),
    ])
    lines_scene('ch1_b_dog_dock_door', 'bubbles', [
        ('wh_guard', "你有沒有聽到有東西在拖？"),
        ('wh_guard_b', "那個底座不是釘在地板上嗎？"),
    ])
    lines_scene('ch1_b_dog_two_hooks', 'bubbles', [('rin', "那扇門只剩兩個鉤子勾著。")])
    lines_scene('ch1_b_vault_guards_dog_asleep', 'bubbles', [
        ('wh_guard', "狗今天睡得很熟欸。"),
        ('wh_guard_b', "你小聲一點。上次把牠吵醒，我的便當被牠踩成一片。"),
    ])
    lines_scene('ch1_g07_third_loss', 'radio', [('old_k', "這麼晚了，巷口那隻黃狗還坐在店門口等妳。我叫牠回去，牠都不走喔。")])
    lines_scene('ch1_c11_watchdog', 'radio', [
        ('lamp', "還好，只有一個頭。我看過三個頭的。"),
        ('rin', "你平常都在看什麼？"),
    ])
    lines_scene('ch1_g10_pit', 'radio', [
        ('rin', "踏板在坑的最底下。我站上去的話，水會淹過我的頭。"),
        ('lamp', "嗯。水漲滿之後門才會打開。……就是，妳要先死一次。"),
    ])
    lines_scene('ch1_g10_pit2', 'radio', [
        ('rin', "那我死了之後，門會關回去嗎？"),
        ('lamp', "不會啦，水也不會退掉。妳醒來之後，從浮橋走過來就好。"),
    ])
    lines_scene('ch1_g10_cross', 'radio', [
        ('rin', "還真方便。"),
        ('lamp', "方便個頭啦。我剛剛一直在等妳出聲，等了好久。"),
    ])
    lines_scene('ch1_g10_disk', 'radio', [
        ('lamp', "資料盤記著收帳人的帳，天穹為什麼要查這個？"),
        ('rin', "我不知道來路，錢到了就行。"),
    ])

    # 過場 2／3：診間醒來（第一次死亡後、重生前播出，≤45 秒）：講清楚怎麼被運來、為什麼在這裡、之後怎麼辦。凜坐在檢查台的邊緣，腿垂下來
    st = 'ch1_revival_room'
    animated('ch1_c09_wake', [
        # 凜坐在檢查台上，腳不著地：以她的腳底限制鏡頭，頭與馬尾留在 21:9 遮幅內（ST-22）。
        stage(st, 316, 205, 1.4, 1.0, feet=sit_y(st, 'rin', 196)),
        # NE-530：坐深 0.58 讓臀部剛好落在檢查台座面 y=194（seat_contact_scan --solve 量測）。
        actor('rin', 'rin', 316, sit_y(st, 'rin', 196), 1, scale=actor_scale(st, 'rin'), pose='sit', speaker='rin', seat_sag=0.578,
              pose_reason='復原後坐在檢查台邊緣醒來。', pose_support='診間檢查台座面：舞台 x=316、y=196；腳底由 sit_y 量測。'),
        fx('flash', 0.6),
        wait(1.2),
        say('rin', "幹，我嘴巴裡都是金屬的味道。"),
        wait(0.8),
        say('lamp', "歡迎回來。妳死了十一分鐘。", ja="おかえり。十一分、死んでたよ。", en="Welcome back. You were dead for eleven minutes."),
        say('rin', "誰把我弄到這的？"),
        say('lamp', "一個灰衣人開貨車送你來，沒收錢就走了。"),
        wait(0.8),
        say('rin', "這間診所我沒登記過。"),
        say('lamp', "這裡用天穹的技術復原身體，第一次來要先建檔。"),
        say('lamp', "建檔後就登記電話亭，下次會在備份的亭子醒來。"),
        say('rin', "你聲音跟電話亭那個好像。", ja="お前の声、電話ボックスのやつに似てるな。", en="You sound like the one in the phone booth."),
        say('lamp', "港區的男生聲音聽起來都差不多啦。"),
        wait(0.9),
        say('rin', "復原也要收費吧？"),
        say('lamp', "這次建檔免費，下次復原要扣信用點，記憶也會磨損。"),
        say('rin', "磨多少？"),
        say('lamp', "沒人量得準。"),
        wait(0.8),
        # 她從檢查台下來站到地板上：鏡頭跟著往下，靴子才不會被對話框蓋住。
        # 站起來後全身約 145 像素高：1.4 倍時頭會進上方黑邊，拉遠到 1.25（ST-10）。
        cam(316, 205, 1.25, 0.8, feet=FLOOR[st]),
        pose('rin', 'idle'),
        say('rin', "我先回去了。"),
        wait(0.5),
        fade(1.0, 1.2),
    ], flags=['ch1_first_death_done'], budget=45.0)
    # 死亡之後的短演出：在電話亭醒來時的一句通訊（前幾次完整，之後縮短）
    lines_scene('ch1_d_back_a', 'radio', [('lamp', "歡迎回來。……錢扣了。")])
    lines_scene('ch1_d_back_b', 'radio', [('lamp', "再來一次，沒關係。")])
    lines_scene('ch1_d_back_c', 'radio', [('lamp', "…歡迎回來。")])
    DEATH_SCENES.append({"scene": "ch1_c09_wake", "unless_flag": "ch1_first_death_done", "free": True, "register_checkpoint": True})
    RESPAWN.append({"scene": "ch1_d_back_a", "min_deaths": 1, "max_deaths": 3, "repeat": True})
    RESPAWN.append({"scene": "ch1_d_back_b", "min_deaths": 4, "max_deaths": 9, "repeat": True})
    RESPAWN.append({"scene": "ch1_d_back_c", "min_deaths": 10, "repeat": True})
    RESPAWN.append({"scene": "ch1_g07_third_loss", "min_deaths": 3, "counter": "ch1_watchdog_losses",
                    "when": {"not": {"flag": "watchdog_defeated", "equals": True}}})

    # 復原館與麵攤（可走動的場景，不是過場）：進門一句氣泡，人物對話由玩家主動；說完才開出口（旗標有人讀）。
    lines_scene('ch1_b_lounge', 'bubbles', [('ali', "先坐下喝湯吧，湯還熱著。")])
    lines_scene('ch1_t_ali_1', 'dialogue', [
        ('ali', "剛從電話亭醒來嗎？"),
        ('rin', "我剛從電話亭醒來。"),
        ('ali', "你還能自己走進來，運氣真好。復原餐是補身的熱湯，要吃餐還是喝酒？"),
        ('rin', "湯和酒我都要。"),
        ('ali', "您貴姓？"),
        ('rin', "凜。"),
        ('ali', "我叫阿梨，名字取的是梨子的梨。別跟人分梨吃，老人說這樣會分開。"),
        ('rin', "兩下，再一下。"),
    ], flags=['ch1_met_ali'])
    lines_scene('ch1_t_ali_2', 'dialogue', [
        ('rin', "這湯怎麼是甜的？"),
        ('ali', "放了一顆梨。"),
        ('ali', "我下班了。這個不是工作。"),
        ('rin', "這份要多少錢？"),
        ('ali', "放著吧。"),
    ])
    lines_scene('ch1_t_ali_4', 'dialogue', [('ali', "吃完再走。"), ('rin', "兩下，再一下。"), ('ali', "天快亮了。")])
    lines_scene('ch1_t_ali_3', 'dialogue', [
        ('rin', "這份要多少錢？"),
        ('ali', "不收錢。"),
        ('rin', "那我欠你。"),
        ('ali', "那就欠著。"),
        ('ali', "我最近被收帳人盯上了。"),
        ('rin', "他們要你還多少？"),
        ('ali', "錢不是問題。他們一直在加。"),
        ('ali', "我住市集後方三樓，敲三下再敲兩下，我就知道是你。"),
    ], flags=['knows_ali_address'])


def build_production_source():
    """Return complete authored source; this does not change loaded game data."""
    return build_source()


def _retained_document(source):
    build()
    # ST-16's P06 owns the upstream exit.  Do not replay the old trial-gun intro
    # after that exit or fabricate a completed prologue in this chapter source.
    superseded = set(source.segments) | {"ch1_t_ali_2", "ch1_t_ali_3"}
    retained = {ident: scene for ident, scene in SCENES.items() if ident not in superseded}
    return {"chapter": CHAPTER, "speakers": SPEAKERS, "respawn_scenes": RESPAWN,
            "death_scenes": DEATH_SCENES, "scenes": retained}


def main(argv=None):
    """預設輸出正式第一章（作者來源 ch1_closure.py 經 ch1_runtime_backend.py 轉譯）。
    --check-closure-source 只檢查作者來源、不寫檔。本檔的 build() 仍提供舊稿的舞台與保留場景給轉譯器使用。"""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check-closure-source", action="store_true", help="CPU source/producer report; never writes Story JSON or stages")
    args = parser.parse_args(argv)
    if args.check_closure_source:
        report = source_report(build_production_source())
        print(json.dumps(report, ensure_ascii=False, indent=2))
        return 1 if report["source_errors"] else 0
    import ch1_runtime_backend
    return ch1_runtime_backend.main()


if __name__ == '__main__':
    raise SystemExit(main())
