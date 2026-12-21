"""過場演在關卡裡的地方時，舞台就用關卡本身（NE-568、NE-502）：從那一區照下來的背景，加上地圖裡照原位置放大的擺設。

照片與範圍登記在 data/cutscene/stage_plates.json（tools/scenarios/stage_plate_scenario.gd 照的，不含人、雨和擺設本體）。
擺設直接讀 data/levels/<關卡>_map.json 和它的 PropData：關卡搬了東西，重新產生就跟著搬；貼圖改了，過場也跟著改。
"""
from __future__ import annotations

import json

from ch2_stages import PROP_ART, ROOT, _res_path, prop_layer, prop_size

TILE = 16
PLATE_WIDTH = 1536.0     # 舞台裡照片的登記寬度（同場景立繪）


class LevelSet:
    """level：stage_plates.json 的 id；origin：舞台 x=0 對到的關卡 x（像素）；floor：地面線；scale：關卡像素 → 舞台的倍率（＝演員縮放）。"""

    def __init__(self, level: str, *, floor: float, scale: float, anchor: str, anchor_x: float, centered: bool = False) -> None:
        self.plate = json.loads((ROOT / "data/cutscene/stage_plates.json").read_text(encoding="utf-8"))["plates"][level]
        layout = ROOT / f"data/levels/{self.plate['level']}_map.json"
        self.props = json.loads(layout.read_text(encoding="utf-8"))["props"]
        self.floor, self.scale, self.origin = floor, scale, 0.0
        found = [prop for prop in self.props if prop["id"] == anchor]
        if len(found) != 1:
            raise ValueError(f"{level}：對齊用的擺設 {anchor} 要剛好一件，地圖裡有 {len(found)} 件")
        offset = self._size(anchor)[0] / 2 if centered else 0.0
        self.origin = self._left(found[0]) + offset - anchor_x / scale

    @staticmethod
    def _size(ident: str) -> tuple[float, float]:
        return prop_size(ident.split("__")[0], ident)

    @staticmethod
    def _left(prop: dict) -> float:
        return prop["x"] * TILE + prop.get("dx", 0)

    def x(self, level_x: float) -> float:
        """關卡像素 x → 舞台 x。"""
        return round((level_x - self.origin) * self.scale, 1)

    def at(self, ident: str, column: int) -> float:
        """某一欄那件擺設的左緣在舞台的 x。"""
        for prop in self.props:
            if prop["id"] == ident and prop["x"] == column:
                return self.x(self._left(prop))
        raise ValueError(f"{self.plate['level']}：第 {column} 欄沒有擺設 {ident}")

    def layers(self, plate_top: float, walls: bool = False) -> list[dict]:
        """背景照片（上緣放在 plate_top）和照片範圍裡站在地上的每件擺設；walls＝掛在牆上的（窗、扶手、層架）也放。"""
        left, plate_y, width, _ = self.plate["rect"]
        out = [{"kind": "sprite", "path": self.plate["path"], "pos": [self.x(left), plate_top],
                "scale": round(width * self.scale / PLATE_WIDTH, 4), "filter": "linear", "source_width": int(PLATE_WIDTH)}]
        for prop in self.props:
            start = self._left(prop)
            hung = walls and prop.get("support") == "wall"
            if not (prop.get("ground") or hung) or start >= left + width or start + self._size(prop["id"])[0] <= left:
                continue
            scene = prop["id"].split("__")[0]
            glow = _res_path(PROP_ART % (scene, prop["id"] + "_glow")).exists()
            on_prop = prop.get("support") == "prop"
            base = plate_top + ((prop["y"] + 1) * TILE - plate_y) * self.scale if hung else self.floor
            layer = prop_layer(scene, prop["id"], self.x(start), base + prop.get("dy", 0) * self.scale, self.scale, glow=glow)
            place = "釘在牆上" if hung else f"放在{'那張桌子' if on_prop else '地面'}上"
            out.append({**layer, "support": f"{place}，和關卡同一個位置"})
        return out
