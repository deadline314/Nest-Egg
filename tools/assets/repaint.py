"""部件貼圖上重畫的小塊（BG-139）：噴漆、販賣機的罐子與價格燈、洗淡的墨痕、換固有色、去掉黏在部件外面的背景。
clean_art_text.py 的步驟寫 "paint": {"kind": …} 就會用到；全部由座標與亂數種子決定，重跑結果一致。
每一種都收 [貼圖, 自發光或 None]（RGBA uint8），回傳同樣的兩張；座標是貼圖像素。"""
from __future__ import annotations

import cv2
import numpy as np

SCALE = 8  # 放大幾倍畫再縮回來，邊緣才平順


def _polys(shape: tuple[int, int], polys: list) -> np.ndarray:
    big = np.zeros((shape[0] * SCALE, shape[1] * SCALE), np.uint8)
    for poly in polys:
        cv2.fillPoly(big, [np.round(np.array(poly, float) * SCALE).astype(np.int32)], 255, cv2.LINE_AA)
    return cv2.resize(big, (shape[1], shape[0]), interpolation=cv2.INTER_AREA).astype(float) / 255.0


def _blend(picture: np.ndarray, colour, amount: np.ndarray) -> np.ndarray:
    result = picture.copy()
    a = amount[..., None]
    result[..., :3] = (picture[..., :3] * (1 - a) + np.asarray(colour, float) * a).round().clip(0, 255).astype(np.uint8)
    return result


def _noise(rng: np.random.Generator, shape: tuple[int, int], cell: float) -> np.ndarray:
    small = rng.random((max(2, int(shape[0] / cell)), max(2, int(shape[1] / cell)))).astype(np.float32)
    return cv2.resize(small, (shape[1], shape[0]), interpolation=cv2.INTER_CUBIC).clip(0, 1)


def spray(layers: list, spec: dict) -> list:
    """噴漆：每一筆的寬度與濃淡隨手速變，邊緣是霧，落筆和收筆的地方漆比較厚、往下流；凹下去的橫溝吃到的漆少。"""
    picture, glow = layers
    shape = picture.shape[:2]
    rng = np.random.default_rng(spec.get("seed", 1))
    core, drips = np.zeros((shape[0] * SCALE, shape[1] * SCALE), np.float32), np.zeros((shape[0] * SCALE, shape[1] * SCALE), np.float32)
    for line in spec["lines"]:
        points = np.array(line, float).reshape(-1, 2)
        count = max(2, int(np.hypot(*np.diff(points, axis=0).T).sum() * 2))
        t = np.linspace(0, len(points) - 1, count)
        xs, ys = np.interp(t, range(len(points)), points[:, 0]), np.interp(t, range(len(points)), points[:, 1])
        slow = 0.5 + 0.5 * np.cos(np.linspace(0, 2 * np.pi, count))  # 頭尾慢、中段快：頭尾粗、中段細
        drift = np.interp(np.arange(count), np.linspace(0, count, 6), rng.uniform(-1, 1, 6))
        for x, y, s, w in zip(xs, ys + drift * 0.7, slow, drift):
            radius = spec["width"] * (0.36 + 0.13 * s + 0.05 * w)
            cv2.circle(core, (int(x * SCALE), int(y * SCALE)), int(radius * SCALE), 0.8 + 0.2 * float(s), -1)
        if rng.random() < spec.get("drip", 0.3):
            x, y, long = xs[-1] + rng.uniform(-1, 1), ys[-1], rng.uniform(6, 20)
            cv2.line(drips, (int(x * SCALE), int(y * SCALE)), (int(x * SCALE), int((y + long) * SCALE)), 0.8, max(1, int(0.9 * SCALE)))
            cv2.circle(drips, (int(x * SCALE), int((y + long) * SCALE)), int(0.9 * SCALE), 0.9, -1)
    core, drips = (cv2.resize(layer, (shape[1], shape[0]), interpolation=cv2.INTER_AREA) for layer in (core, drips))
    mist = cv2.GaussianBlur(core, (0, 0), spec["width"] * 0.42)
    grain = rng.random(shape)
    soft = cv2.GaussianBlur(core, (0, 0), 1.1) * (0.82 + 0.18 * _noise(rng, shape, 9))
    speck = (grain < mist * 0.35) & (core < 0.1)  # 噴霧散出去的小點
    grey = cv2.cvtColor(np.ascontiguousarray(picture[..., :3]), cv2.COLOR_RGB2GRAY).astype(np.float32)
    level = cv2.GaussianBlur(grey, (0, 0), 6)
    groove = np.clip(0.4 + 0.75 * grey / np.maximum(level, 1), 0.35, 1.0)
    inside = picture[..., 3] > 200
    if "area" in spec:
        inside &= _polys(shape, spec["area"]) > 0.5
    halo = np.clip(mist * 0.6 + speck * 0.35, 0, 0.55) * groove * inside
    paint = np.clip(np.maximum(soft, drips * 0.85), 0, 1) * spec.get("strength", 0.88) * groove * inside
    lit = np.clip(0.72 + 0.35 * grey / np.maximum(level, 1), 0.6, 1.12)[..., None]  # 漆跟著鐵片的起伏亮暗
    picture = _blend(picture, spec["halo"], halo)
    picture = _blend(picture, (np.asarray(spec["colour"], float) * lit).clip(0, 255), paint)
    return [picture, glow]


CAN_PATTERNS = ("band", "stripes", "dot", "slant", "block", "plain")


def _can(size: tuple[int, int], base, mark, pattern: str) -> np.ndarray:
    """一罐飲料：平塗罐身、銀色上下緣、左亮右暗的硬邊明暗，圖樣只有色塊。"""
    w, h = size[0] * SCALE, size[1] * SCALE
    can = np.zeros((h, w, 4), np.uint8)
    base, mark = np.array(base, float), np.array(mark, float)
    lid = int(h * 0.09)
    body = np.zeros((h, w), np.uint8)
    cv2.fillPoly(body, [np.array([(w * .06, lid), (w * .18, 0), (w * .82, 0), (w * .94, lid), (w * .94, h - lid), (w * .82, h - 1), (w * .18, h - 1), (w * .06, h - lid)], np.int32)], 255)
    face = np.tile(base, (h, w, 1))
    if pattern == "band":
        face[int(h * .38):int(h * .66)] = mark
    elif pattern == "stripes":
        for at in (.3, .44, .58):
            face[int(h * at):int(h * (at + .06))] = mark
    elif pattern == "dot":
        cv2.circle(face, (w // 2, h // 2), int(w * .25), mark.tolist(), -1)
    elif pattern == "slant":
        cv2.fillPoly(face, [np.array([(0, h * .72), (w, h * .3), (w, h * .56), (0, h * .96)], np.int32)], mark.tolist())
    elif pattern == "block":
        face[int(h * .55):] = mark
    face[:lid] = face[h - lid:] = (196, 206, 214)
    face[:, int(w * .74):] *= 0.72
    face[lid:h - lid, int(w * .16):int(w * .26)] = face[lid:h - lid, int(w * .16):int(w * .26)] * 0.45 + 255 * 0.55
    rim = body - cv2.erode(body, np.ones((3, 3), np.uint8), iterations=SCALE // 2)
    face[rim > 0] *= 0.55
    can[..., :3], can[..., 3] = face.clip(0, 255), body
    premultiplied = can.astype(np.float32)
    premultiplied[..., :3] *= premultiplied[..., 3:] / 255
    small = cv2.resize(premultiplied, size, interpolation=cv2.INTER_AREA)
    small[..., :3] /= np.maximum(small[..., 3:] / 255, 1e-3)
    return small.round().clip(0, 255).astype(np.uint8)


def cans(layers: list, spec: dict) -> list:
    """販賣機的貨架：同一種飲料連放兩三罐，圖樣是色塊；"" 是賣完的空格。價格條換成一格一顆的小燈，賣完的那格不亮。"""
    picture, glow = picture_, glow_ = [layer.copy() for layer in layers]
    x0, x1 = spec["span"]
    for row in spec["rows"]:
        top, bottom = row["cans"]
        wall = picture[top:bottom, spec["clean_x"]].copy()  # 罐子後面的燈箱：照同一橫排乾淨的顏色補
        picture[top:bottom, x0:x1] = wall[:, None]
        glow[top:bottom, x0:x1, 3] = 0
        low, high = row["lamps"]
        strip = picture[low:high, x0 - 2:x1 + 2]
        strip[..., :3] = (38, 52, 70)
        strip[0, :, :3] = (96, 122, 146)
        glow[low:high, x0 - 2:x1 + 2, 3] = 0
        for centre, name in zip(spec["centres"], row["stock"]):
            sold_out = not name
            lamp = (slice(low + 2, high - 2), slice(int(centre) - 4, int(centre) + 5))
            tone = (92, 40, 38) if sold_out else (150, 232, 214)
            picture[lamp][..., :3] = tone
            if sold_out:
                continue
            glow[lamp] = (*tone, 200)
            base, mark, pattern = spec["drinks"][name]
            can = _can((spec["can_width"], bottom - top), base, mark, pattern)
            at = (slice(top, bottom), slice(int(round(centre - spec["can_width"] / 2)), int(round(centre - spec["can_width"] / 2)) + spec["can_width"]))
            a = can[..., 3:] / 255.0
            picture[at][..., :3] = (picture[at][..., :3] * (1 - a) + can[..., :3] * a).round()
            glow[at][..., :3] = can[..., :3]
            glow[at][..., 3] = (can[..., 3] * 0.55).round()
    return [picture_, glow_]


def smudge(layers: list, spec: dict) -> list:
    """寫過又洗掉的墨：一排大小不一、糊開的淡斑，讀不出筆劃。"""
    picture, glow = layers
    shape = picture.shape[:2]
    rng = np.random.default_rng(spec.get("seed", 1))
    ink = np.zeros(shape, np.float32)
    for x0, y0, x1, y1 in spec["lines"]:
        at = 0.0
        while at < 1.0:
            x, y = x0 + (x1 - x0) * at, y0 + (y1 - y0) * at
            axes = (max(1, int(rng.uniform(1.4, 3.0))), max(1, int(rng.uniform(1.6, 3.4))))
            cv2.ellipse(ink, (int(x), int(round(y + rng.uniform(-1, 1)))), axes, float(rng.uniform(0, 180)), 0, 360, float(rng.uniform(0.5, 1.0)), -1)
            at += rng.uniform(5, 8) / max(1.0, float(np.hypot(x1 - x0, y1 - y0)))
    ink = cv2.GaussianBlur(ink, (0, 0), 1.3) * (picture[..., 3] > 200)
    return [_blend(picture, spec["colour"], np.clip(ink, 0, 1) * spec.get("strength", 0.35)), glow]


def cutout(layers: list, spec: dict) -> list:
    """生成時黏在部件外面的一塊背景：整塊變透明，自發光同一塊也關掉。"""
    result = []
    for layer in layers:
        if layer is not None:
            keep = 1 - _polys(layer.shape[:2], spec["polys"])
            layer = layer.copy()
            layer[..., 3] = (layer[..., 3] * keep).round()
            layer[layer[..., 3] == 0] = 0
        result.append(layer)
    return result


def regrade(layers: list, spec: dict) -> list:
    """換固有色、留明暗：範圍裡色相落在 hue（度）、彩度高於 smin 的像素改成 tone 的色相，亮暗照舊；gain 整塊調亮或調暗。
    去掉生成時帶來的螢光邊，或把自己發亮的水面改成只反射燈光的暗水。"""
    picture, glow = layers
    shape = picture.shape[:2]
    area = _polys(shape, spec["polys"]) if spec.get("polys") else np.ones(shape)
    if glow is not None and glow.shape[:2] == shape:  # 會發光的地方是燈，不是殘邊
        area = area * (glow[..., 3] <= 16)
    hsv = cv2.cvtColor(np.ascontiguousarray(picture[..., :3]), cv2.COLOR_RGB2HSV_FULL).astype(float)
    hue, saturation = hsv[..., 0] * 360 / 255, hsv[..., 1] / 255
    low, high = spec["hue"]
    chosen = ((hue >= low) & (hue <= high) & (saturation >= spec["smin"]) & (picture[..., 3] > 0)).astype(np.float32)
    chosen = cv2.GaussianBlur(chosen, (0, 0), 0.7) * area
    grey = cv2.cvtColor(np.ascontiguousarray(picture[..., :3]), cv2.COLOR_RGB2GRAY).astype(float)
    tone = np.asarray(spec["tone"], float)
    shade = (grey / float(tone @ (0.299, 0.587, 0.114)) * spec.get("gain", 1.0))[..., None]
    return [_blend(picture, (tone * shade).clip(0, 255), chosen.astype(float)), glow]


KINDS = {"spray": spray, "cans": cans, "smudge": smudge, "regrade": regrade, "cutout": cutout}


def paint(layers: list, spec: dict) -> list:
    if spec.get("kind") not in KINDS:
        raise SystemExit(f"[text_cleanup] unknown paint kind {spec.get('kind')!r}; known: {', '.join(KINDS)}")
    return KINDS[spec["kind"]](layers, spec)
