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
    from . import kitchen_staging, meal_staging
    from .ch1_closure import ProductionNotReady, build_source, compile_production, source_report
except ImportError:
    import kitchen_staging
    import meal_staging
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

# 新的講者（凜、老 K 沿用舊檔裡的定義）。頭像先借用現有的圖，之後換成正式立繪。
SPEAKERS = {
    "egret": {"name": "鷺", "color": "#ffb066", "portrait": "res://art/portraits/egret.png"},
    "lamp": {"name": "燈", "color": "#8fe39a", "portrait": "res://art/portraits/lamp.png"},
    "ali": {"name": "阿梨", "color": "#ff8fc0", "portrait": "res://art/portraits/ali.png"},
    "voice": {"name": "錄音", "color": "#9ad7ff", "portrait": "res://art/portraits/system.png", "formal": True},
    # 港區街道的場景人物（ST-59）：市集口的安全段，提示牌說「有人發傳單、有人聊天」的那兩個人。
    "flyer": {"name": "發傳單的人", "color": "#c9b8e0", "portrait": "res://art/portraits/resident.png"},
    "dock_worker": {"name": "夜班工人", "color": "#c8b090", "portrait": "res://art/portraits/night_worker.png"},
}

# ---------------------------------------------------------------------------
# 舞台：BG-11 的場景立繪（1536×864）縮成 0.5 倍鋪滿，腳底線依各張圖的地面位置而定
# ---------------------------------------------------------------------------
# 舞台是 BG-11 的場景立繪（1536×864）縮成 0.5 倍鋪滿（-64,-36 起，涵蓋 -64..704 × -36..396）。
# 立繪裡家具是真實比例，所以角色的縮放要照畫面比例（每個場景不同，量自畫面上的桌椅、櫃台、欄杆高度）；
# 坐姿以量到的座位高度算：y = 座面 + (坐姿髖高 - 骨盆半高) × 縮放（髖高是各骨架坐著時髖部離腳底的高度）。
# 舞台座標除了立繪還有：腳底的地面線、各演員的縮放、預設的鏡頭（對話框在畫面下緣約 22%，所以腳底要落在畫面約 70% 以上）。
STAGES = {
    # 舞台 id: (場景立繪, 底色上, 底色下, 雨, 光暈, 額外圖層)
    'ch1_pawnshop_front': ('pawnshop_front', '#120d09', '#241810', False, [330, 70, 230, '#ffb066'], []),
    'ch1_pawnshop_kitchen': ('pawnshop_kitchen', '#0d1410', '#1b241a', False, [300, 40, 200, '#e8e090'], []),
    'ch1_rooftop': ('rooftop', '#06101f', '#0c1c33', True, [560, 40, 200, '#ffd77a'], []),
    'ch1_revival_room': ('revival_room', '#d8e4ee', '#f4f8fb', False, [320, 60, 260, '#8fd8ff'], []),
    'ch1_revival_lounge': ('revival_lounge', '#160812', '#2a1022', False, [320, 120, 240, '#ff3fa4'], []),
    'ch1_dawn_noodle_stall': ('dawn_noodle_stall', '#1a2230', '#3a4658', True, [330, 140, 220, '#cfe0ff'], 'stall'),
}
# 立繪的色調與光暈強度（沒列的用原圖與預設光暈）。全白的房間要把背景壓到比白髮暗一階並改用冷色光暈，
# 頭髮與臉才不會和窗糊成一片（NE-251；量測：tools/ne251_wake_probe.tscn 的 washed 要低於 5%）。
STAGE_TONE = {
    'ch1_revival_room': {'modulate': '#b4c6d4', 'glow_alpha': 0.22},
}
# 地面線（腳底 y）與座位（座面 y；沒有就是 None）。
FLOOR = {
    'ch1_pawnshop_front': 348, 'ch1_pawnshop_kitchen': 304, 'ch1_rooftop': 262,
    'ch1_revival_room': 280, 'ch1_revival_lounge': 262, 'ch1_dawn_noodle_stall': 300,
}
# 立繪裡畫好的家具（ST-10）：讓場景檢查知道坐的地方、家具大小與是否落地（規則與比例表見 data/cutscene/stage_proportions.json）。
# rect＝[x, 頂面 y, 寬, 高]（舞台座標，量自立繪）；plane＝actor 時站著的演員不能和它重疊。
# 天氣線 BG-107 對每個舞台調的雨（當時直接改在舞台檔上，NE-500 寫回這裡）。
RAIN_LAYER = {
    'ch1_rooftop': {'opacity': 0.45},
    'ch1_dawn_noodle_stall': {'opacity': 0.55, 'rain': 0.3, 'color': '#56677f', 'wind': -0.1},
}
FURNITURE = {
    # 屋頂：水塔左邊那個電箱（頂面 y≈200、底邊 y≈232，NE-500 疊格線量）。劇本 C1-03 鷺坐在水塔邊，坐的就是它。
    'ch1_rooftop': [{"id": "roof_utility_box", "kind": "seat", "rect": [520, 203, 42, 29], "support": "立在女兒牆前的碎石屋頂上（背景那一層，比演員的地面線遠 30 像素）"}],
    # 診間的復原檢查台：量自立繪（台面 y≈194、台座落在地面 280、x 243～388）。比一般診療台高，凜坐在邊緣腳懸空是劇本要的。
    # high：檢查台比小腿高，坐著腳懸空是正常的（NE-530 的坐姿檢查不要求腳踩地，但要是彎膝的坐姿）。
    'ch1_revival_room': [{"id": "exam_table", "kind": "treatment_bed", "rect": [243, 194, 145, 86], "high": True}],
    # 以下三個舞台量自立繪（ST-10，2026-10-12；把立繪縮成舞台座標後疊格線量）。演員的縮放要讓這些家具落在比例表內：
    # 店面的櫃台在演員後面那一層（底邊 y≈336，比地面線 348 遠一點）。
    'ch1_pawnshop_front': [{"id": "shop_counter", "kind": "counter", "rect": [36, 207, 444, 129]}],
    # 來源畫布中的實際家具表面；與廚房背景一起轉換。
    'ch1_pawnshop_kitchen': kitchen_staging.FURNITURE,
    # 復原館：吧台（檯面 y≈178、底邊 y≈250）與四張吧台凳（座面 y≈203、底座 y≈252，NE-500 疊格線量）。都在演員後面那一層。
    # 凜坐第三張（x 232～262），面向站在吧台邊的阿梨（劇本 C1-12：凜走進來，坐下）。
    'ch1_revival_lounge': [{"id": "bar_counter", "kind": "counter", "rect": [56, 178, 372, 72]},
                           {"id": "bar_stool", "kind": "bar_stool", "rect": [81, 204, 30, 47]},
                           {"id": "bar_stool_2", "kind": "bar_stool", "rect": [156, 203, 30, 49]},
                           {"id": "bar_stool_3", "kind": "bar_stool", "rect": [232, 203, 30, 49]},
                           {"id": "bar_stool_4", "kind": "bar_stool", "rect": [327, 203, 30, 49]}],
}
# 個別舞台的來源畫布與縮放；廚房採用無烘入壺的立繪，互動道具另層組裝。
STAGE_ART = {
    'ch1_pawnshop_kitchen': kitchen_staging.BACKGROUND,
}
# 吧台檯面在立繪裡是 y 178～184 的一條；東西放在中間，不放在後緣（放後緣看起來像浮在檯面後面）。
COUNTER_Y = 181.5


def counter_shadow(ident, x, half_width):
    """檯面上東西底下的接觸陰影。東西拿起來或移走時用 prop_visible 關掉，放下的位置另放一塊。"""
    return {"kind": "poly", "id": ident, "color": "#16050cb0", "visible": False, "points": [
        [round(x + half_width * math.cos(i * math.tau / 16), 2), round(COUNTER_Y - 0.2 + 1.1 * math.sin(i * math.tau / 16), 2)]
        for i in range(16)]}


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
    "pos": [44, 248], "region": [18, 0, 108, 276], "pivot": [38, 274], "angle": 0.2,
    "scale": 0.195, "source_width": 152, "filter": "linear", "modulate": "#93706a",
    "support": "斜靠在吧台左端",
}
from shop_staging import shop_front_layers  # noqa: E402  店面的櫃台前緣、地下室門、傘桶、凜的本子（NE-500）


# 演員縮放：{舞台: {骨架: 縮放}}。同一個舞台上的人高度大致一致。
SCALE = {
    # 店面：櫃台約 0.65 個身高。老 K 用 3.6：3.7 在 21:9 黑邊與對話框之間（畫面 43～232）差 2 像素放不下。
    'ch1_pawnshop_front': {'rin': 3.4, 'old_k': 3.6},
    # 廚房的桌椅與門是照 3.9～4.3 畫的（桌面 109 像素）。用 3.9／4.0 搭配延展版立繪把鏡頭拉遠到 0.8，
    # 人在畫面上的大小不變，桌子回到約 0.48 個身高（原本用 3.0 是把人縮小，桌面高到腰以上）。
    'ch1_pawnshop_kitchen': {'rin': 3.9, 'old_k': 4.0},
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
    """宵夜麵攤的立繪只有街道：麵攤、桌子與燈籠用場景專屬物件的貼圖補上。
    每個物件的邏輯大小（w×h，世界像素，與關卡裡的道具資料一致）乘上演員的縮放就是舞台上的大小；
    貼圖的解析度各不相同（麵攤 6 倍、其他 10 倍），所以縮放要用「邏輯寬 ÷ 貼圖寬」算，不能寫死倍率。"""
    from PIL import Image
    d = 'res://art/environment/scene_props/dawn_noodle_stall/dawn_noodle_stall__%s.png'
    disk = os.path.join(ROOT, 'art', 'environment', 'scene_props', 'dawn_noodle_stall', 'dawn_noodle_stall__%s.png')
    floor = FLOOR['ch1_dawn_noodle_stall']

    def sprite(name, x, w, h, lift=0.0):
        with Image.open(disk % name) as texture:
            tex_w = texture.width
        layer = {"kind": "sprite", "path": d % name, "pos": [round(x, 1), round(floor - (h + lift) * scale, 1)],
                 "scale": round(scale * w / tex_w, 4), "filter": "linear", "glow": True, "source_width": tex_w}
        if lift > 0.0:
            layer["support"] = "hang"  # 掛在別的東西上，底邊不在地面線（場景檢查依這個欄位略過落地檢查）
        return layer
    # 燈籠（連繩）掛在攤車頂的前緣，下緣高過頭頂（lift 是世界像素，也要乘上縮放）。
    table = sprite('noodle_bowls_table', meal_staging.TABLE_X, meal_staging.TABLE_WIDTH, meal_staging.TABLE_HEIGHT)
    # Bowl contacts stay in the frozen 304px source canvas after import/resize.
    table.update(glow=False, source_width=meal_staging.TABLE_SOURCE_WIDTH,
                 scale=round(scale * meal_staging.TABLE_WIDTH / meal_staging.TABLE_SOURCE_WIDTH, 4))
    table.update(id="noodle_table", states={"eaten": {"path": "res://art/environment/scene_props/dawn_noodle_stall/dawn_noodle_stall__noodle_table_empty.png"}})
    return [sprite('ali_noodle_cart', 395, 58.1, 66.0), table,
            sprite('hanging_lantern', 405, 16.9, 33.0, 30.0)] + meal_staging.layers(floor, scale)


def write_stage(stage_id, scene, top, bottom, rain, glow, extra):
    tone = STAGE_TONE.get(stage_id, {})
    furniture = [dict(item) for item in FURNITURE.get(stage_id, [])]
    art = STAGE_ART.get(stage_id, dict(path=scene + '.webp', pos=[-64, -36.0], width=1536, scale=.5))
    layers = [
        {"kind": "gradient", "top": top, "bottom": bottom, "parallax": 0.0},
        {"kind": "sprite", "path": f"res://art/environment/scenes/{art['path']}", "pos": art["pos"], "scale": art["scale"],
         "filter": "linear", "source_width": art["width"]},  # 原設計寬度；保留縮圖快取下的舞台比例。不能開 life。
        {"kind": "glow", "pos": [glow[0], glow[1]], "radius": glow[2], "color": glow[3], "intensity": 0.7, "additive": True,
         "alpha": tone.get('glow_alpha', 0.35), "pulse": 0.06, "pulse_depth": 0.2},
    ]
    if 'modulate' in tone:
        layers[1]["modulate"] = tone['modulate']
    if stage_id == 'ch1_pawnshop_front':
        layers[2:2] = [dict(layer) for layer in shop_front_layers()]
    if stage_id == 'ch1_revival_lounge':
        layers[2:2] = [dict(LOUNGE_UMBRELLA)] + [dict(shadow) for shadow in LOUNGE_SHADOWS]
        for index, (prop, kind) in enumerate(((LOUNGE_POT, "soup_pot"), (LOUNGE_BOWL, "cup"), (LOUNGE_CUP, "cup")), start=3 + len(LOUNGE_SHADOWS)):
            layers.insert(index, dict(prop, furniture_ref=prop["id"]))
            x, y = prop["pos"]
            width, height = prop["region"][2:]
            px, py = prop["pivot"]
            scale = prop["scale"]
            furniture.append({"id": prop["id"], "kind": kind,
                              "rect": [round(x - px * scale, 2), round(y - py * scale, 2),
                                       round(width * scale, 2), round(height * scale, 2)],
                              "support": "bar_counter"})
    if stage_id == 'ch1_pawnshop_kitchen':
        try:
            from .kitchen_staging import layers as kitchen_layers
        except ImportError:
            from kitchen_staging import layers as kitchen_layers
        layers.extend(kitchen_layers())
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
        # 麵攤旁的小板凳：座面在骨盆下方（坐姿的髖高決定它的高度）。
        seat = meal_staging.SEAT_Y
        bx = meal_staging.BENCH_X
        furniture.append({"id": "stool", "kind": "seat", "rect": [bx, round(seat, 1), meal_staging.BENCH_WIDTH, round(FLOOR[stage_id] - seat, 1)], "plane": "actor"})
        layers.append({"kind": "poly", "points": [[bx, seat], [bx + 30, seat], [bx + 30, seat + 3], [bx, seat + 3]], "color": "#6a4a30", "parallax": 1.0})
        layers.append({"kind": "poly", "points": [[bx + 4, seat + 3], [bx + 7, seat + 3], [bx + 7, FLOOR[stage_id]], [bx + 4, FLOOR[stage_id]]], "color": "#4a3320", "parallax": 1.0})
        layers.append({"kind": "poly", "points": [[bx + 23, seat + 3], [bx + 26, seat + 3], [bx + 26, FLOOR[stage_id]], [bx + 23, FLOOR[stage_id]]], "color": "#4a3320", "parallax": 1.0})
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


def narrate(lines, t=2.4):
    return {"do": "narrate", "lines": lines, "time": t}


def title(text, sub, t=2.6, color="#35e0ff"):
    return {"do": "title", "text": text, "sub": sub, "time": t, "color": color}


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
    # ---------------------------------------------------------------------
    # 過場 1／3：開場（≤20 秒）：雨、水位、老 K、差事、一成照抽。其他劇情都在地圖上（氣泡、廣播、人物對話）。
    # 設計與逐窗口表見 design/13-story-v2/CH01_NARRATIVE_V2.md。
    # ---------------------------------------------------------------------
    st = 'ch1_pawnshop_front'
    y = FLOOR[st]
    animated('ch1_c01_open', [
        {"do": "scene", "id": "rainy_harbor", "pos": [320, 330], "fade": 1.0},
        narrate(["港區水位三點二公尺，持續上升"], 1.6),
        fx('lightning', 0.5),
        title("傘", "かさ　Kasa", 1.8),
        # 黑邊開著時腳底到框頂 233、頭頂到黑邊 45 之間只有約 184 像素（ST-10）：老 K 站著約 207，鏡頭拉遠到 0.88。
        stage(st, 320, 250, 0.88, 1.0),
        actor('rin', 'rin', 385, y, -1, scale=actor_scale(st, 'rin'), pose='idle'),
        actor('k', 'old_k', 175, y, 1, scale=actor_scale(st, 'old_k'), speaker='old_k', loop='wipe_hands'),
        sfx('pickup', -16),
        wait(0.4),
        say('old_k', "鷺是接案的，她在屋頂等你。"),
        pose('rin', 'idle'),
        say('rin', "管著這座城的天穹又找我？你還抽一成保我復原？"),
        say('old_k', "保費照抽喔。先去後面試槍。"),
        fade(1.0, 0.8),
    ], budget=20.0)

    # 晚飯（廚房，進門就開始）：老 K 站在桌邊。氣泡不鎖操作；說完才寫旗標，樓梯才會開（出入口 S）。
    lines_scene('ch1_b_dinner', 'bubbles', [
        ('old_k', "今天的飯煮好了喔。"),
        ('rin', "這是今天的四十信用點。"),
        ('old_k', "我把紅蘿蔔切很細了啊。"),
        ('rin', "還是看得到。"),
    ], flags=['ch1_dinner_done'])
    lines_scene('ch1_t_oldk_1', 'dialogue', [
        ('old_k', "這個月接了幾次差事？"),
        ('rin', "這個月接了九次。"),
        ('old_k', "你接得太多了喔。"),
        ('rin', "別人接得比我多，我還行。"),
        ('old_k', "飯要涼了喔，先吃飯吧。"),
    ])
    lines_scene('ch1_t_oldk_2', 'dialogue', [
        ('old_k', "記得回來吃飯。"),
        ('rin', "知道啦，我會回來吃。"),
        ('old_k', "外面的水又漲了，走路看著點喔。"),
    ])

    # 老 K 對死亡的反應（累計死亡 1 次、4 次以上時換句子）
    lines_scene('ch1_t_oldk_d1', 'dialogue', [
        ('old_k', "…又死了？"),
        ('rin', "剛才又倒了一次。"),
        ('old_k', "水燒好了，吃完飯再出去喔。"),
    ])
    lines_scene('ch1_t_oldk_d4', 'dialogue', [
        ('old_k', "這個月第幾次了？"),
        ('rin', "別再替我數了。"),
        ('old_k', "你不肯數，我就替你記著喔。"),
    ])

    # 屋頂：鷺在等。到達時氣泡，差事是玩家主動的人物對話（說完旗標 ch1_heard_brief，前門才開）。
    lines_scene('ch1_b_roof', 'bubbles', [
        ('egret', "小鬼，你遲到三分鐘了。"),
        ('rin', "老 K 在吃飯。"),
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
        ('egret', "晴岸那邊是曬得到太陽的住宅區欸，你想在那裡買房子？"),
        ('rin', "離買得起還早。"),
        ('egret', "你想給誰住？"),
        ('rin', "給家裡那個人住。"),
        ('egret', "你想讓老頭子住在那裡喔？"),
        ('rin', "別跟老 K 說。"),
        ('egret', "好啦，我嘴巴縫起來。到時候記得帶他去。"),
    ])

    # 出門「帶傘了嗎」（ST-68，CUTSCENE_PLAN.md CH1-1）：全作的情感核心第一次由老 K 當面問。
    # 原本是凜走上街時的兩句轉述氣泡；同一個街口觸發點（凜第一次踏上街就播，只播一次），演的是剛才在店門口那一刻。
    # 傘桶、門與雨聲是過場線要補的舞台需求（CH01_STAGING_REQUESTS.md）。
    st = 'ch1_pawnshop_front'
    y = FLOOR[st]
    # 走位照 CH01_STAGING_REQUESTS.md（NE-500，shop_staging.umbrella_at_the_door）。
    import shop_staging
    animated('ch1_b_street_in', shop_staging.umbrella_at_the_door(say, wait, fade), budget=20.0)
    # 市集口的兩個人（ST-59）：走過時聽見他們聊收帳通知；可以上前說話，回訪、凜死過、打通路障後各有一句新的（一句話用疊在地圖上的對話框）。
    lines_scene('ch1_b_street_chatter', 'bubbles', [
        ('dock_worker', "市集那頭被收帳的封了，菜車只好繞去碼頭。"),
        ('flyer', "十四號店面又被貼單了，這個月是第三張。"),
        ('dock_worker', "貼單的那幾個還守在路口，你別往那邊走。"),
    ])
    lines_scene('ch1_t_street_flyer', 'dialogue', [
        ('flyer', "回音派週日傍晚在港口廣場講，要不要拿一張傳單？"),
        ('rin', "他們說醒來的人只是回音，你自己信嗎？"),
        ('flyer', "背面那句是我兒子寫的。他爸復原過兩次，他覺得爸爸還是同一個人。"),
        ('flyer', "我只負責發，發完一疊能換一碗熱湯。湯是真的。"),
    ])
    overlay_line('ch1_t_street_flyer_revisit', 'flyer', "傳單拿了就好。雨這麼大，你別站在這裡陪我淋。")
    overlay_line('ch1_t_street_flyer_died', 'flyer', "你臉色好白，剛從復原那邊回來吧？先到簷下站一下。")
    overlay_line('ch1_t_street_flyer_open', 'flyer', "路口那幾個收帳的倒了？十四號店面今晚總算能關燈睡覺。")
    lines_scene('ch1_t_street_worker', 'dialogue', [
        ('dock_worker', "我在等市集解封。菜車過不去，今晚的工錢就沒了。"),
        ('rin', "收帳人封路要封多久？"),
        ('dock_worker', "收到錢就開啦。可是這條街的人都在等別人先付。"),
    ])
    overlay_line('ch1_t_street_worker_revisit', 'dock_worker', "你要去碼頭？倉庫那邊的燈今晚一直沒熄。")
    overlay_line('ch1_t_street_worker_died', 'dock_worker', "你身上一股消毒水味，剛醒過來吧？先喘口氣再走。")
    overlay_line('ch1_t_street_worker_open', 'dock_worker', "路口沒人守了，我去看菜車過不過得去。今晚的工錢還有救。")
    # 宵夜麵攤出口頂上的鐵皮棚，地圖線做的「野貓角落」（要從凳子堆旁的矮雨棚爬上去才看得到）。
    overlay_lines('ch1_t_stall_cat_bowl', [
        ('label', "鐵皮棚上擺著一只缺口的碗，碗底還剩一點麵湯。"),
        ('label', "旁邊的鐵皮用粉筆寫著：灰貓天亮會來一次，別趕牠，湯裡不要放蔥。"),
    ])
    lines_scene('ch1_g06_lamp', 'radio', [
        ('lamp', "耳機聽得到嗎？我是燈，今晚幫你看路。收帳人把市集封了，我們改走碼頭。"),
        ('rin', "我聽得到。"),
    ])
    lines_scene('ch1_g06_tip_slide', 'radio', [
        ('lamp', "往旁邊滑出去，剛滑的那一下子彈打不到你。"),
    ])
    lines_scene('ch1_g06_tip_blade', 'radio', [
        ('lamp', "靠太近就用刀，反正子彈用不完。先練習慣，之後總會換槍。"),
    ])
    lines_scene('ch1_g06_tip_collector', 'radio', [
        ('lamp', "前面穿黃衣服的是收帳人，他們替人追債，下手比保全重。"),
    ])
    lines_scene('ch1_g06_clear', 'radio', [
        ('lamp', "倉庫在碼頭最裡面，我會一直在耳機裡陪你。"),
    ])
    # 鎖場開始時凜的戰鬥短句（≤16 字、≤2 句）
    lines_scene('ch1_k_plaza', 'bubbles', [('rin', "廣場有人巡邏，小心。")], bark=True)
    lines_scene('ch1_k_blockade', 'bubbles', [('rin', "收帳人在前面搜查。")], bark=True)
    lines_scene('ch1_k_vault', 'bubbles', [('rin', "保險箱前面有人守著。")], bark=True)
    lines_scene('ch1_k_walkway', 'bubbles', [('rin', "上面的走道有人。")], bark=True)
    # 第一次撿到武器時播一次（玩法線的武器取得資料指到這些場景，NE-433）
    lines_scene('ch1_rifle_pickup', 'bubbles', [('rin', "守衛的步槍還上著膛，我帶走了。")], bark=True)

    # 倉庫：看門狗、水位謎、保險箱（都是廣播或氣泡）
    lines_scene('ch1_g07_dog', 'radio', [
        ('lamp', "看門狗睡在倉庫大廳最裡面。"),
        ('rin', "那隻機甲有多大？"),
    ])
    lines_scene('ch1_c11_watchdog', 'radio', [
        ('lamp', "這隻看門狗只有一個頭。我看過的紀錄裡，有一隻有三個頭。"),
        ('rin', "你都在看什麼紀錄？"),
    ])
    lines_scene('ch1_g10_pit', 'radio', [
        ('rin', "踩住坑底踏板，水會淹過我的頭。"),
        ('lamp', "對，踏板踩下去水就會漲滿。要開門的話，你得先死一次。"),
    ])
    lines_scene('ch1_g10_pit2', 'radio', [
        ('rin', "閘門會一直開著？"),
        ('lamp', "會一直開著。你死了以後閘門跟水位都不會變，醒來就能走浮橋過去。"),
    ])
    lines_scene('ch1_g10_cross', 'radio', [
        ('rin', "還真方便。"),
        ('lamp', "方便是方便，你得醒得過來才算。"),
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
        actor('rin', 'rin', 316, sit_y(st, 'rin', 196), 1, scale=actor_scale(st, 'rin'), pose='sit', speaker='rin', seat_sag=0.58,
              pose_reason='復原後坐在檢查台邊緣醒來。', pose_support='診間檢查台座面：舞台 x=316、y=196；腳底由 sit_y 量測。'),
        fx('flash', 0.6),
        wait(1.2),
        say('rin', "幹，嘴裡全是金屬味。"),
        wait(0.8),
        say('lamp', "歡迎回來。你死了十一分鐘。", ja="おかえり。十一分、死んでたよ。", en="Welcome back. You were dead for eleven minutes."),
        say('rin', "誰把我弄到這的？"),
        say('lamp', "一個灰衣人開貨車送你來，沒收錢就走了。"),
        wait(0.8),
        say('rin', "這間診所我沒登記過。"),
        say('lamp', "這裡用天穹的技術復原身體，第一次來要先建檔。"),
        say('lamp', "建檔後就登記電話亭，下次會在備份的亭子醒來。"),
        say('rin', "你的聲音跟電話亭很像。", ja="電話ボックスの声、お前に似てるな。", en="You sound like the phone booth."),
        say('lamp', "港區少年的聲音，長得都差不多吧。"),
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
    lines_scene('ch1_d_back_a', 'radio', [('lamp', "歡迎回來。復原費已經扣掉了。")])
    lines_scene('ch1_d_back_b', 'radio', [('lamp', "再來一次，沒關係。")])
    lines_scene('ch1_d_back_c', 'radio', [('lamp', "…歡迎回來。")])
    DEATH_SCENES.append({"scene": "ch1_c09_wake", "unless_flag": "ch1_first_death_done", "free": True, "register_checkpoint": True})
    RESPAWN.append({"scene": "ch1_d_back_a", "min_deaths": 1, "max_deaths": 3, "repeat": True})
    RESPAWN.append({"scene": "ch1_d_back_b", "min_deaths": 4, "max_deaths": 9, "repeat": True})
    RESPAWN.append({"scene": "ch1_d_back_c", "min_deaths": 10, "repeat": True})

    # 復原館與麵攤（可走動的場景，不是過場）：進門一句氣泡，人物對話由玩家主動；說完才開出口（旗標有人讀）。
    lines_scene('ch1_b_lounge', 'bubbles', [('ali', "先坐下喝湯吧，湯還熱著。")])
    lines_scene('ch1_t_ali_1', 'dialogue', [
        ('ali', "剛從電話亭醒來嗎？"),
        ('rin', "我剛從電話亭醒來。"),
        ('ali', "你還能自己走進來，運氣真好。復原餐是補身的熱湯，要吃餐還是喝酒？"),
        ('rin', "湯和酒我都要。"),
        ('ali', "您貴姓？"),
        ('rin', "我叫凜。"),
        ('ali', "我叫阿梨，名字取的是梨子的梨。別跟人分梨吃，老人說這樣會分開。"),
        ('rin', "我記住了。"),
    ], flags=['ch1_met_ali'])
    lines_scene('ch1_t_ali_2', 'dialogue', [
        ('rin', "這湯怎麼是甜的？"),
        ('ali', "放了一顆梨。"),
        ('ali', "我下班了。這個不是工作。"),
        ('rin', "這份要多少錢？"),
        ('ali', "放著吧。"),
    ])
    lines_scene('ch1_b_stall', 'bubbles', [('ali', "先吃一碗熱麵吧。")])
    lines_scene('ch1_t_ali_4', 'dialogue', [('ali', "吃完再走。"), ('rin', "我記住了。"), ('ali', "天快亮了。")])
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

    # 過場 3／3：回家（章末，≤60 秒）：水燒乾了、空眼神（老 K 在爐子前，凜從門口走進來）
    st = 'ch1_pawnshop_kitchen'
    y = FLOOR[st]
    animated('ch1_c14_home', [
        # 廚房與店面是同一棟房子，演員縮放和店面一致（凜約 197、老 K 約 207 像素）；鏡頭 0.86，
        # 黑邊開著時兩個人的頭和腳都在黑邊與對話框之間（ST-10）。再拉遠會拍到立繪外面。
        stage(st, 320, 200, 0.86, 1.4),
        actor('rin', 'rin', 575, y, -1, scale=actor_scale(st, 'rin')),
        actor('k', 'old_k', 120, y, -1, scale=actor_scale(st, 'old_k'), speaker='old_k'),
        move('rin', 330, y, 2.6, True, 'walk'),
        say('rin', "老 K，壺裡沒水了。"),
        face('k', 1),
        say('old_k', "你已經回來了啊。"),
        say('old_k', "水燒乾了喔。"),
        wait(0.5),
        say('rin', "水已經燒乾了。"),
        say('old_k', "我這記性越來越差了喔。"),
        say('old_k', "我去裝個水。"),
        move('k', 500, y, 2.8, True, 'walk'),
        sfx('switch', -10),
        wait(1.4),
        face('k', -1),
        move('k', 190, y, 2.8, True, 'walk'),
        cam(292, 190, 0.88, 1.6),  # 往爐子推近一點；再近老 K 的頭會被切，再往左會拍到立繪外面
        wait(3.0),
        say('old_k', "…你什麼時候回來的？"),
        say('rin', "我剛剛才回來。"),
        say('old_k', "水燒好了喔，來喝一杯。"),
        wait(1.4),
        fade(1.0, 1.4),
    ], budget=70.0)  # CUTSCENE_PLAN.md CH1-3「水燒乾了」上限 80 秒；NE-500 加了地下室門與本子的結尾後預估約 63 秒，第一章過場總佔比仍在 8% 內


def build_production_source():
    """Return complete authored source; this does not change loaded game data."""
    return build_source()


def _retained_document(source):
    build()
    # ST-16's P06 owns the upstream exit.  Do not replay the old trial-gun intro
    # after that exit or fabricate a completed prologue in this chapter source.
    superseded = set(source.segments) | {"ch1_c01_open", "ch1_t_ali_2", "ch1_t_ali_3"}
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
