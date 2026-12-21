"""CH6-1 念名單的聲音（ST-72；設計 CUTSCENE_PLAN CH6-1）：第六章開場，港區廣場的喇叭下，約 40 秒。

廣場喇叭在念還在等回覆的名字，凜認出那是第二章收音機裡那個平平的聲音（同樣三個名字）；燈在通訊裡說老 K 今天在店裡睡著，他看著；
接著是原本的兩句（蘇請她到橋頭等白燈、凜問貨梯）和選項。
這是選項場景：選項前只能有舞台、演員、手上拿的東西和台詞（data/story_contracts/ch6.json），所以換鏡頭用重新載入舞台的切鏡，沒有走位和推鏡。

復原隊伍從章初就在廣場上（CH06_SECOND_HALF.md 預設 3；沿用居民的外觀）：從左邊亮著的復原申請亭往喇叭桿排，凜在隊尾之後。
舞台就是關卡 H14（NE-568）：背景是從那一區照下來的牆、天空和地面（data/cutscene/stage_plates.json，不含人、雨和擺設），
擺設照關卡地圖的位置放大 SCALE 倍放上去，過場結束回到關卡是同一個地方。關卡的擺設搬了，這裡重新產生就跟著搬。
"""
from __future__ import annotations

import json
from math import pi

from build_ch1_story import actor, stage, wait
from ch2_stages import ROOT, Stage, prop_layer, prop_size

STAGE_ID = "ch6_plaza_speaker"
FLOOR = 296          # 廣場地面（關卡的走道線）
SCALE = 2.0          # 演員縮放，也是關卡像素 → 舞台的倍率
POLE_X = 400         # 擴音喇叭桿的中心；關卡的座標以這根桿子對齊
POLE = "harbor_plaza__loudspeaker_pole"
LEVEL_ID = "ch6_harbor_plaza"
TILE = 16
RIN_X = 350          # 站在喇叭桿左邊、面向它
# 復原隊伍：五個人面向左邊的申請亭，間距約三分之一個身高；看得到的那幾個人每個鏡頭都在同一個位置。
# 圖層組只有四組，凜用最前面一組，相鄰的人用不同組。phase 讓每個人的呼吸和小動作不同拍。
UMBRELLA = "watcher_black_umbrella"   # 道具 id 是 prop_handling.json 登記的種類（撐開的傘、摺起來的衣物）
COAT = "chen_raincoat"
UMBRELLA_GRIP = [177.0, 226.0]
UMBRELLA_SCALE = 0.235                # 傘面寬 0.73H
UMBRELLA_HAND = [-24.0, -88.0]        # 傘柄舉在臉前面一點、下巴高：傘緣在頭頂上，手不擋臉
COAT_GRIP = [41.0, 34.0]
COAT_SCALE = 0.28
COAT_HAND = [10.0, -64.0]             # 抱在胸腹前，另一隻手在底下托著
COAT_FAR_HAND = [3.0, -62.0]
PALM = [75.5, 40.0]
KNEES = dict(front=[-13.0, -33.0], back=[-16.0, -34.0])     # 蹲著的人兩隻手擱在自己膝上，不碰到前面的人
QUEUE = (
    dict(ident="queue_worker", kind="night_worker", x=82, loop="yawn", phase=1.0),        # 下工直接來排，輪到申請亭前了
    dict(ident="queue_hawker", kind="ch2_hawker", x=123, facing=1, phase=5.6),   # 回頭陪後面蹲著的人說話
    dict(ident="queue_nurse", kind="nurse", x=171, pose="squat", phase=2.9, hands=KNEES,
         pose_reason="值完夜班來排，隊伍半天沒動，蹲下來歇腳。", pose_support="兩腳踩在廣場地磚上，後面的人把傘撐在她頭上。"),
    dict(ident="queue_umbrella", kind="resident", x=205, phase=4.2, holds=(UMBRELLA, UMBRELLA_GRIP, UMBRELLA_HAND)),
    # 隊尾：聽見開始念名字，轉過來看喇叭；手上抱著要給裡面那個人換的外套。
    # 外觀不能用當過有名字或有台詞角色的人（玩家會認成同一個人）
    dict(ident="queue_last", kind="harbor_lamplighter_demo", x=250, facing=1, phase=3.5, holds=(COAT, COAT_GRIP, COAT_HAND),
         hands=dict(back=COAT_FAR_HAND)),
)
PAUSES = (2.0, 1.4, 1.2, 1.0)  # 開頭只有雨聲的廣場、念完名字、認出聲音、燈說完


def _set() -> list[dict]:
    """關卡的背景照片和擺設，換成舞台座標（人和喇叭桿的距離跟關卡一樣）。"""
    plate = json.loads((ROOT / "data/cutscene/stage_plates.json").read_text(encoding="utf-8"))["plates"][LEVEL_ID]
    props = json.loads((ROOT / f"data/levels/{LEVEL_ID}_map.json").read_text(encoding="utf-8"))["props"]
    left, _, width, _ = plate["rect"]
    at = {prop["id"]: prop["x"] * TILE + prop.get("dx", 0) for prop in props}
    pole = at[POLE] + prop_size("harbor_plaza", POLE)[0] / 2
    layers = [{"kind": "sprite", "path": plate["path"], "pos": [round(POLE_X + (left - pole) * SCALE, 1), -36.0],
               "scale": 0.5, "filter": "linear", "source_width": 1536}]
    for prop in props:
        scene = prop["id"].split("__")[0]
        if left < at[prop["id"]] + prop_size(scene, prop["id"])[0] and at[prop["id"]] < left + width:
            layers.append({**prop_layer(scene, prop["id"], POLE_X + (at[prop["id"]] - pole) * SCALE, FLOOR, SCALE, glow=True),
                           "support": "立在廣場地面上，和關卡同一個位置"})
    return layers


STAGE = Stage(
    STAGE_ID, floor=FLOOR, scale=SCALE, shot=(321, 238, 0.85),
    layers=({"kind": "gradient", "top": "#04041a", "bottom": "#000000", "parallax": 0.0},
            *_set(),
            {"kind": "sprite", "id": UMBRELLA, "path": "res://art/environment/scene_props/ch2_medic_transport/ch2_medic_transport__broken_umbrella.png",
             "source_width": 364, "pos": [144, 155], "scale": UMBRELLA_SCALE, "filter": "linear", "visible": False,
             "depth": "front", "support": "排隊的人撐在手上"},
            {"kind": "sprite", "id": COAT, "path": "res://art/environment/scene_props/guest_book_contacts/chen_soup_props.png",
             "source_width": 128, "region": [0, 0, 82, 48], "pos": [249, 222], "scale": COAT_SCALE, "filter": "linear", "visible": False,
             "depth": "front", "support": "隊尾的人抱在胸前"},
            {"kind": "rain", "depth": "front", "opacity": 0.38, "rain": 0.95, "wind": 0.3, "floor": FLOOR}))

SHOT_WIDE = dict(x=321, y=238, zoom=0.85)                     # 夜裡下雨的廣場：從申請亭、整條隊伍到喇叭，凜很小，站在喇叭桿前；左右剛好到背景照片的邊
SHOT_SPEAKER = dict(x=400, y=108, zoom=2.8, feet=120)          # 雨裡的四個號角喇叭，左邊路燈的光掃到喇叭口；凜在畫面下方外面
# 凜的中景：對話框在下方時胸口以上要在框的上緣之上（TextBoxPlacement），所以鏡頭中心不低於 地面 − 49/zoom − 0.45 身高
SHOT_RIN = dict(x=372, y=228, zoom=2.2, feet=235)              # 凜在聽，喇叭桿在她旁邊


def _person(index: int, person: dict) -> list[dict]:
    spec = {key: value for key, value in person.items() if key not in ("ident", "kind", "x", "phase", "holds", "hands", "facing")}
    who = person["ident"]
    steps = [{**actor(who, person["kind"], person["x"], FLOOR, facing=person.get("facing", -1), scale=SCALE, **spec),
              "phase": person["phase"], "layer": index % 3}]
    if "holds" in person:
        prop, grip, hand = person["holds"]
        reach = dict(do="reach", id=who, hand="front", contact=PALM, time=0.0, wait=True)
        steps += [{**reach, "space": "prop", "prop": prop, "to": grip, "angle": pi / 2},
                  dict(do="prop_hold", id=prop, actor=who, hand="front", point=grip, follow_rotation=False),
                  {**reach, "space": "actor", "to": hand, "angle": pi / 2}]
    for hand, at in person.get("hands", {}).items():
        steps.append(dict(do="reach", id=who, hand=hand, space="actor", to=at, time=0.0, wait=True))
    return steps


def _shot(shot: dict, fade: float) -> list[dict]:
    left = shot["x"] - 320 / shot["zoom"] - 20      # 畫面左緣再外面一點：看不到的人不登場
    seen = [person for person in QUEUE if person["x"] > left] if shot is not SHOT_SPEAKER else []
    held = {person["holds"][0]: {"visible": True} for person in seen if "holds" in person}
    scene = stage(STAGE_ID, shot["x"], shot["y"], zoom=shot["zoom"], fade_in=fade, feet=shot.get("feet", FLOOR))
    if held:
        scene["props"] = held
    # 凜先登場：排隊的人要先把手擺好（好幾格），她排在後面的話切鏡時會慢半拍才出現
    return ([scene, {**actor("rin", "rin", RIN_X, FLOOR, facing=1, scale=SCALE), "hands_still": True, "layer": 3}]
            + [step for index, person in enumerate(QUEUE) if person in seen for step in _person(index, person)])


def offer_steps(say, names: tuple, recognise: tuple, lamp: tuple, offer: tuple) -> tuple:
    """names：喇叭念名單的兩句；recognise：凜認出聲音；lamp：燈說老 K；offer：原本的蘇、凜兩句。每句是 (說話的人, 台詞)。
    停頓（雨聲裡先只有廣場、念完名字、認出聲音之後）登記在 data/story_contracts/ch6.json 這一場的 waits，位置和秒數要一致。"""
    return tuple(
        _shot(SHOT_WIDE, 1.6) + [wait(PAUSES[0]), say(*names[0])]
        + _shot(SHOT_SPEAKER, 0.4) + [say(*names[1]), wait(PAUSES[1])]
        + _shot(SHOT_RIN, 0.4) + [say(*recognise), wait(PAUSES[2]), say(*lamp), wait(PAUSES[3])]
        + _shot(SHOT_SPEAKER, 0.4) + [say(*offer[0])]
        + _shot(SHOT_RIN, 0.4) + [say(*offer[1])])
