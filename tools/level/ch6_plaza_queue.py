"""廣場的復原隊伍（NE-568）：人、順序、姿勢、手上的東西直接讀 CH6-1 過場的 QUEUE（tools/story/ch6_plaza_speaker.py）。

過場以喇叭桿中心當原點、放大 SCALE 倍；換回關卡就是「離桿子幾像素」。改過場的人，關卡重新產生後就跟著變，過場結束回到關卡不會換人或跳位置。
"""

import sys
from math import pi
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parents[1] / "story"))
import ch6_plaza_speaker as scene  # noqa: E402
from ch6_broadcast_result import COMPLETE, NURSE, SETTLED, TALK, WOMAN  # noqa: E402

TILE = 16
POLE_COL = 30
SCENE_POLE = 400                       # 過場裡喇叭桿的中心（POLE_X 是左緣）
GLYPHS = ("㈠", "㈡", "㈢", "㈣", "㈤")
NAMES = {"queue_worker": "排隊的工人", "queue_hawker": "排隊的攤販", "queue_nurse": "排隊的女人",
         "queue_umbrella": "撐傘的居民", "queue_coat": "抱著外套的男人"}
# 玩家走近時只動頭：各站各的位置，由近到遠先後注意到她。
REACTIONS = {"queue_worker": "chin_up", "queue_hawker": "nod", "queue_nurse": "chin_up",
             "queue_umbrella": "nod", "queue_coat": "chin_up"}

# 蹲下抱頭時往旁邊讓的關卡像素：工人離前面抱外套的人近，原地蹲下膝蓋會疊到他身上。
DUCK_ASIDE = {"queue_worker": 4.0}


# 公告播完以前，隊伍裡沒有人能搭話；播完以後只有排隊的女人回答凜（劇本 6.07）。
TALKS = {NURSE: dict(speaker=WOMAN, prompt="{interact} 和排隊的女人說話", talks=[(TALK, 0, 0, {"requires_flag": SETTLED})])}


def _hand_rests(person):
    rests = []
    if "holds" in person:
        prop, grip, at = person["holds"]
        layer = next(entry for entry in scene.STAGE.layers if entry.get("id") == prop)
        rest = dict(hand="front", at=[v / scene.SCALE for v in at], angle=pi / 2, contact=scene.PALM,
                    texture=layer["path"], grip=grip, texture_scale=layer["scale"] / scene.SCALE)
        if "region" in layer:
            rest["region"] = layer["region"]
        rests.append(rest)
    rests += [dict(hand=hand, at=[v / scene.SCALE for v in at]) for hand, at in person.get("hands", {}).items()]
    return rests


def register(kit, prefix):
    """把五個人登記成關卡人物；回傳每個人的（字元, 欄）。"""
    placed = []
    for glyph, person in zip(GLYPHS, scene.QUEUE, strict=True):
        key = f"{prefix}_{person['ident']}"
        x = (POLE_COL + 0.5) * TILE + (person["x"] - SCENE_POLE) / scene.SCALE
        col = int(x // TILE)
        kit.NPCS[key] = dict(name=NAMES[person["ident"]], speaker="resident", rig=person["kind"], prompt="", talks=[],
                             facing=-1, expression=person.get("expression"), pose=person.get("pose"), loop=person.get("loop", ""),
                             bystander=True, start_phase=person["phase"], offset_x=x - (col + 0.5) * TILE, duck_offset_x=DUCK_ASIDE.get(person["ident"], 0.0),
                             hand_rests=_hand_rests(person))
        kit.NPCS[key].update(TALKS.get(person["ident"], {}))
        if person["ident"] == scene.HAWKER:
            kit.NPCS[key]["spawn_unless_flag"] = COMPLETE       # 聽到太太的名字就走了（ST-99）
        kit.REACTIONS[key] = [dict(gesture=REACTIONS[person["ident"]])]
        kit.RES[glyph] = f"res://data/npcs/{key}.tres"
        placed.append((glyph, col))
    return placed
