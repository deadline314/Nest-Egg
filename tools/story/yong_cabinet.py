"""S11：阿勇單手把鐵櫃掃到牆邊，眼睛一直看著凜（ST-90，頭目戰推重物的伏筆）。台詞不動，櫃子就是他說「櫃子鑰匙在我身上」的那一座。"""
from __future__ import annotations

from math import cos, sin

from stage_model import Stage, prop_layer, standing_shot

CABINET = "yong_cabinet"
FRONT_X, SWEPT_X, WALL_X = 352.0, 395.0, 567.0   # 櫃子左緣：擋在兩人中間 → 手放開的地方 → 牆邊（對話鏡頭的右緣是 562，再近就會露出一條黑邊）
GRAB = [150, 37]                                  # 前手扣住的地方（貼圖座標）：靠他那一側的上緣。他手短，低於腰就搆不到
RAILS = (291.5, 296.0)                            # 後腳、前腳在地上刮出的兩道
MARKS = ("cabinet_scrape_near", "cabinet_scrape_mid", "cabinet_scrape_far")
LAMP, LAMP_AT, LAMP_FOOT = "ledger_lamp", (216.0, 184.0), (66, 95)      # 桌上的檯燈（yong_lamp_art.py 從立繪剪下來）：圖的左上角、燈座中間
SHOT_SHOVE = (375.0, 236.2, 2.2)                  # 從頭頂到地板剛好一個畫面高，看得到他只用一隻手、櫃腳刮著地板，左邊有那盞燈
SHOT_TALK_ZOOM = 1.5
CUTS = (FRONT_X + 4.0, SWEPT_X + 4.0, 482.0, WALL_X + 4.0)


def layers(floor: float, scale: float, *, moved: bool) -> tuple[dict, ...]:
    """moved：後面幾場，櫃子已經在牆邊，刮痕留在地上。"""
    cabinet = prop_layer("factory_office", "factory_office__filing_cabinet", WALL_X if moved else FRONT_X, floor, scale)
    marks = tuple(dict(kind="poly", id=ident, points=_scratch(left, right), color="#b98a72", alpha=0.42, visible=moved)
                  for ident, left, right in zip(MARKS, CUTS, CUTS[1:]))
    return (*marks, dict(cabinet, id=CABINET, modulate="#c9a79c"))


def lamp_layers() -> tuple[dict, ...]:
    """燈本身，和燈拿掉以後的那一小塊書架；蓋在立繪原來的位置上，不晃的時候和原圖一樣。"""
    return tuple(dict(kind="sprite", id=ident, path=f"res://art/environment/stages/{art}.png", pos=list(LAMP_AT), scale=0.5, filter="linear", source_width=160)
                 for ident, art in ((LAMP + "_behind", "ch2_ledger_lamp_behind"), (LAMP, "ch2_ledger_lamp")))


def _rock(angles: tuple[float, ...], time: float) -> tuple[dict, ...]:
    """燈以燈座為中心左右晃，一下比一下小。"""
    steps = []
    for angle in angles:
        x, y = LAMP_FOOT[0] * 0.5, LAMP_FOOT[1] * 0.5
        steps.append(dict(do="prop_move", id=LAMP, to=[round(LAMP_AT[0] + x - (x * cos(angle) - y * sin(angle)), 2), round(LAMP_AT[1] + y - (x * sin(angle) + y * cos(angle)), 2)],
                          angle=angle, time=time, ease="smooth", wait=True))
    return tuple(steps)


def _scratch(left: float, right: float) -> list[list[float]]:
    """一段兩道的刮痕，寬窄不一；兩道用同一個多邊形，中間以看不見的細線相連。"""
    top, low = RAILS
    mid = (left + right) / 2
    return [[left, top], [mid, top - 0.5], [right + 0.2, top], [right + 0.2, low + 0.7], [mid, low + 1.1], [left, low + 0.8],
            [left, low], [mid, low - 0.3], [right, low], [right, top + 0.6], [mid, top + 0.7], [left, top + 0.5]]


def shove(stage: Stage) -> tuple[dict, ...]:
    """鏡頭靠近 → 扣住靠自己這側的邊 → 往身後一扯，桌上的燈跟著晃 → 鏡頭退回來，櫃子在畫面外撞上牆，燈再晃一次；他從頭到尾沒有看櫃子。"""
    top = next(layer["pos"][1] for layer in stage.layers if layer.get("id") == CABINET)

    def slide(x: float, time: float, ease: str = "linear", wait: bool = True) -> dict:
        return dict(do="prop_move", id=CABINET, to=[x, top], time=time, ease=ease, wait=wait)

    x, y, zoom = standing_shot(stage.floor, 300, SHOT_TALK_ZOOM)
    return (
        dict(do="wait", time=0.4),
        dict(do="camera", pos=list(SHOT_SHOVE[:2]), zoom=SHOT_SHOVE[2], time=0.9, wait=True),
        dict(do="reach", id="yong", hand="front", space="prop", prop=CABINET, to=GRAB, time=0.35, angle=1.6, wait=True),
        dict(do="sfx", id="dock_drag", volume=-3), dict(do="fx", kind="shake", strength=1.2, time=0.45),
        slide(SWEPT_X, 0.45, "smooth", False), *_rock((0.05, -0.05, 0.04), 0.15), dict(do="prop_visible", id=MARKS[0], visible=True),
        dict(do="reach", id="yong", hand="front", release=True, time=0.45, wait=False),
        slide((SWEPT_X + WALL_X) / 2, 0.2), dict(do="prop_visible", id=MARKS[1], visible=True),
        slide(WALL_X, 0.24), dict(do="prop_visible", id=MARKS[2], visible=True),
        dict(do="sfx", id="yong_ledger_slam", volume=-3), dict(do="fx", kind="shake", strength=3.0, time=0.25),
        *_rock((0.09, -0.07, 0.05, -0.03, 0.0), 0.13),
        dict(do="camera", pos=[x, y], zoom=zoom, time=1.2, wait=True),
    )
