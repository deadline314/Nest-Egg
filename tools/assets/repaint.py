"""部件貼圖上重畫的小塊（BG-139）：噴漆、販賣機的罐子與價格燈、洗淡的墨痕、換固有色、提亮暗部、去掉黏在部件外面的背景與彩色邊、補斷掉的一小塊、重畫鋸齒的條紋與外框線。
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
    """生成時黏在部件外面的一塊背景：polys 整塊變透明，自發光同一塊也關掉；寫 only 就反過來，只留這個輪廓裡面。"""
    result = []
    for layer in layers:
        if layer is not None:
            keep = _polys(layer.shape[:2], spec["only"]) if "only" in spec else 1 - _polys(layer.shape[:2], spec["polys"])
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


def lift(layers: list, spec: dict) -> list:
    """暗部提亮、固有色不變：畫得太黑、在昏暗的房間裡和牆糊在一起的部件用。gamma 小於 1 越小越亮，亮部幾乎不動。"""
    picture, glow = layers
    shape = picture.shape[:2]
    area = _polys(shape, spec["polys"]) if spec.get("polys") else np.ones(shape)
    if glow is not None and glow.shape[:2] == shape:  # 發光的地方照舊
        area = area * (glow[..., 3] <= 16)
    level = cv2.cvtColor(np.ascontiguousarray(picture[..., :3]), cv2.COLOR_RGB2GRAY).astype(float).clip(6, 255) / 255
    return [_blend(picture, (picture[..., :3] * level[..., None] ** (spec["gamma"] - 1.0)).clip(0, 255), area), glow]


def screen(layers: list, spec: dict) -> list:
    """老舊的發光看板：erase 是畫面上要清掉的字（之後由遊戲用字型畫），用四周的底色補平；hue 範圍的底色換成 tone；
    整面依 level 調暗；seams 是燈板的接縫間隔；dead 是壞掉不亮的燈板 [欄, 列]（從畫面左上角數）。貼圖與自發光一起改。"""
    picture, glow = layers
    shape = picture.shape[:2]
    area = _polys(shape, spec["polys"])
    letters = (_polys(shape, spec["erase"]) > 0.5).astype(np.uint8)
    clean = [cv2.inpaint(np.ascontiguousarray(layer[..., :3]), letters, 5, cv2.INPAINT_TELEA) for layer in layers]
    alpha = cv2.inpaint(np.ascontiguousarray(glow[..., 3]), letters, 5, cv2.INPAINT_TELEA)
    left, top = np.array(spec["polys"][0]).min(axis=0)
    wide, high = spec["seams"]
    ys, xs = np.mgrid[0:shape[0], 0:shape[1]]
    column, row = (xs - left) // wide, (ys - top) // high
    dim = np.full(shape, float(spec["level"]))
    dim[((xs - left) % wide < 1) | ((ys - top) % high < 1)] *= 0.72
    off = np.zeros(shape, bool)
    for c, r in spec.get("dead", []):
        off |= (column == c) & (row == r)
    dim[off] = 0.16
    out = []
    for colour in clean:
        hsv = cv2.cvtColor(np.ascontiguousarray(colour), cv2.COLOR_RGB2HSV_FULL).astype(float)
        hue, backing = hsv[..., 0] * 360 / 255, hsv[..., 1] / 255 >= spec["smin"]
        backing = cv2.GaussianBlur((backing & (hue >= spec["hue"][0]) & (hue <= spec["hue"][1])).astype(np.float32), (0, 0), 0.8)[..., None]
        value = cv2.cvtColor(np.ascontiguousarray(colour), cv2.COLOR_RGB2GRAY).astype(float)[..., None] / 180.0
        changed = colour * (1 - backing) + np.asarray(spec["tone"], float) * value * backing
        changed = changed * dim[..., None]
        out.append((colour * (1 - area[..., None]) + changed * area[..., None]).clip(0, 255).round().astype(np.uint8))
    lit = (alpha * np.where((area > 0.5) & off, 0.0, 1.0)).astype(np.uint8)
    return [np.dstack([out[0], picture[..., 3]]), np.dstack([out[1], lit])]


def torn(layers: list, spec: dict) -> list:
    """撕破的舊紙貼在上面（蓋住圖上的字）：每張 sheets 是 {poly, tone}。邊緣不規則，撕開處露出寬窄不一的白色紙纖維，
    下緣壓出細細的墨線與陰影；紙面是平塗的底色加很淡的水漬與一兩道摺痕。先寫的在下面。"""
    picture, glow = layers
    shape = picture.shape[:2]
    rng = np.random.default_rng(spec.get("seed", 1))
    for sheet in spec["sheets"]:
        corners = np.array(sheet["poly"], float)
        edge, inner = [], []
        middle = corners.mean(axis=0)
        for a, b in zip(corners, np.roll(corners, -1, axis=0)):
            along = b - a
            count = max(2, int(np.hypot(*along) / 1.6))
            normal = np.array([along[1], -along[0]]) / max(np.hypot(*along), 1e-6)
            normal *= np.sign(np.dot(a + along / 2 - middle, normal)) or 1.0
            # 下緣被扯掉，鋸齒最深；兩側是紙邊，差不多是直的；上緣在中間
            depth = 2.6 if normal[1] > 0.6 else 0.9 if normal[1] < -0.6 else 0.35
            knots = np.arange(0, count + 5, 4)
            rough = np.interp(np.arange(count), knots, rng.uniform(-1, 1, len(knots))) * depth + rng.normal(0, 0.2, count)
            fibre = np.abs(np.interp(np.arange(count), np.arange(0, count + 6, 5), rng.gamma(1.2, 0.9, len(np.arange(0, count + 6, 5))))) * min(1.0, 0.35 + depth / 2.0) + 0.2
            for i in range(count):
                point = a + along * i / count + normal * rough[i]
                edge.append(point)
                inner.append(point - normal * min(fibre[i], 3.2))
        paper, face = _polys(shape, [edge]), _polys(shape, [inner])
        shadow = cv2.GaussianBlur(cv2.warpAffine(paper, np.float32([[1, 0, 0.6], [0, 1, 1.4]]), shape[::-1]), (0, 0), 0.9)
        solid = picture[..., 3] / 255.0  # 只畫在部件上，不超出輪廓
        picture = _blend(picture, (14, 14, 18), shadow * 0.65 * solid)
        tone = np.asarray(sheet["tone"], float)
        picture = _blend(picture, np.minimum(tone * 0.35 + 135, 205), paper * solid)
        stain = 0.9 + 0.2 * _noise(rng, shape, 9.0)
        stain[_noise(rng, shape, 14.0) > 0.68] *= 0.9  # 水漬是有邊的色塊，不是霧
        picture = _blend(picture, tone * stain[..., None], face * solid)
        left, top = corners.min(axis=0)
        right, bottom = corners.max(axis=0)
        for _ in range(1 + int(right - left > 20)):  # 摺痕：一道暗、旁邊一道亮
            x = rng.uniform(left + (right - left) * 0.25, right - (right - left) * 0.25)
            lean = rng.uniform(-6, 6)
            for shift, shade in ((0.0, 0.72), (0.9, 1.14)):
                fold = [[x + shift, top], [x + shift + 0.7, top], [x + shift + 0.7 + lean, bottom], [x + shift + lean, bottom]]
                picture = _blend(picture, tone * shade, _polys(shape, [fold]) * face * solid * 0.6)
    return [picture, glow]


def rim_area(picture: np.ndarray, spec: dict) -> np.ndarray:
    """哪些像素是去背留下的彩色邊：hue 範圍、彩度高於 smin、夠鮮（vivid）的色塊，離輪廓 reach 像素以內才算；reach 是 0 就不管離輪廓多遠。"""
    hsv = cv2.cvtColor(np.ascontiguousarray(picture[..., :3]), cv2.COLOR_RGB2HSV_FULL).astype(float)
    hue, saturation, value = hsv[..., 0] * 360 / 255, hsv[..., 1] / 255, hsv[..., 2]
    low, high = spec.get("hue", [272, 334])
    solid = picture[..., 3] > 60
    vivid = saturation * value  # 暗紅的木頭、鐵鏽彩度高但不鮮，不算
    seed = solid & (hue >= low) & (hue <= high) & (saturation >= spec.get("smin", 0.3)) & (vivid > spec.get("vivid", 42))
    if spec.get("polys"):
        seed &= _polys(seed.shape, spec["polys"]) > 0.5
    if spec.get("keep"):
        seed &= _polys(seed.shape, spec["keep"]) < 0.5
    reach = spec.get("reach", 10)
    if reach:
        inside = cv2.distanceTransform(np.pad(solid, 1).astype(np.uint8), cv2.DIST_L2, 5)[1:-1, 1:-1]
        _, labels = cv2.connectedComponents(cv2.dilate(seed.astype(np.uint8), np.ones((3, 3), np.uint8)), connectivity=8)
        seed &= np.isin(labels, np.unique(labels[seed & (inside <= reach)]))
    # 色塊邊上被它染到的一圈一起換，不然會留一條細線
    stained = solid & (hue >= low - 22) & (hue <= high + 14) & (saturation >= 0.14)
    return seed | (cv2.dilate(seed.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0) & stained


def rim(layers: list, spec: dict) -> list:
    """去掉去背留下的彩色邊：顏色換成旁邊同一件東西的顏色，亮暗照舊，形狀不動。自發光同一塊也關掉（殘邊不是燈）；"lights": true 是真的燈，留著。
    tone：旁邊的顏色不對時（紅燈罩上的洋紅反光）直接指定要換成的顏色。"""
    picture, glow = layers
    area = rim_area(picture, spec)
    if glow is not None and glow.shape[:2] == area.shape and spec.get("lights"):
        area &= glow[..., 3] <= 16
    if not area.any():
        return [picture, glow]
    solid = picture[..., 3] > 60
    lab = cv2.cvtColor(np.ascontiguousarray(picture[..., :3]), cv2.COLOR_RGB2LAB)
    hole = (area | ~solid).astype(np.uint8)  # 透明處的顏色不能拿來補
    near = cv2.dilate(area.astype(np.uint8), np.ones((3, 3), np.uint8))
    clean = (hole == 0) & (near == 0)
    chroma, weight = np.zeros(lab.shape[:2] + (2,), np.float32), np.zeros(lab.shape[:2], np.float32)
    for sigma in (3.0, 8.0, 24.0):  # 先用最近的顏色，太遠找不到再放大範圍
        known = cv2.GaussianBlur(clean.astype(np.float32), (0, 0), sigma)
        colour = np.dstack([cv2.GaussianBlur(lab[..., i].astype(np.float32) * clean, (0, 0), sigma) for i in (1, 2)]) / np.maximum(known, 1e-6)[..., None]
        take = (weight < 0.02) & (known > 0.02)
        chroma[take], weight[take] = colour[take], known[take]
    chroma[weight < 0.02] = 128
    if spec.get("tone"):
        chroma[:] = cv2.cvtColor(np.uint8([[spec["tone"]]]), cv2.COLOR_RGB2LAB)[0, 0, 1:]
    changed = lab.copy()
    changed[..., 0] = (lab[..., 0] * spec.get("gain", 0.85)).round().clip(0, 255)
    changed[..., 1:] = chroma.round()
    swapped = cv2.cvtColor(changed, cv2.COLOR_LAB2RGB)
    amount = np.maximum(area.astype(np.float32), cv2.GaussianBlur(area.astype(np.float32), (0, 0), 0.7) * solid)
    if glow is not None and glow.shape[:2] == area.shape and not spec.get("lights"):
        halo = cv2.dilate(area.astype(np.uint8), np.ones((7, 7), np.uint8)) > 0
        glow = glow.copy()
        glow[halo & (rim_hue(glow, spec) | area)] = 0
    return [_blend(picture, swapped, amount), glow]


def rim_hue(layer: np.ndarray, spec: dict) -> np.ndarray:
    hue = cv2.cvtColor(np.ascontiguousarray(layer[..., :3]), cv2.COLOR_RGB2HSV_FULL)[..., 0] * (360 / 255)
    low, high = spec.get("hue", [272, 334])
    return (hue >= low - 25) & (hue <= high + 12)


def haze(layers: list, spec: dict) -> list:
    """生成時留在部件周圍的一層半透明背景：離實心的地方超過 near 像素的半透明像素全部清掉，部件自己的平滑邊緣留著。
    solid 是多少透明度以上算實心；polys 限定範圍，keep 是真的半透明的東西（玻璃、水）。自發光不動，光照舊。"""
    picture, glow = layers
    shape = picture.shape[:2]
    solid = (picture[..., 3] >= spec.get("solid", 200)).astype(np.uint8)
    solid = cv2.morphologyEx(solid, cv2.MORPH_OPEN, np.ones((2, 2), np.uint8))  # 霧裡偶爾一兩個實心的點不算部件
    far = cv2.distanceTransform(1 - solid, cv2.DIST_L2, 5) > spec.get("near", 1.5)
    if spec.get("polys"):
        far &= _polys(shape, spec["polys"]) > 0.5
    if spec.get("keep"):
        far &= _polys(shape, spec["keep"]) < 0.5
    picture = picture.copy()
    picture[far] = 0
    return [picture, glow]


def fade(layers: list, spec: dict) -> list:
    """泡在水裡的東西四周的水：只留 ellipses（[中心 x, 中心 y, 半寬, 半高]）裡面，往外 soft 像素慢慢淡掉，不留硬邊；keep 是露出水面的部件輪廓，不淡。"""
    picture, glow = layers
    shape = picture.shape[:2]
    ys, xs = np.mgrid[0:shape[0], 0:shape[1]].astype(np.float32) + 0.5
    water = np.zeros(shape, np.float32)
    for cx, cy, rx, ry in spec["ellipses"]:
        inside = (1 - np.hypot((xs - cx) / rx, (ys - cy) / ry)) * min(rx, ry) / spec["soft"]  # 邊緣是 0，往內 soft 像素到 1
        water = np.maximum(water, np.clip(inside, 0, 1))
    water = water * water * (3 - 2 * water)
    held = _polys(shape, spec["keep"]) if spec.get("keep") else 0
    picture = picture.copy()
    picture[..., 3] = (picture[..., 3] * np.maximum(water, held)).round()
    picture[picture[..., 3] == 0] = 0
    return [picture, glow]


def shift(layers: list, spec: dict) -> list:
    """整張往下移 down 像素：下面的假影子清掉之後，讓部件的底邊回到圖的下緣，放在桌上才不會浮著。"""
    result = []
    for layer in layers:
        if layer is not None:
            moved = np.zeros_like(layer)
            moved[spec["down"]:] = layer[:-spec["down"]]
            layer = moved
        result.append(layer)
    return result


def draw(layers: list, spec: dict) -> list:
    """補一小塊形狀：斷掉的桌腳、被切掉的墨線、換成平板的面。shapes 依序畫，每個是 poly（色塊）或 line（折線，width 粗細）加 colour；
    to 是下緣的顏色（上下漸層）；solid 連透明度一起補（預設只在原本的輪廓裡畫），under 是補在原本的東西後面；shine 是 0～1，同一塊在自發光圖上也換成這個顏色與亮度。"""
    picture, glow = layers
    height, width = picture.shape[:2]
    for shape in spec["shapes"]:
        points = np.array(shape.get("poly") or shape["line"], float)
        margin = shape.get("width", 0) / 2 + 2
        x0, y0 = np.maximum(np.floor(points.min(axis=0) - margin).astype(int), 0)
        x1, y1 = np.minimum(np.ceil(points.max(axis=0) + margin).astype(int), (width, height))
        page = np.zeros(((y1 - y0) * SCALE, (x1 - x0) * SCALE), np.uint8)
        places = np.round((points - (x0, y0)) * SCALE).astype(np.int32)
        if "poly" in shape:
            cv2.fillPoly(page, [places], 255, cv2.LINE_AA)
        else:
            cv2.polylines(page, [places], False, 255, max(1, round(shape["width"] * SCALE)), cv2.LINE_AA)
        cover = cv2.resize(page, (x1 - x0, y1 - y0), interpolation=cv2.INTER_AREA).astype(float) / 255 * shape.get("strength", 1.0)
        first = np.asarray(shape["colour"], float)
        along = np.clip((np.arange(y0, y1) + 0.5 - points[:, 1].min()) / max(np.ptp(points[:, 1]), 1e-6), 0, 1)[:, None, None]
        colour = first * (1 - along) + np.asarray(shape.get("to", first), float) * along
        picture = picture.copy()
        patch = picture[y0:y1, x0:x1]
        if shape.get("under"):
            old = patch[..., 3] / 255.0
            total = old + cover * (1 - old)
            mixed = (patch[..., :3] * old[..., None] + colour * (cover * (1 - old))[..., None]) / np.maximum(total, 1e-6)[..., None]
            patch[..., :3] = np.where(total[..., None] > 0, mixed, 0).round().clip(0, 255)
            patch[..., 3] = (total * 255).round()
        elif shape.get("solid"):  # 原本透明的地方直接換成新顏色，不和藏在底下的顏色混
            old = patch[..., 3] / 255.0
            total = cover + old * (1 - cover)
            mixed = (colour * cover[..., None] + patch[..., :3] * (old * (1 - cover))[..., None]) / np.maximum(total, 1e-6)[..., None]
            patch[..., :3] = np.where(total[..., None] > 0, mixed, 0).round().clip(0, 255)
            patch[..., 3] = (total * 255).round()
        else:
            patch[:] = _blend(patch, colour, cover)
        if glow is not None and "shine" in shape:
            glow = glow.copy()
            light = glow[y0:y1, x0:x1]
            light[..., :3] = (light[..., :3] * (1 - cover[..., None]) + colour * cover[..., None]).round()
            light[..., 3] = (light[..., 3] * (1 - cover) + 255 * shape["shine"] * cover).round()
    return [picture, glow]


def stripes(layers: list, spec: dict) -> list:
    """布棚的紅條：上次壓暗時沒壓到的碎塊與鋸齒邊，在 polys 裡全換成同一個紅（colour；垂下來的布邊用 dark，from_y 是兩者交界的左右高度）。
    和旁邊的淺色布條之間照原本的混色比例過渡，邊緣才平順。"""
    picture, glow = layers
    area = _polys(picture.shape[:2], spec["polys"])
    rgb = picture[..., :3].astype(np.float32)
    redness = rgb[..., 0] - (rgb[..., 1] + rgb[..., 2]) / 2
    # 暗紅、亮紅都算整塊；只有很淺的混色邊按比例
    share = np.clip((redness - 7) / 13, 0, 1) * np.clip((170 - rgb[..., 1]) / 60, 0, 1)
    share = cv2.GaussianBlur(cv2.morphologyEx(share, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8)), (0, 0), 0.7) * area
    left, right = spec["from_y"]
    rows, columns = np.mgrid[:picture.shape[0], :picture.shape[1]]
    line = left + (right - left) * columns / max(np.array(spec["polys"][0])[:, 0].max(), 1)
    colour = np.where((rows > line)[..., None], np.asarray(spec["dark"], float), np.asarray(spec["colour"], float))
    result = picture.copy()
    result[..., :3] = (rgb * (1 - share[..., None]) + colour * share[..., None]).round().clip(0, 255)
    return [result, glow]


def outline(layers: list, spec: dict) -> list:
    """外框的墨線斷斷續續、旁邊散著黑點：把貼著輪廓的黑（亮度低於 dark）拿掉，沿著東西本身的外形重畫一圈一樣粗的線（width 像素、colour）。"""
    picture, glow = layers
    shape = picture.shape[:2]
    grey = cv2.cvtColor(np.ascontiguousarray(picture[..., :3]), cv2.COLOR_RGB2GRAY)
    body = ((picture[..., 3] > 127) & (grey >= spec.get("dark", 90))).astype(np.uint8)
    _, labels, stats, _ = cv2.connectedComponentsWithStats(cv2.morphologyEx(np.pad(body, 12), cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8))[12:-12, 12:-12])
    edge, _ = cv2.findContours((labels == 1 + stats[1:, 4].argmax()).astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    around = max(edge, key=len)[:, 0].astype(np.float32)
    turn = np.concatenate([around[-6:], around, around[:6]])  # 沿輪廓平均，去掉一格一格的階梯
    around = np.stack([np.convolve(turn[:, i], np.ones(13) / 13, "valid") for i in (0, 1)], axis=1) + 0.5
    inside = _polys(shape, [around])
    page = np.zeros((shape[0] * SCALE, shape[1] * SCALE), np.uint8)
    cv2.polylines(page, [np.round(around * SCALE).astype(np.int32)], True, 255, round(spec["width"] * SCALE), cv2.LINE_AA)
    line = cv2.resize(page, shape[::-1], interpolation=cv2.INTER_AREA).astype(float) / 255
    result = _blend(picture, spec["colour"], np.maximum(line, 1 - inside))
    result[..., 3] = (np.maximum(inside, line) * 255).round()
    result[result[..., 3] == 0] = 0
    return [result, glow]


def worn(layers: list, spec: dict) -> list:
    """貼在牆上很久的紙：polys 裡面蒙一層不均勻的髒（dirt 顏色、strength 濃度，邊緣和往下流的水痕比較深），再剝落 flakes 比例的小塊露出後面的牆（under 顏色）。"""
    picture, glow = layers
    shape = picture.shape[:2]
    rng = np.random.default_rng(spec.get("seed", 1))
    area = _polys(shape, spec["polys"])
    inner = cv2.GaussianBlur(area, (0, 0), 2.0) * area
    streaks = cv2.resize(rng.random((1, shape[1])).astype(np.float32), (shape[1], shape[0]), interpolation=cv2.INTER_NEAREST)
    dirt = 0.25 + 0.45 * _noise(rng, shape, 6) + 0.2 * cv2.GaussianBlur(streaks, (0, 0), 0.7) + 0.6 * (1 - inner)
    picture = _blend(picture, spec["dirt"], np.clip(dirt * spec.get("strength", 0.6), 0, 1) * area)
    chips = _noise(rng, shape, 4.5) + 0.12 * rng.random(shape) + 0.5 * (1 - inner)  # 從邊緣先剝
    inside = area > 0.5
    limit = np.quantile(chips[inside], 1 - spec.get("flakes", 0.1))
    return [_blend(picture, spec["under"], np.clip((chips - limit) * 7, 0, 1) * area * 0.9), glow]


KINDS = {"worn": worn, "outline": outline, "stripes": stripes, "haze": haze, "fade": fade, "shift": shift, "draw": draw, "rim": rim, "torn": torn, "screen": screen, "spray": spray, "cans": cans, "smudge": smudge, "regrade": regrade, "lift": lift, "cutout": cutout}


def paint(layers: list, spec: dict) -> list:
    if spec.get("kind") not in KINDS:
        raise SystemExit(f"[text_cleanup] unknown paint kind {spec.get('kind')!r}; known: {', '.join(KINDS)}")
    return KINDS[spec["kind"]](layers, spec)
