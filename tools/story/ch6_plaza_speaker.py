"""CH6-1 念名單的聲音（ST-72；設計 CUTSCENE_PLAN CH6-1）：第六章開場，港區廣場的喇叭下，約 40 秒。

廣場喇叭在念還在等回覆的名字，凜認出那是第二章收音機裡那個平平的聲音（同樣三個名字）；燈在通訊裡說老 K 今天在店裡睡著，他看著；
接著是原本的兩句（蘇請她到橋頭等白燈、凜問貨梯）和選項。
這是選項場景：選項前只能有舞台、演員和台詞（data/story_contracts/ch6.json），所以換鏡頭用重新載入舞台的切鏡，沒有走位和推鏡。
"""
from __future__ import annotations

from build_ch1_story import actor, stage, wait
from ch2_stages import Stage, background, prop_layer

STAGE_ID = "ch6_plaza_speaker"
FLOOR = 296          # 廣場地磚（原畫 y≈664；前面 318 以下是路緣和馬路）
SCALE = 2.0
POLE_X = 377         # 擴音喇叭桿（關卡同一件，四個號角喇叭）的左緣，中心 400；離背景裡畫的那根燈柱（x≈550）夠遠，近景不會兩根疊在一起
RIN_X = 350          # 站在喇叭桿左邊、面向它
PAUSES = (2.0, 1.4, 1.2, 1.0)  # 開頭只有雨聲的廣場、念完名字、認出聲音、燈說完

STAGE = Stage(
    STAGE_ID, floor=FLOOR, scale=SCALE, shot=(360, 244, 0.95),
    layers=({"kind": "gradient", "top": "#070b14", "bottom": "#0d1420", "parallax": 0.0},
            background("harbor_plaza"),
            {**prop_layer("harbor_plaza", "harbor_plaza__loudspeaker_pole", POLE_X, FLOOR, SCALE, glow=True),
             "support": "立在廣場地磚上；四個號角喇叭在頂上"},
            {"kind": "rain", "depth": "front", "opacity": 0.3}))

SHOT_WIDE = dict(x=360, y=244, zoom=0.95)                     # 夜裡下雨的廣場，凜很小，站在喇叭柱前
SHOT_SPEAKER = dict(x=400, y=108, zoom=2.8, feet=120)          # 雨裡的四個號角喇叭，右邊路燈的光掃到喇叭口；凜在畫面下方外面
# 凜的中景：對話框在下方時胸口以上要在框的上緣之上（TextBoxPlacement），所以鏡頭中心不低於 地面 − 49/zoom − 0.45 身高
SHOT_RIN = dict(x=372, y=228, zoom=2.2, feet=235)              # 凜在聽，喇叭桿在她旁邊


def _shot(shot: dict, fade: float) -> list[dict]:
    return [stage(STAGE_ID, shot["x"], shot["y"], zoom=shot["zoom"], fade_in=fade, feet=shot.get("feet", FLOOR)),
            {**actor("rin", "rin", RIN_X, FLOOR, facing=1, scale=SCALE), "hands_still": True}]


def offer_steps(say, names: tuple, recognise: tuple, lamp: tuple, offer: tuple) -> tuple:
    """names：喇叭念名單的兩句；recognise：凜認出聲音；lamp：燈說老 K；offer：原本的蘇、凜兩句。每句是 (說話的人, 台詞)。
    停頓（雨聲裡先只有廣場、念完名字、認出聲音之後）登記在 data/story_contracts/ch6.json 這一場的 waits，位置和秒數要一致。"""
    return tuple(
        _shot(SHOT_WIDE, 1.6) + [wait(PAUSES[0]), say(*names[0])]
        + _shot(SHOT_SPEAKER, 0.4) + [say(*names[1]), wait(PAUSES[1])]
        + _shot(SHOT_RIN, 0.4) + [say(*recognise), wait(PAUSES[2]), say(*lamp), wait(PAUSES[3])]
        + _shot(SHOT_SPEAKER, 0.4) + [say(*offer[0])]
        + _shot(SHOT_RIN, 0.4) + [say(*offer[1])])
