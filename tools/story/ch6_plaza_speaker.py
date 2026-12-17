"""CH6-1 念名單的聲音（ST-72；設計 CUTSCENE_PLAN CH6-1）：第六章開場，港區廣場的喇叭下，約 40 秒。

廣場喇叭在念還在等回覆的名字，凜認出那是第二章收音機裡那個平平的聲音（同樣三個名字）；燈在通訊裡說老 K 今天在店裡睡著，他看著；
接著是原本的兩句（蘇請她到橋頭等白燈、凜問貨梯）和選項。
這是選項場景：選項前只能有舞台、演員和台詞（data/story_contracts/ch6.json），所以換鏡頭用重新載入舞台的切鏡，沒有走位和推鏡。
"""
from __future__ import annotations

from build_ch1_story import actor, stage, wait
from ch2_stages import Stage, background

STAGE_ID = "ch6_plaza_speaker"
FLOOR = 296          # 廣場地磚（原畫 y≈664；前面 318 以下是路緣和馬路）
SCALE = 2.0
SPEAKER = (550, 84)  # 右邊那根掛著四個喇叭的燈柱（原畫 1228, 240）
RIN_X = 500          # 站在喇叭柱前面一點、面向它
PAUSES = (2.0, 1.4, 1.2, 1.0)  # 開頭只有雨聲的廣場、念完名字、認出聲音、燈說完

STAGE = Stage(
    STAGE_ID, floor=FLOOR, scale=SCALE, shot=(360, 244, 0.95),
    layers=({"kind": "gradient", "top": "#070b14", "bottom": "#0d1420", "parallax": 0.0},
            background("harbor_plaza"),
            {"kind": "rain", "depth": "front", "opacity": 0.3}))

SHOT_WIDE = dict(x=360, y=244, zoom=0.95)                     # 夜裡下雨的廣場，凜很小，站在喇叭柱前
SHOT_SPEAKER = dict(x=548, y=108, zoom=2.2, feet=120)          # 雨裡的四個喇叭（腳不在畫面裡）
SHOT_RIN = dict(x=520, y=210, zoom=2.2, feet=235)              # 凜抬頭聽，喇叭柱在她身後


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
