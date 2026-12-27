"""CH6-1 念名單的聲音（ST-72；設計 CUTSCENE_PLAN CH6-1）：第六章開場，港區廣場的喇叭下，約 40 秒。

廣場喇叭在念還在等回覆的名字，凜認出那是第二章收音機裡那個平平的聲音（同樣三個名字）；燈在通訊裡說她就是之前打聽帳本的人、他回了她，再說老K在店裡睡著；
接著是原本的兩句（蘇請她到橋頭等白燈、凜問貨梯）和選項。
這是選項場景：選項前只能有舞台、演員、手上拿的東西和台詞（data/story_contracts/ch6.json），所以換鏡頭用重新載入舞台的切鏡，沒有走位和推鏡。

復原隊伍從章初就在廣場上（CH06_SECOND_HALF.md 預設 3；沿用居民的外觀）：從左邊亮著的復原申請亭往喇叭桿排，凜在隊尾之後。
舞台就是關卡 H14（NE-568）：背景是從那一區照下來的牆、天空和地面（data/cutscene/stage_plates.json，不含人、雨和擺設），
擺設照關卡地圖的位置放大 SCALE 倍放上去，過場結束回到關卡是同一個地方。關卡的擺設搬了，這裡重新產生就跟著搬。
"""
from __future__ import annotations

from math import pi

from build_ch1_story import actor, stage, wait
from ch2_stages import Stage
from level_set import LevelSet

STAGE_ID = "ch6_plaza_speaker"
FLOOR = 296          # 廣場地面（關卡的走道線）
SCALE = 2.0          # 演員縮放，也是關卡像素 → 舞台的倍率
POLE_X = 400         # 擴音喇叭桿的中心；關卡的座標以這根桿子對齊
POLE = "harbor_plaza__loudspeaker_pole"
LEVEL_ID = "ch6_harbor_plaza"
RIN_X = 350          # 站在喇叭桿左邊、面向它
# 復原隊伍：五個人面向左邊的申請亭，間距約三分之一個身高，蹲著的人前後各留半個身高，膝蓋和背都不碰到別人；看得到的那幾個人每個鏡頭都在同一個位置。
# 圖層組只有四組，凜用最前面一組，相鄰的人用不同組。phase 讓每個人的呼吸和小動作不同拍。
UMBRELLA = "watcher_black_umbrella"   # 道具 id 是 prop_handling.json 登記的種類（撐開的傘、摺起來的衣物）
COAT = "chen_raincoat"
UMBRELLA_ART = "res://art/environment/scene_props/ch6_ending/long_umbrella.png"     # tools/assets/build_long_umbrella.py
UMBRELLA_GRIP = [177.0, 288.0]
UMBRELLA_SCALE = 0.235                # 傘面寬 0.73H
UMBRELLA_HAND = [-24.0, -70.0]        # 手握在胸口前面，長柄把傘面撐到頭頂上：手不擋臉
COAT_GRIP = [41.0, 34.0]
COAT_SCALE = 0.28
COAT_HAND = [-10.0, -64.0]            # 夾在胸腹前；另一隻手垂在身側（兩隻手疊在一起，後面那隻看起來會像從手腕長出來）
PALM = [75.5, 40.0]
KNEES = dict(front=[-13.0, -33.0], back=[-28.0, -32.0])     # 蹲著的人兩隻手擱在自己膝上，不碰到前面的人
HAWKER, NURSE_X = "queue_hawker", 214.0
# 從申請亭往後排的順序照「名字傳出去」那支動畫（ST-99，data/films/names.json）；動畫裡小販走掉以後，隊尾空著。
QUEUE = (
    # 手上抱著要給裡面那個人換的外套。外觀不能用當過有名字或有台詞角色的人（玩家會認成同一個人）
    dict(ident="queue_coat", kind="harbor_lamplighter_demo", x=49, phase=3.5, holds=(COAT, COAT_GRIP, COAT_HAND)),
    dict(ident="queue_worker", kind="night_worker", x=94, loop="yawn", phase=1.0),        # 下工直接來排
    dict(ident="queue_umbrella", kind="resident", x=164, phase=4.2, holds=(UMBRELLA, UMBRELLA_GRIP, UMBRELLA_HAND)),
    dict(ident="queue_nurse", kind="nurse", x=NURSE_X, pose="squat", phase=2.9, hands=KNEES,
         pose_reason="值完夜班來排，隊伍半天沒動，蹲下來歇腳。", pose_support="兩腳踩在廣場地磚上。"),
    # 隊尾的小販：等的就是喇叭裡會念到的人。等家人的隊伍裡沒有人笑
    dict(ident=HAWKER, kind="ch2_hawker", x=262, phase=5.6, expression="somber"),
)
PAUSES = (2.0, 1.4, 1.2, 1.0)  # 開頭只有雨聲的廣場、念完名字、認出聲音、燈說完


BARRIERS = "queue_barriers"           # 排隊的矮柱；有人在前面轉身、站起來的鏡頭先收掉，不然柱子會從人背後閃出來
SET = LevelSet(LEVEL_ID, floor=FLOOR, scale=SCALE, anchor=POLE, anchor_x=POLE_X, centered=True)

STAGE = Stage(
    STAGE_ID, floor=FLOOR, scale=SCALE, shot=(321, 238, 0.875),
    layers=({"kind": "gradient", "top": "#04041a", "bottom": "#000000", "parallax": 0.0},
            *({**layer, "id": BARRIERS} if BARRIERS in layer["path"] else layer for layer in SET.layers(-36.0)),
            {"kind": "sprite", "id": UMBRELLA, "path": UMBRELLA_ART,
             "source_width": 364, "pos": [102, 155], "scale": UMBRELLA_SCALE, "filter": "linear", "visible": False,
             "depth": "front", "support": "排隊的人撐在手上"},
            {"kind": "sprite", "id": COAT, "path": "res://art/environment/scene_props/guest_book_contacts/chen_soup_props.png",
             "source_width": 128, "region": [0, 0, 82, 48], "pos": [44, 222], "scale": COAT_SCALE, "filter": "linear", "visible": False,
             "depth": "front", "support": "排隊的人抱在胸前"},
            {"kind": "rain", "depth": "front", "opacity": 0.38, "rain": 0.95, "wind": 0.3, "floor": FLOOR}),
    # 只看隊伍的鏡頭（第六章結尾）：路燈和申請機的光多打一點在人身上，看得到臉和衣服；背景不變
    light_states=(("queue", {"ambient": "#cfc6dc", "lights": [1.7, 1.9]}),))

SHOT_WIDE = dict(x=321, y=238, zoom=0.875)                     # 夜裡下雨的廣場：從申請亭、整條隊伍到喇叭，凜很小，站在喇叭桿前；左右剛好到背景照片的邊
SHOT_SPEAKER = dict(x=400, y=108, zoom=2.8, feet=120)          # 雨裡的四個號角喇叭，左邊路燈的光掃到喇叭口；凜在畫面下方外面
# 凜的中景：對話框在下方時胸口以上要在框的上緣之上（TextBoxPlacement），所以鏡頭中心不低於 地面 − 49/zoom − 0.45 身高
SHOT_RIN = dict(x=372, y=228, zoom=2.2, feet=235)              # 凜在聽，喇叭桿在她旁邊


def _person(index: int, person: dict) -> list[dict]:
    spec = {key: value for key, value in person.items() if key not in ("ident", "kind", "x", "phase", "holds", "hands", "expression")}
    who = person["ident"]
    steps = [{**actor(who, person["kind"], person["x"], FLOOR, facing=-1, scale=SCALE, **spec),
              "phase": person["phase"], "layer": index % 3, **({"expression": person["expression"]} if "expression" in person else {})}]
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
    return ([scene, {**actor("rin", "rin", RIN_X, FLOOR, facing=1, scale=SCALE, loop="look_up" if shot is SHOT_WIDE else None), "hands_still": True, "layer": 3}]
            + [step for index, person in enumerate(QUEUE) if person in seen for step in _person(index, person)])


def offer_steps(say, names: tuple, recognise: tuple, lamp: tuple, offer: tuple) -> tuple:
    """names：喇叭念名單的兩句；recognise：凜認出聲音；lamp：燈說是他回了蘇、再說老K，兩句；offer：原本的蘇、凜兩句。每句是 (說話的人, 台詞)。
    停頓（雨聲裡先只有廣場、念完名字、認出聲音之後）登記在 data/story_contracts/ch6.json 這一場的 waits，位置和秒數要一致。"""
    return tuple(
        _shot(SHOT_WIDE, 1.6) + [wait(PAUSES[0]), say(*names[0])]
        + _shot(SHOT_SPEAKER, 0.4) + [say(*names[1]), wait(PAUSES[1])]
        + _shot(SHOT_RIN, 0.4) + [say(*recognise), wait(PAUSES[2]), *(say(*line) for line in lamp), wait(PAUSES[3])]
        + _shot(SHOT_SPEAKER, 0.4) + [say(*offer[0])]
        + _shot(SHOT_RIN, 0.4) + [say(*offer[1])])
