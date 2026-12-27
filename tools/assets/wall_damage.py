"""牆上的破損：把會重複的底圖還原成乾淨的石板，再在少數幾處各畫一個不重複的裂縫或剝落（BG-167）。

資料在 assets_src/pipeline/wall_moods.json 的關卡底下，座標都是世界像素：
  plain   {"tile": 底圖, "slabs": [[x, y, 寬, 高]（底圖像素）]}
  damage  [{"kind": "crack", "from": [x, y], "to": [x, y], "width": 粗細, "branches": 幾條岔, "seed": n, "why": 為什麼裂在這裡},
           {"kind": "spall", "at": [x, y], "size": [寬, 高], "drip": 水痕多長, "seed": n, "why": …}]
wall_plate.py 讀進擷取的牆時就換成乾淨的石板，wash 最後才畫破損。
"""
from __future__ import annotations

import cv2
import numpy as np

EDGE = 12  # 石板邊緣的斜角最寬幾個貼圖像素


def clean_tile(tile: np.ndarray, slabs: list[list[int]]) -> np.ndarray:
    """每塊石板的中間換成那一塊最常見的顏色，斜角沿著邊取中位數：裂縫、剝落、小洞都不見，縫和立體邊留著。超出底圖的石板接到另一頭。"""
    out = tile.copy()
    high, wide = tile.shape[:2]
    for x, y, w, h in slabs:
        rows, columns = np.arange(y, y + h) % high, np.arange(x, x + w) % wide
        slab = tile[np.ix_(rows, columns)].astype(np.float32)
        new = np.empty_like(slab)
        new[:] = np.median(slab[EDGE:-EDGE, EDGE:-EDGE], axis=(0, 1))
        across, down = np.median(slab, axis=1), np.median(slab, axis=0)
        for i in range(EDGE):  # 由外往裡一圈一圈，角落是斜接
            for row in (i, h - 1 - i):
                new[row, i:w - i] = across[row]
            for column in (i, w - 1 - i):
                new[i + 1:h - 1 - i, column] = down[column]
        out[np.ix_(rows, columns)] = new.round().astype(np.uint8)
    return out


def slab_columns(wall: np.ndarray, tile: np.ndarray) -> np.ndarray:
    """每一直行有多亮（底圖的幾倍），不是石板的行是 0。柱子旁邊的影子是整行壓暗，用倍數認得出來，柱子認不出來就不動。"""
    laid = _repeat(tile, wall.shape[:2])
    solid = (wall[..., 3] > 0) & (wall[..., :3].max(2) > 0)  # 影子拖到牆外面的地方是全黑的，不算
    ratio = np.where(solid, (wall[..., :3].sum(2) + 1.0) / (laid.sum(2) + 1.0), np.nan)
    gain = np.zeros(wall.shape[1], np.float32)
    for x in np.flatnonzero(solid.any(0)):
        middle = np.nanmedian(ratio[:, x])
        off = np.abs(wall[solid[:, x], x, :3] - laid[solid[:, x], x] * middle).max(1)
        seen = wall[solid[:, x], x, :3].sum(1).astype(np.float32)
        if (off < 5).mean() > 0.75 and seen.std() > 0.03 * seen.mean():  # 柱子從上到下一個顏色，不能當成石板
            gain[x] = middle
    return gain


def swap_tile(wall: np.ndarray, clean: np.ndarray, gain: np.ndarray, shade: bool = True) -> np.ndarray:
    """石板的行換成乾淨的底圖；shade 是顏色圖才要的（法線不能乘亮度）。"""
    out = wall.copy()
    area = (gain > 0)[None, :] & (wall[..., 3] > 0)
    new = _repeat(clean, wall.shape[:2]) * (gain[None, :, None] if shade else 1.0)
    out[area, :3] = np.clip(new, 0, 255).round().astype(np.uint8)[area]
    return out


def _repeat(tile: np.ndarray, shape: tuple[int, int]) -> np.ndarray:
    return np.tile(tile[..., :3], (shape[0] // tile.shape[0] + 1, shape[1] // tile.shape[1] + 1, 1))[:shape[0], :shape[1]].astype(np.float32)


def _smooth(rng: np.random.Generator, shape: tuple[int, int], reach: float) -> np.ndarray:
    noise = cv2.GaussianBlur(rng.random(shape, np.float32), (0, 0), reach)
    return (noise - noise.mean()) / (noise.std() + 1e-6)


def crack_path(rng: np.random.Generator, start: np.ndarray, end: np.ndarray, wander: float = 0.12) -> np.ndarray:
    points = [start, end]
    while len(points) < 33:
        grown = [points[0]]
        for a, b in zip(points, points[1:]):
            along = b - a
            middle = a + along * rng.uniform(0.38, 0.62) + np.array([-along[1], along[0]]) * rng.normal(0, wander)
            grown += [middle, b]
        points = grown
    return np.array(points, np.float32)


def crack(shape: tuple[int, int], mark: dict, px: int) -> tuple[np.ndarray, np.ndarray]:
    """（多深 0～1，下緣的亮邊 0～1）。愈往尾端愈細，粗細會斷斷續續。"""
    rng = np.random.default_rng(mark["seed"])
    start, end = np.array(mark["from"], np.float32) * px, np.array(mark["to"], np.float32) * px
    ink = np.zeros(shape, np.float32)

    def draw(path: np.ndarray, thick: float) -> None:
        for i, (a, b) in enumerate(zip(path, path[1:])):
            left = 1 - i / (len(path) - 1)
            line = np.zeros(shape, np.uint8)
            width = max(1, round(thick * (0.25 + 0.75 * left) * rng.uniform(0.6, 1.3)))
            cv2.line(line, tuple(int(v * 8) for v in a), tuple(int(v * 8) for v in b), 255, width, cv2.LINE_AA, 3)
            np.maximum(ink, line / 255.0 * (0.45 + 0.55 * min(1.0, left * 2)), out=ink)

    main = crack_path(rng, start, end)
    thick = mark.get("width", 1.0) * px
    draw(main, thick)
    for _ in range(mark.get("branches", 2)):
        at = int(rng.integers(5, len(main) - 8))
        along = main[at + 3] - main[at]
        turn = rng.choice([-1, 1]) * rng.uniform(0.5, 1.0)
        along = np.array([along[0] * np.cos(turn) - along[1] * np.sin(turn), along[0] * np.sin(turn) + along[1] * np.cos(turn)])
        along /= np.linalg.norm(along) + 1e-6
        draw(crack_path(rng, main[at], main[at] + along * np.linalg.norm(end - start) * rng.uniform(0.15, 0.35)), thick * 0.55)
    lip = np.clip(np.roll(ink, (max(1, px // 3), max(1, px // 3)), (0, 1)) - ink, 0, 1)
    return ink, lip


def _shards(rng: np.random.Generator, shape: tuple[int, int], size: float) -> tuple[np.ndarray, np.ndarray]:
    """把範圍切成有稜角的碎塊：每一點屬於哪一塊、每一塊的中心。"""
    count = max(12, int(shape[0] * shape[1] / size ** 2))
    seeds = np.column_stack([rng.integers(0, shape[1], count), rng.integers(0, shape[0], count)])
    paper = np.full(shape, 255, np.uint8)
    paper[seeds[:, 1], seeds[:, 0]] = 0
    _, labels = cv2.distanceTransformWithLabels(paper, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    centres = np.zeros((labels.max() + 1, 2), np.float32)
    centres[labels[seeds[:, 1], seeds[:, 0]]] = seeds
    return labels, centres


def spall(shape: tuple[int, int], mark: dict, px: int) -> np.ndarray:
    """每一點乘多少。三層：表皮鬆掉的一圈、挖進去的坑（上緣有影子、下緣接到光、裡面是粗的石子）、往下流的水痕。"""
    rng = np.random.default_rng(mark["seed"])
    cx, cy = (v * px for v in mark["at"])
    wide, high = (v * px / 2 for v in mark["size"])
    y, x = np.mgrid[:shape[0], :shape[1]].astype(np.float32)
    lumps = _smooth(rng, shape, 3.2 * px)

    def broken(scale: float, grain: float) -> np.ndarray:
        labels, centres = _shards(rng, shape, grain * px)
        column, row = centres[:, 0], centres[:, 1]
        inside = np.hypot((column - cx) / (wide * scale), (row - cy) / (high * scale))
        inside += 0.24 * lumps[row.astype(int), column.astype(int)]
        whole = (inside < 1)[labels].astype(np.uint8)
        return cv2.morphologyEx(whole, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)).astype(np.float32)

    skin, pit = broken(1.0, 2.6), broken(0.68, 1.7)
    pit *= skin
    shift = lambda a, d: np.roll(a, (d, d), (0, 1))  # noqa: E731
    soft = lambda a, r: cv2.GaussianBlur(a, (0, 0), r)  # noqa: E731
    out = np.ones(shape, np.float32)
    out *= 1 - 0.11 * skin * (1 + 0.3 * _smooth(rng, shape, 0.8 * px))
    labels, centres = _shards(rng, shape, 0.75 * px)
    stones = rng.normal(0.62, 0.1, len(centres)).astype(np.float32)[labels]
    out = np.where(pit > 0, np.clip(stones * (1 + 0.06 * lumps), 0.36, 0.9), out)
    for layer, deep, rim in ((skin, 0.3, 0.13), (pit, 0.55, 0.3)):
        shade = np.clip(layer - shift(soft(layer, 0.5 * px), px), 0, 1)
        out *= 1 - deep * shade * layer
        light = np.clip(layer - shift(layer, -max(1, px // 3)), 0, 1)
        out *= 1 + rim * light
    if mark.get("drip"):
        lip = np.where(pit.any(0), shape[0] - 1 - pit[::-1].argmax(0), 0).astype(np.float32)
        length = mark["drip"] * px * np.clip(0.55 + 0.45 * _smooth(rng, (1, shape[1]), 0.7 * px)[0], 0, 1.4)
        below = y - lip[None, :]
        streak = (lip > 0) * (below > 0) * np.clip(1 - below / np.maximum(length, 1), 0, 1)
        out *= 1 - 0.34 * soft(streak.astype(np.float32), 0.3 * px)
    return out


def apply(picture: np.ndarray, marks: list[dict], area: np.ndarray, px: int) -> np.ndarray:
    """畫在石板上；柱子擋在前面，裂縫到柱子後面就看不到。"""
    out = picture.copy()
    for mark in marks:
        points = np.array([mark["from"], mark["to"]] if mark["kind"] == "crack" else [mark["at"]], np.float32) * px
        reach = int(8 * px + 0.5 * np.linalg.norm(points[1] - points[0])) if mark["kind"] == "crack" else int((max(mark["size"]) + mark.get("drip", 0)) * px * 1.2)
        x0, y0 = (max(int(v) - reach, 0) for v in points.min(0))
        x1, y1 = (min(int(v) + reach, edge) for v, edge in zip(points.max(0), (picture.shape[1], picture.shape[0])))
        box = np.s_[y0:y1, x0:x1]
        local = {**mark, **{k: [mark[k][0] - x0 / px, mark[k][1] - y0 / px] for k in ("from", "to", "at") if k in mark}}
        shape = (y1 - y0, x1 - x0)
        if mark["kind"] == "crack":
            ink, lip = crack(shape, local, px)
            gain = (1 - 0.72 * ink) * (1 + 0.16 * lip)
        else:
            gain = spall(shape, local, px)
        gain = np.where(area[box], gain, 1.0)
        out[box][..., :3] = np.clip(out[box][..., :3] * gain[..., None], 0, 255).round().astype(np.uint8)
    return out
