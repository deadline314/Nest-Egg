"""重畫三張格子太粗的小圖（BG-142）：小薇的椅子（空的、掛著黃傘的）、葉的透明傘。原本是一格一格的低解析度圖，過場拉近會看到鋸齒。
外形、大小、位置照舊（座標用原圖的像素），解析度改成四倍，線條與色塊平滑；畫面資料用 source_width 記原本的寬，擺位不變。
用法：python tools/assets/redraw_small_props.py [--preview 資料夾]"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/assets"))
from qwen_matte import normal_map  # noqa: E402

HIDEOUT = ROOT / "art/environment/scene_props/yong_hideout"
CLEAR_UMBRELLA = ROOT / "art/environment/stages/ch3_ye_clear_umbrella.png"
DETAIL = 4   # 成品每個原像素幾格
SMOOTH = 4   # 畫的時候再放大幾倍，縮回來邊緣才平順

INK = (31, 24, 22)
WOOD, WOOD_LIGHT, WOOD_DARK = (92, 65, 52), (146, 106, 84), (66, 45, 37)
CLOTH, CLOTH_LIGHT, CLOTH_DARK = (216, 172, 72), (236, 204, 112), (170, 122, 42)


def curve(points: list, closed: bool = False, steps: int = 12) -> np.ndarray:
    """通過每一點的平滑曲線（Catmull-Rom）。"""
    p = np.array(points, float)
    p = np.vstack([p[-1:], p, p[:2]]) if closed else np.vstack([p[:1], p, p[-1:]])
    t = np.linspace(0, 1, steps, endpoint=False)[:, None]
    parts = []
    for a, b, c, d in zip(p[:-3], p[1:-2], p[2:-1], p[3:]):
        parts.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    return np.vstack(parts + ([] if closed else [p[-2:-1]]))


class Page:
    """一張畫布：座標是原圖像素；後畫的蓋住先畫的，透明度分開算。"""

    def __init__(self, width: int, height: int):
        self.scale = DETAIL * SMOOTH
        self.size = (width * DETAIL, height * DETAIL)
        self.colour = np.zeros((height * DETAIL, width * DETAIL, 3), np.float32)
        self.alpha = np.zeros((height * DETAIL, width * DETAIL), np.float32)

    def _mask(self, draw) -> np.ndarray:
        big = np.zeros((self.size[1] * SMOOTH, self.size[0] * SMOOTH), np.uint8)
        draw(big)
        return cv2.resize(big, self.size, interpolation=cv2.INTER_AREA).astype(np.float32) / 255.0

    def _places(self, points) -> np.ndarray:
        return np.round(np.array(points, float) * self.scale).astype(np.int32)

    def area(self, points) -> np.ndarray:
        return self._mask(lambda big: cv2.fillPoly(big, [self._places(points)], 255, cv2.LINE_AA))

    def stroke(self, points, width: float, closed: bool = False) -> np.ndarray:
        return self._mask(lambda big: cv2.polylines(big, [self._places(points)], closed, 255, max(1, round(width * self.scale)), cv2.LINE_AA))

    def lay(self, cover: np.ndarray, colour, opacity: float = 1.0, inside: np.ndarray | None = None) -> None:
        cover = cover * opacity if inside is None else cover * inside * opacity
        total = cover + self.alpha * (1 - cover)
        kept = (self.alpha * (1 - cover))[..., None]
        self.colour = (np.array(colour, np.float32) * cover[..., None] + self.colour * kept) / np.maximum(total, 1e-6)[..., None]
        self.alpha = total

    def solid(self, points, colour, ink: float = 1.25) -> np.ndarray:
        """墨線框住的色塊，回傳色塊範圍，之後的陰影與亮邊都畫在裡面。"""
        self.lay(self.stroke(points, ink * 2, closed=True), INK)
        inside = self.area(points)
        self.lay(inside, colour)
        return inside

    def picture(self) -> np.ndarray:
        result = np.dstack([self.colour, self.alpha * 255.0])
        result[self.alpha < 0.004] = 0
        return result.round().clip(0, 255).astype(np.uint8)


def plank(page: Page, points: list, light: list, shade: list, grain: list) -> None:
    """一塊木料：底色、暗面、亮邊、幾條木紋。"""
    inside = page.solid(points, WOOD)
    for part in shade:
        page.lay(page.area(part), WOOD_DARK, inside=inside)
    for line in grain:
        page.lay(page.stroke(curve(line), 0.45), WOOD_DARK, 0.75, inside)
    for line in light:
        page.lay(page.stroke(line, 1.5), WOOD_LIGHT, inside=inside)


def chair(page: Page) -> None:
    # 腳踏板
    board = page.solid([[22, 109], [119, 109], [121, 113], [20, 113]], WOOD_DARK, 1.1)
    page.lay(page.stroke([[22, 109.6], [119, 109.6]], 1.8), WOOD_LIGHT, inside=board)
    # 後面的椅背：兩根立柱與上下橫木
    plank(page, [[47.5, 18], [52.5, 18], [52.5, 66], [48.5, 66]], [[[48.4, 20], [49.2, 62]]], [[[51, 18], [54, 18], [54, 66], [51, 66]]], [[[50, 30], [50.4, 40], [50, 52]]])
    plank(page, [[94.5, 18], [99, 18], [98, 66], [94, 66]], [[[95.2, 28], [94.8, 62]]], [[[97.2, 18], [101, 18], [100, 66], [96.6, 66]]], [[[96, 34], [96.3, 45], [95.8, 56]]])
    plank(page, [[48, 17], [50, 15.6], [97, 15.6], [99, 17], [99, 27], [47.6, 27]], [[[49, 17.4], [98, 17.4]]], [[[47, 25], [100, 25], [100, 28], [47, 28]]],
          [[[56, 20.6], [68, 21.4], [82, 20.4], [91, 21]], [[58, 23.4], [70, 22.8], [88, 23.8]]])
    for x in (51.8, 95.2):  # 鎖住橫木的螺絲
        page.lay(page.area(curve([[x - 1.5, 21.6], [x, 20.1], [x + 1.5, 21.6], [x, 23.1]], True)), INK)
        page.lay(page.area(curve([[x - 1, 21.5], [x, 20.5], [x + 1, 21.5], [x, 22.5]], True)), (112, 118, 122))
    # 椅腳微微外張，被椅面壓出一截影子
    for left in (True, False):
        leg = [[49.5, 70], [54, 70], [51.6, 109], [47, 109]] if left else [[91.5, 70], [96, 70], [99, 109], [94.6, 109]]
        far = [[52.4, 70], [56, 70], [54, 109], [50, 109]] if left else [[94.4, 70], [98, 70], [101, 109], [97.4, 109]]
        grain = [[51.4, 82], [50.6, 92], [49.8, 103]] if left else [[94, 82], [95, 92], [96, 103]]
        edge = [[50.6, 77], [48.2, 108]] if left else [[92.8, 77], [95.6, 108]]
        plank(page, leg, [edge], [far, [[44, 70], [104, 70], [104, 76.5], [44, 76.5]]], [grain])
    # 椅面在最前面
    seat = [[42, 63], [102, 63], [106, 66.4], [105.4, 70], [40, 70], [38.4, 67]]
    seat_area = page.area(seat)
    plank(page, seat, [[[42, 64], [102.4, 64]]], [[[36, 68], [108, 68], [108, 72], [36, 72]]], [[[48, 66.6], [62, 66.2], [80, 66.8], [96, 66.2]]])
    for x, wide in ((55, 5), (73, 2.6), (90, 4)):  # 坐久了磨掉漆的地方
        page.lay(page.area(curve([[x, 63.2], [x + wide, 63.1], [x + wide * 0.8, 65.4], [x + wide * 0.3, 64.9]], True)), (176, 136, 108), 0.8, seat_area)


def yellow_umbrella(page: Page) -> None:
    hook = curve([[27.4, 48], [26.6, 44.5], [22.6, 41], [21, 37], [22.6, 33.2], [26.6, 31.8], [30.6, 33.4], [32, 37]])
    page.lay(page.stroke(hook, 4.8), INK)
    page.lay(page.stroke(hook, 2.7), (122, 86, 68))
    page.lay(page.stroke(hook[:-6] - (0.5, 0.4), 0.9), (166, 124, 100))
    tip = [[12.2, 101], [10.2, 109.6]]
    page.lay(page.stroke(tip, 3.4), INK)
    page.lay(page.stroke(tip, 1.2), (118, 124, 128))
    body = curve([[26.8, 47.6], [28.4, 50.6], [29.6, 57], [28.6, 66], [24.8, 77], [19.6, 90], [14.6, 101.6], [12, 104], [9.8, 102.4],
                  [10.2, 94], [12, 82], [14.4, 69], [18.4, 57], [23.4, 50.4]], True)
    cloth = page.solid(body, CLOTH, 1.15)
    page.lay(page.area(curve([[28, 49], [33, 52], [32, 66], [27, 80], [20, 96], [13, 106], [14.6, 98], [20.6, 82], [25, 68], [27, 57]], True)), CLOTH_DARK, inside=cloth)
    page.lay(page.area(curve([[21, 52], [18.4, 60], [15.4, 74], [12.6, 90], [11.6, 99], [13.6, 92], [16.8, 77], [20, 63], [22.6, 54]], True)), CLOTH_LIGHT, inside=cloth)
    for fold in ([[24.6, 50], [22.8, 62], [18.6, 80], [13, 101]], [[27, 51], [26, 63], [21.4, 80], [14.4, 99]]):
        page.lay(page.stroke(curve(fold), 0.7), CLOTH_DARK, inside=cloth)
    for point in ([19.4, 86], [15.4, 86]):  # 縫上去的補丁
        patch = page.area(curve([[14.4, 80.6], [20.8, 81.4], [19.4, 88.4], [13.6, 87.4]], True))
        page.lay(patch, (84, 116, 106), inside=cloth)
        page.lay(page.stroke([[point[0], 82.4], [point[0] - 0.8, 86.6]], 0.45), (46, 70, 64), inside=patch)
    strap = page.solid([[14.4, 70.2], [27.4, 73.8], [26.2, 77.6], [13.6, 74]], (96, 66, 52), 1.0)
    page.lay(page.stroke([[14.4, 70.9], [27.2, 74.5]], 0.9), WOOD_LIGHT, inside=strap)


def clear_umbrella(page: Page) -> None:
    dark, metal, edge = (28, 40, 52), (88, 110, 126), (118, 148, 158)
    rod = [[53.4, 27], [50.4, 42]]
    page.lay(page.stroke(rod, 4.2), dark)
    page.lay(page.stroke(rod, 1.6), metal)
    hook = curve([[31, 20.6], [31, 14.4], [35.4, 8.6], [43, 6.6], [50.6, 8.2], [55.8, 13.4], [56.2, 19.6], [54.2, 26.6]])
    page.lay(page.stroke(hook, 7.4), dark)
    page.lay(page.stroke(curve([[36.4, 11.4], [43.4, 9.4], [50, 11], [53.6, 15.6], [53.4, 22]]), 1.4), metal)
    tip = [[27, 147], [24.6, 158]]
    page.lay(page.stroke(tip, 4.4), dark)
    page.lay(page.stroke([[26.6, 148], [24.4, 157]], 1.0), metal)
    body = curve([[46.6, 40], [54.4, 41.6], [58.6, 48], [58.8, 56], [55.6, 68], [49.4, 86], [42, 106], [34.8, 128], [29.6, 144], [26.8, 149],
                  [21.4, 146.4], [20.6, 138], [22.4, 122], [26.4, 102], [30, 82], [33.4, 64], [38.4, 50]], True)
    film = page.area(body)
    page.lay(film, (200, 214, 222), 0.42)                                                      # 透明的傘布，透得到後面
    page.lay(page.area(curve([[56, 46], [60, 56], [51, 86], [36, 128], [27, 150], [27.4, 142], [41, 100], [51.4, 70]], True)), (112, 134, 148), 0.42, film)
    page.lay(page.area(curve([[43, 44], [37.6, 60], [30.6, 92], [24.4, 124], [22.6, 140], [26.4, 126], [33.6, 94], [40.6, 62], [45.4, 46]], True)), (232, 242, 246), 0.55, film)
    for fold in ([[47.6, 42], [44.4, 62], [36, 98], [26, 144]], [[52, 43], [51.4, 60], [42.4, 94], [28.4, 145]]):  # 收起來的傘骨與褶線
        page.lay(page.stroke(curve(fold), 0.9), (92, 114, 128), 0.75, film)
    page.lay(page.stroke(body, 1.7, closed=True), edge, 0.92)
    strap = [[28.8, 88.6], [49.4, 95.4], [47.8, 100.4], [27.6, 93.8]]
    page.lay(page.area(strap), dark)
    page.lay(page.stroke([[30, 90.4], [48, 96.4]], 0.9), metal)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview", type=Path)
    folder = parser.parse_args().preview
    for target, size, parts in ((HIDEOUT / "yong_hideout__xiaowei_chair_empty.png", (128, 112), (chair,)),
                                (HIDEOUT / "yong_hideout__xiaowei_chair_umbrella.png", (128, 112), (chair, yellow_umbrella)),
                                (CLEAR_UMBRELLA, (80, 164), (clear_umbrella,))):
        page = Page(*size)
        for part in parts:
            part(page)
        made = {target.name: page.picture()}
        normal = target.with_name(target.stem + "_n.png")
        if normal.exists():
            made[normal.name] = (normal_map(made[target.name].astype(np.float32) / 255.0) * 255.0 + 0.5).clip(0, 255).astype(np.uint8)
        for name, layer in made.items():
            out = (folder or target.parent) / name
            out.parent.mkdir(parents=True, exist_ok=True)
            Image.fromarray(layer).save(out, optimize=True)
            print("wrote", out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
