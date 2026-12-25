"""過場演在關卡裡的地方時，舞台就用關卡本身（NE-568、NE-502）：從那一區照下來的背景，加上地圖裡照原位置放大的擺設。

照片與範圍登記在 data/cutscene/stage_plates.json（tools/scenarios/stage_plate_scenario.gd 照的，不含人、雨和擺設本體）。
擺設直接讀 data/levels/<關卡>_map.json 和它的 PropData：關卡搬了東西，重新產生就跟著搬；貼圖改了，過場也跟著改。
"""
from __future__ import annotations

import json
import re
from pathlib import Path

from stage_model import ROOT, _res_path, prop_art, prop_layer, prop_size

TILE = 16
HUNG = {"wall": "釘在牆上", "ceiling": "吊在天花板上", "hang_prop": "掛在擺設底下"}
PLATE_WIDTH = 1536.0     # 舞台裡照片的登記寬度（同場景立繪）


class LevelSet:
    """level：stage_plates.json 的 id；origin：舞台 x=0 對到的關卡 x（像素）；floor：地面線；scale：關卡像素 → 舞台的倍率（＝演員縮放）。
    drawn_by_level：關卡自己畫、不在擺設清單裡的東西（存檔電話亭），寫法和地圖檔的擺設一樣。"""

    def __init__(self, level: str, *, floor: float, scale: float, anchor: str, anchor_x: float, centered: bool = False,
                 drawn_by_level: tuple[dict, ...] = ()) -> None:
        self.plate = json.loads((ROOT / "data/cutscene/stage_plates.json").read_text(encoding="utf-8"))["plates"][level]
        self.props = list(drawn_by_level) + json.loads(self._layout().read_text(encoding="utf-8"))["props"]
        self.floor, self.scale, self.origin = floor, scale, 0.0
        found = [prop for prop in self.props if prop["id"] == anchor]
        if len(found) != 1:
            raise ValueError(f"{level}：對齊用的擺設 {anchor} 要剛好一件，地圖裡有 {len(found)} 件")
        offset = self._size(anchor)[0] / 2 if centered else 0.0
        self.origin = self._left(found[0]) + offset - anchor_x / scale

    def _layout(self) -> Path:
        """那一區的地圖檔；同一個空間的不同時段共用一份（例如第一章的當舖和天亮），所以照關卡寫的路徑讀。"""
        level = ROOT / f"data/levels/{self.plate['level']}.tres"
        found = re.search(r'^layout_path = "res://([^"]+)"', level.read_text(encoding="utf-8"), re.M)
        if not found:
            raise ValueError(f"{level}：沒有 layout_path，不知道擺設在哪一份地圖檔")
        return ROOT / found[1]

    @staticmethod
    def _size(ident: str) -> tuple[float, float]:
        return prop_size(ident.split("__")[0], ident)

    def _hung_bottom(self, prop: dict) -> float:
        """掛著或站在高層走道的擺設底邊在關卡的 y（和 PropPlacement 同一套：吊在天花板的從天花板往下量）。"""
        if prop.get("support") == "ceiling" and "ceiling_row" in prop:
            return prop["ceiling_row"] * TILE + self._size(prop["id"])[1]
        return (prop["y"] + 1) * TILE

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
        """背景照片（上緣放在 plate_top）和照片範圍裡站在地上的每件擺設；walls＝掛在牆上的（窗、扶手、層架）和吊在天花板的也放。"""
        left, plate_y, width, _ = self.plate["rect"]
        out = [{"kind": "sprite", "path": self.plate["path"], "pos": [self.x(left), plate_top],
                "scale": round(width * self.scale / PLATE_WIDTH, 4), "filter": "linear", "source_width": int(PLATE_WIDTH)}]
        for prop in self.props:
            start = self._left(prop)
            hung = walls and prop.get("support") in HUNG
            deck = not prop.get("ground") and "support" not in prop   # 站在高一層的走道上：地圖直接寫它站的那一列
            if not (prop.get("ground") or deck or hung) or start >= left + width or start + self._size(prop["id"])[0] <= left:
                continue
            scene = prop["id"].split("__")[0]
            glow = _res_path(prop_art(scene, prop["id"]).replace(".png", "_glow.png")).exists()
            on_prop = prop.get("support") == "prop"
            base = plate_top + (self._hung_bottom(prop) - plate_y) * self.scale if hung or deck else self.floor
            layer = prop_layer(scene, prop["id"], self.x(start), base + prop.get("dy", 0) * self.scale, self.scale, glow=glow)
            place = HUNG[prop["support"]] if hung else f"放在{'那張桌子' if on_prop else '地面'}上"
            out.append({**layer, "support": f"{place}，和關卡同一個位置"})
        return out
