"""第二章的正式過場舞台（ST-19）：帳房、市集電話亭、代收處。

每個舞台是一張既有的場景立繪（1536×864 縮 0.5，鋪滿舞台 -64..704 × -36..396），需要時再疊上關卡裡同一件場景擺設的貼圖。
擺設的大小讀自它的 PropData（data/environment/scene_props/<場景>/<id>.tres），乘上這個舞台的演員縮放，和關卡裡的比例一致。
舞台檔由 build_ch2_story.py 寫到 data/cutscene/stages/<id>.json；劇本只用 frame() 把演員與鏡頭接到段落前面。
量測都在舞台座標（立繪預覽 768×432 的座標減 (64, 36)）。
"""
from __future__ import annotations

import json
from dataclasses import replace

import rent_window_staging
import ledger_dispute_staging
import yong_cabinet
from ledger_dispute_staging import DESK_TOP as LEDGER_DESK_TOP
import medic_transport_staging
import booth_return_staging
import collection_receipt_staging
import market_pass_staging
import roof_watcher_staging
import roof_tea_staging
import morning_stages
from level_set import LevelSet
from build_ch1_story import contact_shadow, actor as stage_actor
from stage_model import PROP_ART, ROOT, STAGE_DATA, Cast, Stage, _res_path, background, floor_extension, png_width, prop_layer, prop_size, standing_shot  # noqa: F401  其他章的舞台檔也從這裡取

# --- 帳房（S13）：art/environment/scenes/yong_hideout.webp ---------------------------------------------
# 辦公桌是地圖那張大桌（BG-150，tools/assets/build_matched_scenes.py 畫進立繪）：正面 x 218～380、桌面 y≈237、桌腳落地 y≈284（高 47）；木地板前緣 y≈311，演員站在 296。
# 縮放 1.9：58 × 1.9 ≈ 110，桌高 47 是身高的 0.43（比例表 table 0.41～0.45）。
LEDGER = Stage(
    "ch2_ledger_office", floor=296, scale=1.9, shot=(320, 200, 1.2),
    layers=({"kind": "gradient", "top": "#120808", "bottom": "#2a1410", "parallax": 0.0},
            background("yong_hideout"),
            {"kind": "glow", "pos": [310, 160], "radius": 150, "color": "#ffd08a", "intensity": 0.6, "additive": True, "alpha": 0.3,
             "pulse": 0.05, "pulse_depth": 0.2},
            # 木地板前緣以下是一大塊淺色水泥，比人還亮；壓成和下面黑邊一樣暗，地板線就是畫面的底
            {"kind": "poly", "id": "ledger_pit", "points": [[-64, 320.5], [704, 320.5], [704, 520], [-64, 520]], "color": "#050303"}),
    furniture=({"id": "ledger_desk", "kind": "table", "rect": [218, LEDGER_DESK_TOP, 162, 47]},))

LEDGER_DISPUTE = replace(LEDGER, ident="ch2_ledger_dispute", shot=standing_shot(LEDGER.floor, 318, 1.08),
                         layers=LEDGER.layers[:2] + yong_cabinet.lamp_layers() + LEDGER.layers[2:] + yong_cabinet.layers(LEDGER.floor, LEDGER.scale, moved=False) + ledger_dispute_staging.layers())

# S11：在原帳房立繪的高臺上沿用正式關卡的小薇座椅與黃傘。
_XIAOWEI_PLATFORM = 223.0
_XIAOWEI_FOOTREST = 219.4
_XIAOWEI_CHAIR_X = 451.0
_XIAOWEI_CHAIR = prop_layer("yong_hideout", "yong_hideout__xiaowei_chair_umbrella",
                            _XIAOWEI_CHAIR_X, _XIAOWEI_PLATFORM, LEDGER.scale, canvas=128)
_XIAOWEI_CHAIR["support_rect"] = [411, _XIAOWEI_PLATFORM, 103, 4]
_XIAOWEI_CHAIR_SCALE = _XIAOWEI_CHAIR["scale"]
_XIAOWEI_SEAT_Y = _XIAOWEI_CHAIR["pos"][1] + 63.5 * _XIAOWEI_CHAIR_SCALE
_XIAOWEI_SEAT_X = (_XIAOWEI_CHAIR_X + 40.0 * _XIAOWEI_CHAIR_SCALE,
                   _XIAOWEI_CHAIR_X + 99.0 * _XIAOWEI_CHAIR_SCALE)
LEDGER_XIAOWEI = replace(
    LEDGER, ident="ch2_ledger_xiaowei", shot=(350, 252, 1.13), floors=(_XIAOWEI_PLATFORM,_XIAOWEI_FOOTREST),
    furniture=LEDGER.furniture + (
        dict(id="xiaowei_safety_seat", kind="seat", plane="actor", support="platform",
             rect=[_XIAOWEI_SEAT_X[0], _XIAOWEI_SEAT_Y, _XIAOWEI_SEAT_X[1] - _XIAOWEI_SEAT_X[0],
                   _XIAOWEI_PLATFORM - _XIAOWEI_SEAT_Y]),),
    layers=LEDGER.layers + yong_cabinet.layers(LEDGER.floor, LEDGER.scale, moved=True) + (
        _XIAOWEI_CHAIR,
        dict(kind="rect", rect=[456, _XIAOWEI_FOOTREST,22, 1.3], color="#806052"),
        dict(kind="rect", rect=[456.8, _XIAOWEI_FOOTREST+1.3, 20, 1.7], color="#503c35"),
        dict(kind="rect", rect=[458.4, _XIAOWEI_FOOTREST+2.6, 1.7, 1.0], color="#443430"),
        dict(kind="rect", rect=[473.0, _XIAOWEI_FOOTREST+2.6, 1.7, 1.0], color="#443430"),
        # 玻璃沿原門框構圖。低亮度反射留出臉部與黃傘的輪廓。
        dict(kind="rect", rect=[411, 115, 103, 108], color="#4b5c67", alpha=0.14, depth="front", traces="立繪裡高臺小房間的玻璃（淡淡的玻璃色）"),
        dict(kind="rect", rect=[411, 115, 1.4, 108], color="#6b5150", alpha=0.72, depth="front", traces="立繪裡玻璃門框的左框"),
        dict(kind="rect", rect=[512, 115, 2, 108], color="#392a2b", alpha=0.75, depth="front", traces="立繪裡玻璃門框的右框"),
        dict(kind="rect", rect=[411, 221.6, 103, 1.4], color="#5a413e", alpha=0.75, depth="front", traces="立繪裡玻璃門框的底框"),
        dict(kind="poly", points=[[413, 120],[470, 120],[421, 177],[413, 177]], color="#fff2d3", alpha=0.12, depth="front", traces="玻璃左上的反光"),
        dict(kind="poly", points=[[503, 123],[509, 123],[476, 162],[470, 162]], color="#fff2e0", alpha=0.12, depth="front", traces="玻璃右上的反光"),
    ))


def ledger_xiaowei_actor() -> dict:
    seated = stage_actor("xiaowei", "xiaowei", 483, _XIAOWEI_FOOTREST, facing=-1, scale=LEDGER_XIAOWEI.scale,
                         speaker="xiaowei", pose="sit", loop="glance", weapon="",
                         pose_reason="坐在高臺的安全座位，問父親傘要放在何處。",
                         pose_support=f"椅面 x={_XIAOWEI_SEAT_X[0]:.1f}～{_XIAOWEI_SEAT_X[1]:.1f}、y={_XIAOWEI_SEAT_Y:.1f}；"
                                      f"雙腳落在椅前腳踏 y={_XIAOWEI_FOOTREST:.1f}。")
    seated["seat_sag"] = 0.477  # NE-530：臀部落在安全座位座面上（seat_contact_scan --solve 量測）
    return seated


# 主箱、主機與維修側箱安在高臺下的同一組牆架。主箱沿用戰鬥外觀的青燈和橫把手。
LEDGER_CONTROLS = replace(
    LEDGER_XIAOWEI, ident="ch2_ledger_controls", shot=(386, 253, 1.15),
    layers=LEDGER_XIAOWEI.layers + (
        dict(kind="poly", points=[[432, 281], [521, 281], [535, 289], [514, 294], [436, 294], [426, 290]],
             color="#160f12", alpha=0.58),
        dict(kind="poly", points=[[432, 239], [446, 231], [506, 231], [520, 239], [508, 246], [432, 246]],
             color="#534648"),
        dict(kind="poly", points=[[432, 239], [505, 239], [520, 232], [520, 282], [505, 290], [432, 290]],
             color="#2e2428"),
        dict(kind="poly", points=[[505, 239], [520, 232], [520, 282], [505, 290]], color="#211b21"),
        dict(kind="rect", rect=[433, 286, 71, 3], color="#5a4545"),
        dict(kind="rect", rect=[438, 242, 29, 39], color="#655e62"),
        dict(kind="rect", rect=[439.3, 243.3, 26.4, 36.4], color="#2f2b32"),
        dict(kind="rect", rect=[443, 259, 16, 3.5], color="#838388"),
        dict(kind="rect", rect=[448.5, 246, 5, 5], color="#9ae5f0"),
        dict(kind="rect", rect=[481, 248, 23, 26], color="#1d2029"),
        dict(kind="rect", rect=[483, 250, 19, 21], color="#3b4449"),
        dict(kind="rect", rect=[486, 252, 14, 8], color="#8fced1"),
        dict(kind="rect", rect=[489, 264, 9, 1.6], color="#a1a2a0"),
        dict(kind="rect", rect=[510, 208, 26, 62], color="#31252a"),
        dict(kind="rect", rect=[508, 260, 29, 3.5], color="#574345"),
        medic_transport_staging.sprite("pause_box", "medic_side_box", medic_transport_staging.BOX_POS,
                                      medic_transport_staging.BOX_SCALE),
        dict(kind="poly", points=[[512, 211], [533, 209], [537, 214], [537, 250], [512, 252]], color="#363039"),
        dict(kind="poly", points=[[514, 213], [531, 211], [535, 215], [535, 247], [514, 249]], color="#565059"),
        dict(kind="rect", rect=[518, 219, 12, 1.5], color="#ddae69"),
        dict(kind="rect", rect=[518, 221.5, 12, 1.5], color="#ddae69"),
        dict(kind="rect", rect=[515, 244, 2, 2], color="#93818a"),
        dict(kind="rect", rect=[532, 243, 2, 2], color="#93818a"),
    ))


# --- 市集電話亭（S14；NE-575 改演在關卡）：市場入口那座 B3 電話亭，亭子右邊是候位長椅 -----------------
# 長椅左緣對齊 x=205，走位照 booth_return_staging 原本的座標。
BOOTH_FLOOR = booth_return_staging.FLOOR
_BOOTH_LEVEL = LevelSet("ch2_market_booth", floor=BOOTH_FLOOR, scale=booth_return_staging.SCALE,
                        anchor="night_harbor__harbor_bench_wet", anchor_x=205,
                        drawn_by_level=({"id": "anchor_phone_booth__phone_booth", "x": 92, "ground": False, "y": 35},))   # 存檔電話亭由關卡自己畫
BOOTH = Stage(
    "ch2_phone_booth", floor=BOOTH_FLOOR, scale=booth_return_staging.SCALE, shot=(300, 214, 1.36),
    layers=({"kind": "gradient", "top": "#0a1220", "bottom": "#0c1218", "parallax": 0.0},
            *_BOOTH_LEVEL.layers(BOOTH_FLOOR - (36 * 16 - _BOOTH_LEVEL.plate["rect"][1]) * booth_return_staging.SCALE),
            {"kind": "rain", "depth": "front", "opacity": 0.3})
           + booth_return_staging.layers(),
    furniture=(booth_return_staging.SEAT,))

# --- 代收處（S06）：art/environment/scenes/market_day_rain.webp，疊上關卡裡同一張收款桌 ---------------------
# 市集三個舞台和關卡同一個白天雨天的市集（BG-115）：灰色騎樓、紅白與綠白條紋的雨棚、中間一扇關著的鐵捲門留白。
# 量自立繪：騎樓人行道 y≈294～309，前面是馬路；演員站在路面 330，利息站在收款桌後一點（322），桌子畫在他前面。
# 白天雨景：底色接立繪最下面一列的濕路面；立繪壓暗一階，白頭髮才分得出來（NE-251）；雨絲用深一點的藍灰，淺色的天光裡才看得到。
MARKET_SKY = {"kind": "gradient", "top": "#7f848a", "bottom": "#7f848a", "parallax": 0.0}
MARKET_TONE = "#c9ccd0"
# 白天的雨是比牆亮的細線（天光從後面打）；暗灰色在灰牆前看不見（BG-115 複審）
MARKET_RAIN = {"kind": "rain", "depth": "front", "opacity": 0.45, "color": "#b9c4cc", "rain": 0.55}
# 街景（market_day_rain_set，tools/assets/build_market_day_details.py）的三片帆布棚：棚下不落雨，沿前緣滴水（BG-115 複審）。
# 原畫座標 (x0, x1, 棚頂 y)，舞台上是 -64 + 0.5x、-36 + 0.5y。
MARKET_AWNINGS = ((0, 425, 445), (943, 1225, 455), (1235, 1536, 455))
MARKET_STREET_RAIN = {**MARKET_RAIN, "shelters": [
    {"x": [-64 + 0.5 * x0, -64 + 0.5 * x1], "top": -36 + 0.5 * top, "drip": "edge"} for x0, x1, top in MARKET_AWNINGS]}
COLLECTION_FLOOR = 330
COLLECTION_BEHIND = 322
COLLECTION_PAVEMENT = 300   # 騎樓人行道，鐵捲門下緣
COLLECTION_CLERK_X = 430
_COLLECTION_DESK = prop_layer("neon_market", "neon_market__debt_desk", 380, COLLECTION_FLOOR, 2.0, front=True)
_COLLECTION_RECEIPT_LAYERS, COLLECTION_RECEIPT_STAMP = collection_receipt_staging.scene(
    _COLLECTION_DESK, COLLECTION_CLERK_X, COLLECTION_BEHIND)
# 阿梨的油紙傘（劇本 S06「油紙傘放在自己腳邊」）：和復原館吧台邊是同一把、一樣大，靠在她身後的鐵捲門上。
_LOUNGE = json.loads((STAGE_DATA / "ch1_revival_lounge.json").read_text(encoding="utf-8"))
_ALI_UMBRELLA = {**next(layer for layer in _LOUNGE["layers"] if layer.get("id") == "ali_lounge_paper_umbrella"),
                 "id": "ali_paper_umbrella", "pos": [276, 300], "angle": 0.1, "support": "傘柄著地，靠在鐵捲門上"}
COLLECTION = Stage(
    "ch2_collection_desk", floor=COLLECTION_FLOOR, scale=2.0, shot=(330, 226, 1.2),
    floors=(COLLECTION_BEHIND, COLLECTION_PAVEMENT),
    layers=(MARKET_SKY, background("market_day_rain_set", modulate=MARKET_TONE),
            contact_shadow(None, 279.5, COLLECTION_PAVEMENT, 9.0, 1.4, "#0a0c0ea0", True), _ALI_UMBRELLA, _COLLECTION_DESK)
    + _COLLECTION_RECEIPT_LAYERS + (MARKET_STREET_RAIN,))



def derived(ident: str, base: str, extra: tuple[dict, ...], scale: float, shot: tuple[float, float, float]) -> Stage:
    """沿用既有舞台（立繪、家具、地面線）再加幾件擺設；原舞台檔不動，加的東西畫在原本的圖層之後。"""
    data = json.loads((STAGE_DATA / f"{base}.json").read_text(encoding="utf-8"))
    return Stage(ident, floor=data["floor"], scale=scale, shot=shot, layers=tuple(data["layers"]) + extra,
                 furniture=tuple(data.get("furniture", ())), floors=tuple(data.get("floors", ())))


RENT_WINDOW = Stage(
    "ch2_rent_window", floor=rent_window_staging.FLOOR, scale=rent_window_staging.ACTOR_SCALE,
    shot=(345, 251, 1.0),
    # BG-115：窗口和市集畫在同一張白天的雨景裡；凜和窗口都在二樓的雨遮下，雨下在雨遮外的街上。
    layers=(MARKET_SKY,) + rent_window_staging.layers()
    + ({**MARKET_RAIN, "shelters": list(rent_window_staging.RAIN_SHELTERS)},),
    furniture=rent_window_staging.furniture())

# S13（NE-507、NE-508）：帳房換成這一場的佈景——裝卸機、通風窗、鐵柵門、擔架與防水油布；吊燈的暖光有名字，斷電時才關得掉。
MEDIC_LEDGER = Stage(
    "ch2_medic_transport", floor=296, scale=1.9, shot=(370,256,1.1),
    layers=LEDGER.layers[:2] + ({**LEDGER.layers[2], "id": "lamp_glow"},) + LEDGER.layers[3:] + medic_transport_staging.layers(),
    furniture=LEDGER.furniture + (medic_transport_staging.CHAIR_SEAT,), light_states=tuple(medic_transport_staging.LIGHT_STATES.items()))

# S05 查核證在市集的路面上出示；背後中間那扇鐵捲門是留白，兩人說話時站在它前面。
MARKET_PASS = Stage(
    "ch2_market_pass", floor=market_pass_staging.FLOOR, scale=market_pass_staging.ACTOR_SCALE, shot=(337, 243, 1.14),
    layers=(MARKET_SKY, background("market_day_rain_set", modulate=MARKET_TONE), market_pass_staging.layer(), MARKET_STREET_RAIN))

# S22 沿用同一屋頂景色，換成遠樓的落腳高度。
ROOF_WATCHER = replace(derived(
    roof_watcher_staging.STAGE, "ch1_rooftop", roof_watcher_staging.layers(),
    scale=roof_watcher_staging.SCALE, shot=roof_watcher_staging.SHOT), floor=roof_watcher_staging.FLOOR)

ROOF_TEA = replace(derived(roof_tea_staging.STAGE, "ch1_rooftop", roof_tea_staging.layers(), scale=2.2, shot=(320, 200, 1.0)),
                   furniture=roof_tea_staging.furniture())
# 桌上那把大傘擋雨，傘緣滴水（BG-112）。
ROOF_TEA = replace(ROOF_TEA, layers=tuple(
    {**layer, "shelters": [roof_tea_staging.UMBRELLA_SHELTER]} if layer["kind"] == "rain" else layer for layer in ROOF_TEA.layers))

# S03 早上的天台喝茶（BG-118）：同一張茶桌與站位，天換成陰雨的早上；S22 晚上那段留在夜景。
ROOF_TEA_MORNING = replace(ROOF_TEA, ident=roof_tea_staging.MORNING_STAGE, layers=morning_stages.layers(ROOF_TEA.layers, outdoor=True))

STAGES = (LEDGER, LEDGER_DISPUTE, LEDGER_XIAOWEI, LEDGER_CONTROLS, BOOTH, COLLECTION, RENT_WINDOW, MEDIC_LEDGER, MARKET_PASS, ROOF_WATCHER, ROOF_TEA,
          ROOF_TEA_MORNING)
