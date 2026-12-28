"""當舖廚房的過場演在關卡的廚房（NE-575）：第一章回家、第三章早晚飯、第四章回家共用的舞台底稿。

背景是各關照下來的牆與燈，家具照地圖的位置。餐桌、椅子、飯碗、爐子是同一張擺設圖拆開的部件（tools/assets/split_kitchen_props.py）：
椅子拉離桌子，人才坐得進去；水壺拿得起來。單位是舞台座標：關卡像素放大 2 倍，地面線 292，餐桌圖的左緣在 x=200。
前後：老K第 0 組、凜第 1 組、餐桌第 2 組——人都在桌子後面或坐在桌邊，桌面蓋住膝蓋，手碰得到碗。
"""
from __future__ import annotations

import json
from math import pi
from pathlib import Path

from stage_model import Stage
from level_set import LevelSet

FLOOR, SCALE = 292, 2.0
TABLE_PROP, STOVE_PROP = "pawnshop_kitchen__dining_table", "pawnshop_kitchen__kettle_stove"
WINDOW_PROP = "pawnshop_kitchen__scallion_window"
ENVIRONMENT = Path(__file__).resolve().parents[2] / "data" / "environment"
PARTS = "res://art/environment/scene_props/pawnshop_kitchen_contacts/"
TABLE_X = 200.0
TABLE_W, TABLE_H, TABLE_LEVEL_W = 361, 204, 58.6
PX = SCALE * TABLE_LEVEL_W / TABLE_W          # 餐桌貼圖一個像素在舞台上多大
STOVE_PX = SCALE * 18.6 / 149
CHAIR_W = 131
PULL = 48                                     # 椅子拉離桌子多少（貼圖像素）
BOWL_SCALE = round(0.115 * 58 * SCALE / 56, 4)   # 碗寬約 0.115 倍身高
KETTLE_SCALE = round(34.0 / 823.0 * SCALE / 3.9, 5)   # 和原本廚房同一個水壺、同樣的身高比例
TABLE_SLOT = 2


def table_point(x: float, y: float) -> list[float]:
    """餐桌貼圖的像素 → 舞台座標。"""
    return [round(TABLE_X + x * PX, 2), round(FLOOR - (TABLE_H - y) * PX, 2)]


TABLE_TOP = table_point(0, 56)[1]             # 碗底落在桌面中間
SEAT_Y = table_point(0, 107)[1]
CHAIR_Y = round(FLOOR - TABLE_H * PX, 2)
CHAIR_LEFT_X = round(TABLE_X - PULL * PX, 2)
CHAIR_RIGHT_X = round(TABLE_X + (TABLE_W - CHAIR_W + PULL) * PX, 2)
BACK_LEFT = round(CHAIR_LEFT_X + 41 * PX, 1)                 # 椅背前緣：人的背靠在這裡
BACK_RIGHT = round(CHAIR_RIGHT_X + (CHAIR_W - 41) * PX, 1)
FURNITURE = (
    dict(id="dining_table", kind="table", rect=[*table_point(50, 54), round(261 * PX, 1), round((TABLE_H - 54) * PX, 1)]),
    dict(id="chair_left", kind="seat", rect=[BACK_LEFT, SEAT_Y, round(86 * PX, 1), round(FLOOR - SEAT_Y, 1)], back_x=BACK_LEFT),
    dict(id="chair_right", kind="seat", rect=[round(BACK_RIGHT - 86 * PX, 1), SEAT_Y, round(86 * PX, 1), round(FLOOR - SEAT_Y, 1)], back_x=BACK_RIGHT),
)

BOWL_PIVOT, BOWL_RIM_LEFT, BOWL_RIM_RIGHT, BOWL_FOOT = [28, 23], [3, 2], [52, 2], [28, 21]
COVER_PIVOT = [28, 1]
KETTLE_GRIP, LID_GRIP = [636, 108], [1380, 430]   # 提把正上方：手從上面握住，壺的重心垂在手的正下方
KETTLE_MASS = [628, 600]


def _part(ident: str, name: str, pos, scale: float, width: int, support: str, **extra) -> dict:
    return dict(kind="sprite", id=ident, path=f"{PARTS}{name}.png", pos=[round(pos[0], 2), round(pos[1], 2)], scale=round(scale, 5),
                source_width=width, filter="linear", support=support, **extra)


class Kitchen:
    """某一關的廚房：plate 是 stage_plates.json 的 id。chairs：拉出來的椅子（沒有人坐就留在桌下）。"""

    def __init__(self, plate: str) -> None:
        self.level = LevelSet(plate, floor=FLOOR, scale=SCALE, anchor=TABLE_PROP, anchor_x=TABLE_X)
        self.stove_x = self.level.at(STOVE_PROP, 98)
        self.kettle_on_stove = [round(self.stove_x + 41 * STOVE_PX, 2), round(FLOOR - (228 - 98) * STOVE_PX, 2)]

    def layers(self, *, chairs: tuple[str, ...] = ("left", "right"), skip: tuple[str, ...] = ()) -> list[dict]:
        top = FLOOR - (20 * 16 - self.level.plate["rect"][1]) * SCALE
        out: list[dict] = [{"kind": "gradient", "top": "#0b0c0a", "bottom": "#0b0c0a", "parallax": 0.0}]
        for layer in self.level.layers(top, walls=True):
            name = str(layer.get("path", "")).rsplit("/", 1)[-1].removesuffix(".png")
            if name == TABLE_PROP:
                out += self._table(chairs)
            elif name == STOVE_PROP:
                body = {k: v for k, v in layer.items() if k != "glow"}
                out += [{**body, "id": "stove", "path": f"{PARTS}stove.png", "level_prop": STOVE_PROP}, {**body, "id": "stove_fire", "path": f"{PARTS}stove_fire.png", "glow": True}]
            elif name not in skip and not name.endswith("lunch_left_for_today"):   # 留飯由每一場自己的碗演
                out.append(layer)
                if name == WINDOW_PROP:
                    out += self._window_rain(layer)
        return out

    def _window_rain(self, layer: dict) -> list[dict]:
        """窗上的雨：玻璃範圍和雨勢用關卡同一份資料；那一天沒下雨就不加。"""
        weather = json.loads((ENVIRONMENT / "weather.json").read_text(encoding="utf-8"))
        area = weather["areas"].get(self.level.plate["level"])
        rain = {**weather["presets"][area["preset"]], **area}["rain"] if area else 0
        if not rain:
            return []
        x0, y0, x1, y1 = json.loads((ENVIRONMENT / "rain_windows.json").read_text(encoding="utf-8"))["props"][WINDOW_PROP]["glass"]
        width, height = (v * SCALE for v in self.level._size(WINDOW_PROP))
        x, y = layer["pos"]
        return [{"kind": "window_rain", "inside": True, "rain": rain,
                 "windows": [[round(x + x0 * width, 2), round(y + y0 * height, 2), round((x1 - x0) * width, 2), round((y1 - y0) * height, 2)]]}]

    @staticmethod
    def _table(chairs: tuple[str, ...]) -> list[dict]:
        y = FLOOR - TABLE_H * PX
        tucked = {"left": TABLE_X, "right": TABLE_X + (TABLE_W - CHAIR_W) * PX}
        pulled = {"left": CHAIR_LEFT_X, "right": CHAIR_RIGHT_X}
        return [*(_part(f"chair_{side}", f"chair_{side}", [(pulled if side in chairs else tucked)[side], y], PX, CHAIR_W, "放在地面上，和關卡同一張餐桌的椅子")
                  for side in ("left", "right")),
                _part("dining_table", "table", [TABLE_X, y], PX, TABLE_W, "放在地面上，和關卡同一個位置", actor_slot=TABLE_SLOT, level_prop=TABLE_PROP)]

    def kettle(self, pos=None, **extra) -> list[dict]:
        """水壺和壺蓋（和原本廚房同一件）；沒給位置就在爐子上。"""
        body = _part("kettle", "kettle_atlas", pos or self.kettle_on_stove, KETTLE_SCALE, 1700, "放在爐子或餐桌上",
                     region=[36, 54, 1004, 828], pivot=[592, 825], actor_slot=TABLE_SLOT, **extra)
        lid = _part("kettle_lid", "kettle_atlas", [0, 0], KETTLE_SCALE * .944, 1700, "蓋在水壺上",
                    region=[1122, 408, 560, 218], pivot=[535, 146], parent_prop="kettle", anchor=[900, 385], actor_slot=TABLE_SLOT)
        return [body, lid]

    @staticmethod
    def bowls(bowl, cover=None) -> list[dict]:
        """飯碗，和倒扣在上面的碗。"""
        out = [_part("meal_bowl", "meal_bowl", bowl, BOWL_SCALE, 56, "放在餐桌上", pivot=BOWL_PIVOT, actor_slot=TABLE_SLOT)]
        if cover:
            out.append(_part("meal_cover", "meal_bowl_cover", cover, BOWL_SCALE, 56, "倒扣在飯碗上", pivot=COVER_PIVOT, angle=pi, actor_slot=TABLE_SLOT))
        return out


def cover_on(bowl) -> list[float]:
    return [bowl[0], round(bowl[1] - 22 * BOWL_SCALE, 2)]


def kitchen_stage(ident: str, layers, shot: dict, *, furniture: tuple = FURNITURE, loop: str = "") -> Stage:
    return Stage(ident=ident, floor=FLOOR, scale=SCALE, shot=(shot["x"], shot["y"], shot["zoom"]), layers=tuple(layers), furniture=furniture, loop=loop)
