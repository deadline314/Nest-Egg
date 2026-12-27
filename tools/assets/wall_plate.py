"""整條背牆重畫成一張、切塊放回關卡（BG-156）。

  先在遊戲裡擷取（要顯示卡，見 tools/scenarios/wall_plate_scenario.gd）：
    godot --path . res://tools/screenshot.tscn -- --out=<資料夾> --scenario=wall_plate --level=ch1_street
  python tools/assets/wall_plate.py cut   <資料夾> ch1_street [--picture <重畫好的長圖>]
      切塊寫進 art/environment/walls/<關卡>/ 與 data/environment/wall_plates/<關卡>.json；不給 --picture 就放原圖（前後應該一樣）
  python tools/assets/wall_plate.py paint <資料夾> ch1_street [--area x0,y0,x1,y1]
      用 ComfyUI 一格一格重畫，會發光的窗和房間留著原樣（世界像素的範圍；不給就是整條牆，畫過的會跳過），成品 <關卡>_painted.png；每一格都帶著隔壁已經畫好的一截，接縫不會斷。
      顯示卡的鎖由 comfy_api 自己拿，不要再包 gpu_lock。

  python tools/assets/wall_plate.py wash  <資料夾> ch1_handoff --area x0,y0,x1,y1
      光滑的大面板用這個代替 paint：不重畫，只加接縫下的水痕和深淺。底圖上的裂縫一直重複的，
      在 wall_moods.json 寫 plain（拿掉）和 damage（少數幾處各畫一個），格式見 wall_damage.py。

  python tools/assets/wall_plate.py carry <新的資料夾> ch1_street --old <舊的資料夾>
      牆面改過、重新擷取之後：沒變的地方沿用已經畫好的，只有變了的那幾塊要再 paint。

  python tools/assets/wall_plate.py grime . -
      重做全部擺設共用的鏽水圖。擺設本身不另存副本：調成和牆一樣的數字寫在 wall_plates/<關卡>.json 的 tone，遊戲裡畫的時候才算。

形狀不變：透明度永遠用擷取的那一份，門窗、屋頂的位置和碰撞照舊。
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "tools/comfyui"), str(ROOT / "tools/assets")]
import wall_damage  # noqa: E402

Image.MAX_IMAGE_PIXELS = None
CELL = (320, 256)  # 一塊的世界像素
NORMAL_SCALE = 0.5
TILE = (1280, 832)  # 一次重畫的貼圖像素（要是 32 的倍數）
OVERLAP = 192
PROMPT = (
    "Repaint this {place} from a side-scrolling game as ONE single hand-painted picture made by one artist in one sitting. "
    "Keep the exact composition: every building, wall edge, window, door, shutter, pipe, ledge, broken plaster patch and roof line stays in the same place, "
    "same size and same shape, flat side view, no perspective change. "
    "{style}, dark inked cel-shaded style, same muted colours and the same darkness as the input. "
    "Every wall keeps exactly the material and the colour it has in the input: the same brick stays the same brick, the same boards stay the same boards. {walls}"
    "Identical line weight and brushwork everywhere. {wear} "
    "Flat, even, shadowless light: no lamp glow, no light beams, no lit windows, no rain, no fog, no highlights from lamps. "
    "The plain dark blue area is empty sky: leave it exactly as it is. {foot} "
    "Blank walls, no text, no letters, no numbers, no signs, no posters, no people, no animals, no added objects.")
FOOT = "The plain dark strip at the bottom is the ground: leave it exactly as it is."
# 下緣切在牆中間的小塊：說有地面，模型就會自己補一條，把整面牆往上擠
NO_FOOT = "This is only the upper part of the wall: it carries on below the picture, so paint wall right down to the bottom edge, with no ground, no pavement and no base line."
# edges（選填）：兩棟房子的接縫，見 house_corners
# walls（選填）：[從, 到（世界像素）, 這一段是什麼牆, 磚縫不必對齊 true]。整面沒有門窗的牆不說清楚，模型會把木板改畫成磚、再自己加門窗
MOODS = ROOT / "assets_src/pipeline/wall_moods.json"  # 每張地圖是什麼地方、什麼氣氛、髒在哪裡；沒寫的不能重畫，免得全部長成同一種鏽
SKY = (24, 32, 48)
GROUND = (30, 30, 34)
HALO = 4             # 窗光染到牆上的那張圖，一個貼圖點蓋幾個世界像素
HALO_REACH = ((5.0, 0.55), (18.0, 0.9))  # 光往外散多少世界像素、多強：窗邊一圈亮的，外面一大片淡的
WORTH = 0.03         # 小塊裡還沒畫的牆至少要占多少才值得畫一次
DIMMEST = 0.9  # 擺設最亮處至少留這麼多：牆很暗的地方跟著牆算會壓到看不見
TONE = 0.3  # 整面牆最多可以變亮或變暗多少（log；暗褐色的磚被畫成淡粉色是 1.2）
HUE = 0.09  # 顏色最多可以偏多少（log；好的圖在 0.05 以內，褐色的屋子被畫成藍的是 0.14）
PATCH_HUE = 0.14  # 一塊裡只有一棟變色時整塊平均看不出來：每 64 世界像素一格再量一次（好的圖最多 0.113，變色的 0.16 以上）
DRIFT = 4.0  # 推回原位之後，任何一塊的門窗最多還能差幾個貼圖像素（一個世界像素）


def load(folder: Path, name: str) -> np.ndarray:
    return np.asarray(Image.open(folder / name).convert("RGBA"))


def mood_of(level: str) -> dict:
    return json.loads(MOODS.read_text(encoding="utf-8")).get(level, {})


def capture(folder: Path, level: str, normal: bool = False) -> np.ndarray:
    """擷取下來的牆。wall_moods.json 寫了 plain 的，底圖上畫死的裂縫和剝落先拿掉，不然每一塊都長一樣（BG-167）。"""
    wall = straight(load(folder, f"{level}_wall.png"))
    raw = straight(load(folder, f"{level}_wall_n.png")) if normal else wall
    plain = mood_of(level).get("plain")
    if not plain:
        return raw
    tile = np.asarray(Image.open(ROOT / plain["tile"]).convert("RGB"))
    gain = wall_damage.slab_columns(wall, tile)
    if not gain.any():
        raise SystemExit(f"{level}：牆上找不到 {plain['tile']}，wall_moods.json 的 plain 要改")
    if normal:
        tile = np.asarray(Image.open(ROOT / plain["tile"].replace(".png", "_n.png")).convert("RGB"))
    return wall_damage.swap_tile(raw, wall_damage.clean_tile(tile, plain["slabs"]), gain, not normal)


def straight(rgba: np.ndarray) -> np.ndarray:
    """透明畫布上畫出來的顏色已經乘過透明度，除回去；全透明的地方填旁邊牆的顏色，縮放時邊緣才不會發黑。"""
    alpha = rgba[..., 3:].astype(np.float32) / 255.0
    rgb = np.clip(rgba[..., :3] / np.maximum(alpha, 1 / 255.0), 0, 255).astype(np.uint8)
    return bleed(np.dstack([rgb, rgba[..., 3]]))


def bleed(rgba: np.ndarray, steps: int = 4) -> np.ndarray:
    out = rgba.copy()
    known = (rgba[..., 3] > 0).astype(np.uint8)
    for _ in range(steps):
        grown = cv2.dilate(known, np.ones((3, 3), np.uint8))
        ring = (grown > 0) & (known == 0)
        spread = cv2.dilate(out[..., :3] * known[..., None], np.ones((3, 3), np.uint8))
        out[..., :3][ring] = spread[ring]
        known = grown
    out[..., :3][known == 0] = 0
    return out


def keep_tone(picture: np.ndarray, original: np.ndarray, area: np.ndarray) -> np.ndarray:
    """重畫的圖暗部會變灰、底色會偏黃：把最暗與最亮、每一片牆的底色拉回原圖；鏽水和髒污這些小塊的顏色留著。"""
    luma = np.array([0.299, 0.587, 0.114], np.float32)
    if not area.any():
        return picture
    (old_low, old_high), (low, high) = (np.percentile(p[area][:, :3] @ luma, (2, 98)) for p in (original, picture))
    gray = picture[..., :3] @ luma
    wanted = np.clip((gray - low) * (old_high - old_low) / max(high - low, 1.0) + old_low, 0, 255)
    out = picture.copy()
    colour = (picture[..., :3] * (wanted / np.maximum(gray, 1.0))[..., None]).astype(np.float32)
    share = area.astype(np.float32)[..., None]
    broad = lambda a: cv2.GaussianBlur(a.astype(np.float32) * share, (0, 0), 32)  # noqa: E731
    gain = np.clip((broad(original[..., :3]) + 0.5) / (broad(colour) + 0.5), 0.5, 1.6)
    out[area, :3] = np.clip(colour * gain, 0, 255).round().astype(np.uint8)[area]
    return out


def wall_shadows(picture: np.ndarray, layout: dict) -> None:
    """不會搬走的擺設在牆上落一道影子：貼身一圈暗的，加上往右下偏的一片淡的。直接畫進牆裡，遊戲裡不用另外算。"""
    px = layout["px"]
    margin = 24 * px
    for prop in layout["props"]:
        if not prop.get("stays", True) or prop["rect"][3] < 8 or not prop["texture"].endswith(".png"):
            continue
        art, x, y = placed(prop, px)
        shape = np.pad(art[..., 3].astype(np.float32) / 255.0, margin)
        near = cv2.GaussianBlur(shape, (0, 0), 1.6 * px)
        far = cv2.GaussianBlur(np.roll(shape, (3 * px, 4 * px), (0, 1)), (0, 0), 4.0 * px)
        dark = 1 - np.clip(0.42 * near + 0.3 * far, 0, 0.55)
        x0, y0 = max(x - margin, 0), max(y - margin, 0)
        x1, y1 = min(x - margin + dark.shape[1], picture.shape[1]), min(y - margin + dark.shape[0], picture.shape[0])
        part = dark[y0 - y + margin:y1 - y + margin, x0 - x + margin:x1 - x + margin, None]
        picture[y0:y1, x0:x1, :3] = (picture[y0:y1, x0:x1, :3] * part).round().astype(np.uint8)


def house_corners(picture: np.ndarray, edges: list[int], px: int) -> None:
    """兩棟房子只隔一條直線，像圖拼錯：前面那棟的牆角一條亮邊、一條暗縫，在後面那棟的牆上落一道影子。
    edges 是接縫的 x（世界像素）；正的是左邊那棟在前面，負的是右邊那棟。"""
    reach = 11 * px
    fall = 1 - 0.5 * (1 - np.arange(reach, dtype=np.float32) / reach) ** 1.5
    fall[:px] = 0.4
    for edge in edges:
        x, side = abs(edge) * px, 1 if edge > 0 else -1
        view = picture[:, x:x + reach] if side > 0 else picture[:, x - reach:x][:, ::-1]
        corner = picture[:, x - px:x] if side > 0 else picture[:, x:x + px]
        both = (corner[:, :1, 3] > 0) & (view[:, :1, 3] > 0)  # 高出去的那一截後面是天空，沒有牆可以接影子
        view[..., :3] = (view[..., :3] * np.where(both, fall, 1)[..., None]).round().astype(np.uint8)
        corner[..., :3] = np.clip(corner[..., :3] * np.where(both, 1.35, 1)[..., None], 0, 255).round().astype(np.uint8)


def normals(folder: Path, level: str, picture: np.ndarray, repainted: bool) -> np.ndarray:
    """原本立面的法線打底（門窗、窗台的立體不變），重畫的圖再加上筆觸的細凹凸。"""
    raw = capture(folder, level, normal=True)
    n = raw[..., :3].astype(np.float32) / 127.5 - 1.0
    wrong = np.abs(np.linalg.norm(n, axis=2) - 1.0) > 0.2  # 側牆與屋簷是用顏色畫的，不是法線
    n[wrong] = (0, 0, 1)
    if repainted:
        import depth_normals
        rgba = picture.astype(np.float32) / 255.0
        fine = depth_normals.surface_detail(rgba[..., :3], rgba[..., 3], 1.2, 0.03)
        n[..., 0] -= cv2.Sobel(fine, cv2.CV_32F, 1, 0, ksize=3) * 1.5
        n[..., 1] += cv2.Sobel(fine, cv2.CV_32F, 0, 1, ksize=3) * 1.5
    n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-6)
    return np.clip(n * 127.5 + 127.5, 0, 255).round().astype(np.uint8)


def cells(alpha: np.ndarray, px: int):
    """每 CELL[0] 寬一條，條裡連著的牆切成不超過 CELL[1] 高的塊，每塊縮到剛好包住牆（世界像素整數）。"""
    high, wide = alpha.shape[0] // px, alpha.shape[1] // px
    solid = alpha.reshape(high, px, wide, px).max(axis=(1, 3)) > 0
    for x in range(0, wide, CELL[0]):
        rows = np.nonzero(solid[:, x:x + CELL[0]].any(1))[0]
        for run in np.split(rows, np.nonzero(np.diff(rows) > 1)[0] + 1):
            for y in range(int(run[0]) if len(run) else 0, int(run[-1]) + 1 if len(run) else 0, CELL[1]):
                h = min(CELL[1], int(run[-1]) + 1 - y)
                cols = np.nonzero(solid[y:y + h, x:x + CELL[0]].any(0))[0]
                yield x + int(cols[0]), y, int(cols[-1] - cols[0] + 1), h


def cut(folder: Path, level: str, picture_path: Path | None) -> int:
    layout = json.loads((folder / f"{level}.json").read_text(encoding="utf-8"))
    px = layout["px"]
    original = capture(folder, level)
    picture = original
    if picture_path:
        picture = np.asarray(Image.open(picture_path).convert("RGBA")).copy()
        if picture.shape != original.shape:
            raise SystemExit(f"{picture_path} 是 {picture.shape}，擷取是 {original.shape}，不能放回去")
        painted = folder / f"{level}_done.png"
        area = (np.asarray(Image.open(painted)) > 0) if painted.exists() else np.ones(original.shape[:2], bool)
        picture = keep_tone(picture, original, area & (original[..., 3] == 255))
        mood = json.loads(MOODS.read_text(encoding="utf-8")).get(level, {})
        house_corners(picture, mood.get("edges", []), px)
        lit = picture.copy()
        wall_shadows(picture, layout)
        for x0, y0, x1, y1 in mood.get("far", []):  # 矮牆後面很遠的樓，接不到近處擺設的影子
            far = np.s_[y0 * px:y1 * px, x0 * px:x1 * px]
            picture[far] = lit[far]
        picture[..., 3] = original[..., 3]
        picture = bleed(picture)
    relief = normals(folder, level, picture, picture_path is not None)
    out = ROOT / "art/environment/walls" / level
    out.mkdir(parents=True, exist_ok=True)
    written, listed = set(), []
    for x, y, w, h in cells(original[..., 3], px):
        box = np.s_[y * px:(y + h) * px, x * px:(x + w) * px]
        name = f"{x}_{y}"
        quality = {"quality": 92, "method": 6} if picture_path else {"lossless": True}
        Image.fromarray(picture[box]).save(out / f"{name}.webp", exact=True, **quality)
        small = (max(4, round(w * px * NORMAL_SCALE / 4) * 4), max(4, round(h * px * NORMAL_SCALE / 4) * 4))
        Image.fromarray(cv2.resize(relief[box], small, interpolation=cv2.INTER_AREA)).save(out / f"{name}_n.webp", quality=90, method=6)
        written |= {f"{name}.webp", f"{name}_n.webp"}
        listed.append([x, y, w, h])
    if layout.get("lights"):
        Image.fromarray(halo(layout, picture)).save(out / "halo.webp", lossless=True)
        written.add("halo.webp")
    for old in out.glob("*.webp*"):
        if old.name.removesuffix(".import") not in written:
            old.unlink()
    data = ROOT / "data/environment/wall_plates" / f"{level}.json"
    data.parent.mkdir(parents=True, exist_ok=True)
    data.write_text(json.dumps({"source": layout["source"], "props": layout.get("arrangement", ""), "tone": prop_tone(original, level), "cells": listed, "size": [original.shape[1] // px, original.shape[0] // px]}, separators=(",", ":")) + "\n", encoding="utf-8", newline="\n")
    size = sum(f.stat().st_size for f in out.glob("*.webp")) / 1e6
    memory = sum(w * h * px * px * (1 + NORMAL_SCALE ** 2) for _, _, w, h in listed) / 1e6
    print(f"{level}: {len(listed)} 塊，檔案 {size:.1f} MB，全部載入 {memory:.1f} MB（遊戲只留鏡頭附近幾塊）")
    import texture_import
    return texture_import.finish_pipeline(0)


def halo(info: dict, wall: np.ndarray) -> np.ndarray:
    """亮著的窗把旁邊的牆染成什麼顏色：整條牆一張很小的圖，遊戲疊加上去。跨過兩棟房子的交界不會斷，天空不會亮。"""
    px, (height, width) = info["px"], wall.shape[:2]
    lights = np.zeros((height // px, width // px, 3), np.float32)
    for light in info["lights"]:
        x, y, w, h = (round(v) for v in light["rect"])
        glow = np.asarray(Image.open(ROOT / light["texture"].removeprefix("res://")).convert("RGBA").resize((w, h), Image.BOX), np.float32) / 255
        top, left = max(y, 0), max(x, 0)
        part = lights[top:y + h, left:x + w]
        part += (glow[..., :3] * glow[..., 3:])[top - y:top - y + part.shape[0], left - x:left - x + part.shape[1]]
    spread = sum(cv2.GaussianBlur(lights, (0, 0), reach) * strength for reach, strength in HALO_REACH)
    surface = cv2.resize(wall, (width // px, height // px), interpolation=cv2.INTER_AREA).astype(np.float32) / 255
    seen = spread * (0.25 + surface[..., :3]) * surface[..., 3:]  # 淺色的牆比深色的牆吃光
    small = cv2.resize(seen, (width // px // HALO, height // px // HALO), interpolation=cv2.INTER_AREA)
    noise = np.random.default_rng(1).random(small.shape[:2], np.float32)[..., None] - 0.5  # 很暗的漸層只有幾階，撒一點雜訊才不會看到一圈一圈
    return (np.clip(small * 255 + noise * (small > 0.002), 0, 255)).round().astype(np.uint8)


def surround(rgba: np.ndarray) -> np.ndarray:
    """牆的四周：上面是天空、牆腳以下是地面。沒有地面的話模型會自己補一條，整張就往上移。"""
    solid = rgba[..., 3] > 0
    below = np.logical_or.accumulate(solid, axis=0) & ~np.logical_or.accumulate(solid[::-1], axis=0)[::-1]
    around = np.where(below[..., None], np.array(GROUND), np.array(SKY))
    share = rgba[..., 3:] / 255.0
    return rgba[..., :3] * share + around * (1 - share)


def lines(picture: np.ndarray) -> np.ndarray:
    gray = cv2.cvtColor(picture.astype(np.uint8), cv2.COLOR_RGB2GRAY).astype(np.float32)
    return cv2.GaussianBlur(np.hypot(cv2.Sobel(gray, cv2.CV_32F, 1, 0), cv2.Sobel(gray, cv2.CV_32F, 0, 1)), (0, 0), 1.5)


def drift(before: np.ndarray, after: np.ndarray, area: np.ndarray) -> float:
    """線條最多移了多少（貼圖像素）：分成幾塊各量一次，取最大的。"""
    old, new, size, worst = lines(before), lines(after), 320, 0.0
    for y in range(0, before.shape[0] - size + 1, size // 2):
        for x in range(0, before.shape[1] - size + 1, size // 2):
            box = np.s_[y:y + size, x:x + size]
            if area[box].mean() < 0.6:
                continue
            (dx, dy), sure = cv2.phaseCorrelate(old[box], new[box], cv2.createHanningWindow((size, size), cv2.CV_32F))
            if sure > 0.15:
                worst = max(worst, float(np.hypot(dx, dy)))
    return worst


def agree(before: np.ndarray, after: np.ndarray, area: np.ndarray) -> tuple[float, float]:
    """線條和原圖對得上多少（一格一格比，1 是一樣）：中間值，以及對不上的格子占多少。
    整面牆被縮小或往上擠的時候 drift 量不出方向、會說沒有移位，要靠這個擋。對得上的有 0.58 以上，縮小過的都在 0.25 以下。"""
    old, new, size, found = lines(before), lines(after), 160, []
    for y in range(0, before.shape[0] - size + 1, size // 2):
        for x in range(0, before.shape[1] - size + 1, size // 2):
            box = np.s_[y:y + size, x:x + size]
            if area[box].mean() < 0.6 or old[box].std() < max(8, old[box].mean() * 0.35):  # 光禿的磚面整片一樣密（0.25），磚縫不必一塊塊對齊；有窗有門的 0.4 以上
                continue
            a, b = old[box] - old[box].mean(), new[box] - new[box].mean()
            found.append(float((a * b).sum() / np.sqrt((a * a).sum() * (b * b).sum() + 1e-6)))
    return (float(np.median(found)), float(np.mean(np.array(found) < 0.3))) if found else (1.0, 0.0)


def tone(before: np.ndarray, after: np.ndarray, area: np.ndarray) -> float:
    """整塊亮度變了多少。"""
    a, b = (p[area].astype(np.float32).mean() + 8 for p in (before, after))
    return abs(float(np.log(b / a)))


def hue(before: np.ndarray, after: np.ndarray, area: np.ndarray) -> float:
    """整塊的顏色偏了多少（不算變亮變暗）：每個地方要守住自己的顏色。"""
    change = np.log((after[area].astype(np.float32).mean(axis=0) + 8) / (before[area].astype(np.float32).mean(axis=0) + 8))
    return float(np.abs(change - change.mean()).max())


def patch_hue(before: np.ndarray, after: np.ndarray, area: np.ndarray, size: int = 256) -> float:
    """偏得最多的那一格偏了多少。"""
    found = [0.0]
    for y in range(0, area.shape[0] - size + 1, size // 2):
        for x in range(0, area.shape[1] - size + 1, size // 2):
            part = np.s_[y:y + size, x:x + size]
            if area[part].mean() > 0.4:
                found.append(hue(before[part], after[part], area[part]))
    return max(found)


def mend(before: np.ndarray, after: np.ndarray, area: np.ndarray) -> tuple[np.ndarray, float]:
    """把整塊變亮或變暗的地方（窗被畫成門、牆上多一個洞）用原圖補回去，回傳補好的圖和補了多大一塊。
    好的圖最多差 0.35，窗變成門是 0.5 以上。"""
    a, b = (cv2.blur(p.astype(np.float32).mean(axis=2), (48, 48)) + 8 for p in (before, after))
    gap = np.log(b / a)
    gap = np.where(area, np.abs(gap - np.median(gap[area])), 0) if area.any() else np.zeros_like(a)
    found, spots = cv2.connectedComponents((gap > 0.25).astype(np.uint8))
    bad = np.isin(spots, [i for i in range(1, found) if gap[spots == i].max() > 0.4]).astype(np.uint8)
    if not bad.any():
        return after, 0.0
    bad = cv2.dilate(bad, np.ones((81, 81), np.uint8))
    soft = cv2.GaussianBlur(bad.astype(np.float32), (0, 0), 8)[..., None]
    return (after * (1 - soft) + before * soft).round().astype(np.uint8), float(bad[area].mean())


def level_light(before: np.ndarray, after: np.ndarray, area: np.ndarray) -> np.ndarray:
    """一整棟變亮或變暗先拉回原圖的亮度：那是校得回來的，不該被 mend 當成畫錯；窗變成門那種小塊還是看得出來。"""
    broad = lambda p: cv2.GaussianBlur(p.astype(np.float32).mean(axis=2) * area, (0, 0), 60) + 1  # noqa: E731
    gain = np.where(area, np.clip(broad(before) / broad(after), 0.4, 2.5), 1.0)[..., None]
    return np.clip(after * gain, 0, 255).round().astype(np.uint8)


def align(before: np.ndarray, after: np.ndarray, area: np.ndarray) -> np.ndarray:
    """模型常把整張放大或挪動幾個像素：整張對一次位，推回原位。對不起來就原樣交回去，由 drift 決定要不要。"""
    stop = (cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, 80, 1e-5)
    try:
        _, back = cv2.findTransformECC(lines(before), lines(after), np.eye(2, 3, dtype=np.float32), cv2.MOTION_AFFINE, stop, area.astype(np.uint8), 9)
    except cv2.error:
        return after
    moved = cv2.warpAffine(after, back, after.shape[1::-1], flags=cv2.INTER_CUBIC | cv2.WARP_INVERSE_MAP, borderMode=cv2.BORDER_REPLICATE)
    return moved if drift(before, moved, area) < drift(before, after, area) else after


def repaint(prompt: str, name: str, work: Path, view: np.ndarray, mask: np.ndarray, seed: int, plain: np.ndarray | None = None, fine: bool = False) -> np.ndarray | None:
    """plain 是光禿的磚牆：磚縫不必一塊一塊對齊，只看整塊的亮度和有沒有多出東西。fine：整張地圖都是很細的磚，先糊掉磚縫再比門窗和樓層線。
    重畫 mask 白色的部分；門窗移位了就換種子再畫，三次都不行就不採用（回傳 None，那一格留著原圖）。"""
    from comfy_api import qwen
    work.mkdir(exist_ok=True)
    Image.fromarray(view.astype(np.uint8)).save(work / f"{name}_in.png")
    Image.fromarray(mask).save(work / f"{name}_mask.png")
    for turn in range(3):
        result = qwen(prompt, images=[work / f"{name}_in.png"], mask=work / f"{name}_mask.png", resolution=0, seed=seed + turn, steps=25, prefix=f"{name}_s{seed + turn}")
        new = np.asarray(Image.open(result[0]).convert("RGB"))
        fixed = (mask > 0) if plain is None else (mask > 0) & ~plain
        first = drift(view, new, fixed)
        new = align(view, new, fixed) if fixed.any() else new
        moved = drift(view, new, fixed)
        soft = (lambda p: cv2.GaussianBlur(p, (0, 0), 5)) if fine else (lambda p: p)
        same, lost = agree(soft(view), soft(new), fixed)
        shade = tone(view, new, mask > 0)
        toned = keep_tone(new, view, mask > 0)  # 放進遊戲前會校色，校得回來的不算偏
        tint, spot = hue(view, toned, mask > 0), patch_hue(view, toned, mask > 0)
        new, mended = mend(view, level_light(view, new, mask > 0), mask > 0)
        print(f"{name} 種子 {seed + turn}：最多移位 {first:.1f} 像素，推回之後 {moved:.1f}；線條對得上 {same:.2f}，{lost:.0%} 的格子對不上，用原圖補回 {mended:.0%}，亮度差 {shade:.2f}，顏色偏 {tint:.2f}（最多的一格 {spot:.2f}）", flush=True)
        if shade <= TONE and tint <= HUE and spot <= PATCH_HUE and moved <= DRIFT and same >= 0.5 and lost <= 0.1 and mended <= 0.1:
            return new
    print(f"{name}：三個種子都不合格，沒有採用，留著原圖（圖在 OUT_DIR）", flush=True)
    return None


def walls_in(mood: dict, x0: int, x1: int) -> str:
    """這一格裡有哪幾種牆，照左到右說給模型聽。只露出一小條的鄰居不說：說了它的門窗，模型會畫到這一棟上。"""
    return "".join(f"{text} " for a, b, text, *_ in sorted(mood.get("walls", [])) if min(b, x1) - max(a, x0) > min(OVERLAP, (b - a) / 2))


def steps(x0: int, x1: int, tile: int) -> list[int]:
    """起點：每格重疊 OVERLAP，最後一格靠齊尾端。"""
    if x1 - x0 <= tile:
        return [x0]
    found = list(range(x0, x1 - tile, tile - OVERLAP))
    return found + [x1 - tile]


def ramp(done: np.ndarray, x: int = 0, y: int = 0) -> np.ndarray:
    """這一塊（TILE 大小，左上角在 x、y）新畫的佔多少：沒畫過的地方是 1，往已經畫好的那一側慢慢變成 0（任何一邊都可以接）。
    邊緣外面已經畫好的話，靠邊的舊圖也要淡出：補畫一小塊時牆腳曾經留下一條直切（要補的地方別貼著 --area 的邊）。"""
    box = np.s_[y:y + TILE[1], x:x + TILE[0]]
    inside = cv2.distanceTransform(done[box].astype(np.uint8), cv2.DIST_L2, 5) if done[box].any() else np.zeros(done[box].shape, np.float32)
    weight = np.clip(1 - inside / OVERLAP, 0, 1).astype(np.float32)
    height, width = weight.shape
    across, down = np.arange(width)[None] / OVERLAP, np.arange(height)[:, None] / OVERLAP
    for outside, fade in [(done[box[0], x - 1:x], across), (done[box[0], x + width:x + width + 1], across[:, ::-1]), (done[y - 1:y, box[1]], down), (done[y + height:y + height + 1, box[1]], down[::-1])]:
        if outside.size:
            weight = np.where(outside & done[box], np.minimum(weight, fade), weight)  # 還沒畫的一定要用新的
    return weight.astype(np.float32)


def cut_seam(old: np.ndarray, new: np.ndarray, weight: np.ndarray, plain: np.ndarray) -> np.ndarray:
    """光禿的磚牆兩次畫的磚縫對不齊，淡入淡出會看到疊影，模型也會照著畫糊：和左邊畫好的那一塊改成沿著最像的地方切開
    （一列一刀，上下相鄰的列最多差一格）。--area 的右邊停在柱子後面一點，切口就會藏在柱子上。"""
    width = OVERLAP
    # 最後一塊靠齊尾端，重疊會比平常寬：切口落在真正交接的那一段，前面整段都是舊的
    start = min(max(int((weight.max(0) > 0).argmax()) - 1, 0), weight.shape[1] - width)
    band = np.s_[:, start:start + width]
    mixed = (weight[band] < 1) & plain[band]
    if not mixed.any(axis=1).mean() > 0.3:
        return weight
    cost = cv2.blur(np.abs(old[band].astype(np.float32) - new[band]).sum(2), (3, 3))
    cost[~mixed] = 0
    best = cost.copy()
    for y in range(1, len(best)):
        up = np.pad(best[y - 1], 1, constant_values=np.inf)
        best[y] += np.minimum(np.minimum(up[:-2], up[1:-1]), up[2:])
    margin = 8  # 不要貼著邊切
    at, cut = margin + int(best[-1, margin:-margin].argmin()), np.zeros(len(best), int)
    for y in range(len(best) - 1, -1, -1):
        if y < len(best) - 1:
            low = max(at - 1, margin)
            at = low + int(best[y, low:min(at + 2, width - margin)].argmin())
        cut[y] = at
    hard = (np.arange(width)[None] >= cut[:, None]).astype(np.float32)
    found = weight.copy()
    found[band] = np.where(mixed, cv2.GaussianBlur(hard, (0, 0), 1.0), weight[band])
    return found


def areas(wall: np.ndarray, px: int) -> list[list[int]]:
    """整條牆分成幾群相連的房子，各自的範圍（世界像素）；天空不用畫。"""
    small = cv2.resize((wall[..., 3] > 0).astype(np.uint8), None, fx=1 / px, fy=1 / px, interpolation=cv2.INTER_NEAREST)
    _, _, stats, _ = cv2.connectedComponentsWithStats(cv2.dilate(small, np.ones((33, 33), np.uint8)))
    high, wide = small.shape
    found = [[int(x), int(y), min(int(x + w), wide), min(int(y + h), high)] for x, y, w, h, _ in stats[1:]]
    return sorted(found)


def lit(info: dict, shape: tuple[int, int]) -> np.ndarray:
    """會發光的地方（亮著的窗、開著門的房間）：遊戲會把光疊在上面，底下的圖一定要照原樣，不然亮的會是一扇釘死的窗。"""
    px, found = info["px"], np.zeros(shape, bool)
    for light in info["lights"]:
        x, y, w, h = (round(v * px) for v in light["rect"])
        glow = np.asarray(Image.open(ROOT / light["texture"].removeprefix("res://")).convert("RGBA").resize((w, h), Image.BILINEAR), np.float32)
        on = cv2.morphologyEx((glow[..., :3].max(2) * glow[..., 3] / 255 > 10).astype(np.uint8), cv2.MORPH_CLOSE, np.ones((13, 13), np.uint8)) > 0
        top, left = max(y, 0), max(x, 0)
        part = found[top:y + h, left:x + w]
        part |= on[top - y:top - y + part.shape[0], left - x:left - x + part.shape[1]]
    return found


def paint(folder: Path, level: str, area: list[int], seed: int, limit: int, redo: list[int] | None = None) -> int:
    info = json.loads((folder / f"{level}.json").read_text(encoding="utf-8"))
    px = info["px"]
    moods = json.loads(MOODS.read_text(encoding="utf-8"))
    if level not in moods:
        raise SystemExit(f"{MOODS.relative_to(ROOT)} 沒有 {level}：先寫這是什麼地方、什麼氣氛、髒在哪裡")
    source = capture(folder, level)
    finished = folder / f"{level}_painted.png"
    canvas = np.asarray(Image.open(finished).convert("RGBA")).copy() if finished.exists() else source.copy()
    done_path = folder / f"{level}_done.png"
    done = np.asarray(Image.open(done_path)).copy() if done_path.exists() else np.zeros(source.shape[:2], np.uint8)
    if redo:
        left, top, right, bottom = [v * px for v in redo]
        done[top:bottom, left:right] = 0
        canvas[top:bottom, left:right, :3] = source[top:bottom, left:right, :3]
    kept = lit(info, source.shape[:2])
    for a, b in moods[level].get("stays", []):  # 本來就畫好的攤子：不動，旁邊的房子照著它的筆觸畫
        kept[:, a * px:b * px] = True
    canvas[kept, :3] = source[kept, :3]
    made = 0
    x0, y0, x1, y1 = [v * px for v in area]
    for y in steps(y0, max(y1, y0 + TILE[1]), TILE[1]):
        for x in steps(x0, max(x1, x0 + TILE[0]), TILE[0]):
            box = np.s_[y:y + TILE[1], x:x + TILE[0]]
            wall, before = source[box], done[box] > 0
            left = ((wall[..., 3] > 0) & ~before & ~kept[box]).mean()
            if left == 0 or (left < WORTH and not redo):  # 幾乎都是天空：上下左右重疊的那幾塊會畫到
                continue
            if made >= limit:
                print("這次先到這裡")
                return 0
            plain = np.zeros(before.shape, bool)
            for a, b, _, *loose in moods[level].get("walls", []):
                if loose and loose[0]:
                    plain[:, max(a * px - x, 0):max(b * px - x, 0)] = True
            weight = cut_seam(canvas[box][..., :3], wall[..., :3], ramp(done > 0, x, y) * ~kept[box], plain)
            # 重疊區由畫好的慢慢換成原圖：交界太利的話，模型會照著畫出一條直線
            # 整面沒有東西的磚牆不帶隔壁：一格帶一格，磚邊會愈描愈利，五格之後變成黑白碎塊
            fresh = np.where(plain, 1.0, weight)[..., None]
            given = canvas[box][..., :3] * (1 - fresh) + wall[..., :3] * fresh
            view = surround(np.dstack([given, wall[..., 3]]))
            near_wall = cv2.dilate((wall[..., 3] > 0).astype(np.uint8), np.ones((9, 9), np.uint8)) > 0
            name = f"{level}_{x // px}_{y // px}"
            prompt = PROMPT.format(**{**moods[level], "walls": walls_in(moods[level], x // px, (x + TILE[0]) // px)}, foot=NO_FOOT if (wall[-1, :, 3] > 0).mean() > 0.25 else FOOT)
            new = repaint(prompt, name, folder / "tiles", view, (((weight > 0) & near_wall) * 255).astype(np.uint8), seed, plain, moods[level].get("fine_brick", False))
            if new is None:
                continue
            blend = weight[..., None]
            canvas[box][..., :3] = (canvas[box][..., :3] * (1 - blend) + new * blend).round().astype(np.uint8)
            done[box] = 255
            made += 1
            Image.fromarray(canvas).save(finished, compress_level=1)
            Image.fromarray(done).save(done_path)
            print("畫好", name, flush=True)
    return 0


def wash(folder: Path, level: str, area: list[int], seed: int) -> int:
    """光滑的大面板不交給模型（沒有東西可以照著畫，它會自己編出門和磚）：原圖留著，只在橫縫下面加水痕、整面深淺不一。"""
    px = json.loads((folder / f"{level}.json").read_text(encoding="utf-8"))["px"]
    source = capture(folder, level)
    finished, done_path = folder / f"{level}_painted.png", folder / f"{level}_done.png"
    canvas = np.asarray(Image.open(finished).convert("RGBA")).copy() if finished.exists() else source.copy()
    done = np.asarray(Image.open(done_path)).copy() if done_path.exists() else np.zeros(source.shape[:2], np.uint8)
    box = np.s_[area[1] * px:area[3] * px, area[0] * px:area[2] * px]
    mood = json.loads(MOODS.read_text(encoding="utf-8")).get(level, {})
    marks = water_marks(source[box], px, seed, 0.0 if mood.get("dry") else 0.4) * sheets(source[box], px, seed)  # dry：不淋雨、不滴水的地方
    marks = 1 + (marks - 1) * (1 - 0.7 * float(mood.get("lived_in", 0)))  # 有人打理的地方淡一點
    if mood.get("flood"):  # 淹過水的地方：水線離地幾像素
        marks = marks * flood_line(source[box], px, mood["flood"], seed)
    canvas[box][..., :3] = (source[box][..., :3] * marks[..., None]).round().astype(np.uint8)
    if mood.get("damage"):
        slabs = source[..., 3] > 0
        if mood.get("plain"):
            tile = np.asarray(Image.open(ROOT / mood["plain"]["tile"]).convert("RGB"))
            slabs &= wall_damage.slab_columns(straight(load(folder, f"{level}_wall.png")), tile)[None, :] > 0
        canvas[box] = wall_damage.apply(canvas, mood["damage"], slabs, px)[box]
    done[box] = 255
    Image.fromarray(canvas).save(finished, compress_level=1)
    Image.fromarray(done).save(done_path)
    return 0


def seams(line: np.ndarray, px: int) -> list[int]:
    """一排平均亮度裡突然亮或暗一下的位置：面板的接縫。"""
    return [i for i in range(2 * px, len(line) - 2 * px) if abs(line[i] - np.nanmedian(line[i - 2 * px:i + 2 * px + 1])) > 2]


def sheets(wall: np.ndarray, px: int, seed: int) -> np.ndarray:
    """每一張板子深淺差一點，少數幾張是後來換上的、明顯深一階。橫縫很密的（浪板、抽屜）四條縫算一張；直縫每一排自己找，錯縫的磚板才對得上。"""
    light = np.where(wall[..., 3] > 0, wall[..., :3].astype(np.float32).mean(2), np.nan)

    def edges(part: np.ndarray, axis: int) -> list[int]:
        line = np.nan_to_num(np.nanmean(np.where(np.isnan(part).all(axis, keepdims=True), 0, part), axis=axis))
        found = seams(line, px)
        groups = np.split(found, np.flatnonzero(np.diff(found) > 3 * px) + 1) if found else []
        return [int(min(group, key=lambda i: line[i])) for group in groups]  # 縫旁邊有鉚釘、亮邊：取最暗的那條，那才是縫

    rows = edges(light, 1)
    tall = np.diff(rows)  # 照高度加權：牆腳雜物多抓到的幾條細縫不會讓整面大磚被當成抽屜
    rows = [0, *rows[::4 if len(tall) and np.average(tall, weights=tall) < 14 * px else 1], len(light)]
    out, rng = np.ones(wall.shape[:2], np.float32), np.random.default_rng(seed + 7)
    for y0, y1 in zip(rows, rows[1:]):
        columns = [0, *edges(light[y0 + px:y1 - px] if y1 - y0 > 4 * px else light[y0:y1], 0), wall.shape[1]]
        if len(columns) > 2 and np.median(np.diff(columns)) < 10 * px:  # 這麼窄是磚縫，不是板子
            columns = [0, wall.shape[1]]
        for x0, x1 in zip(columns, columns[1:]):
            out[y0:y1, x0:x1] = 0.82 if rng.random() < 0.05 else np.clip(rng.normal(1.0, 0.035), 0.92, 1.06)
    return out


def flood_line(wall: np.ndarray, px: int, high: float, seed: int) -> np.ndarray:
    """淹過水的痕跡：離地 high 像素以下深一階，水線本身再深一點、高低不齊，愈靠地愈髒。"""
    height, width = wall.shape[:2]
    solid = wall[..., 3] > 0
    foot = np.where(solid.any(0), height - 1 - solid[::-1].argmax(0), 0).astype(np.float32)
    foot = np.full(width, np.bincount(foot[foot > 0].astype(int)).argmax(), np.float32)  # 水面是平的：整張地圖照最多牆腳的那個高度
    rng = np.random.default_rng(seed + 13)
    ragged = cv2.GaussianBlur(rng.random((1, width), np.float32), (0, 0), sigmaX=5 * px)[0]
    ragged = (ragged - ragged.mean()) / (ragged.std() + 1e-6) * 1.6 * px
    up = foot[None, :] - np.arange(height, dtype=np.float32)[:, None] + ragged[None, :]
    under = np.clip((high * px - up) / (0.7 * px), 0, 1)
    tide = np.exp(-((up - high * px + 1.5 * px) / (1.3 * px)) ** 2)
    return 1 - under * (0.14 + 0.16 * np.clip(1 - up / (high * px), 0, 1)) - 0.12 * tide


def water_marks(wall: np.ndarray, px: int, seed: int, wet: float = 0.4) -> np.ndarray:
    """每一點乘多少：橫縫往下流的水痕（離縫愈遠愈淡），加上一片一片的深淺。"""
    height, width = wall.shape[:2]
    rows = np.where((wall[..., 3] > 0).any(1), wall[..., :3].astype(np.float32).mean(2).mean(1), np.nan)
    joints = seams(rows, px)
    below = np.full(height, 1e4, np.float32)
    for y in joints:
        below[y:] = np.minimum(below[y:], np.arange(height - y))
    rng = np.random.default_rng(seed)
    noise = lambda wide, tall: cv2.GaussianBlur(rng.random((height, width), np.float32), (0, 0), sigmaX=wide * px, sigmaY=tall * px)  # noqa: E731
    even = lambda a: (a - a.mean()) / (a.std() + 1e-6)  # noqa: E731
    runs = np.clip(even(noise(0.45, 9.0)) * 0.5, 0, 1) * np.clip(even(noise(9.0, 9.0)) * 0.7 + 0.15, 0, 1)
    return np.clip(1 - wet * runs * np.exp(-below / (20.0 * px))[:, None] + even(noise(14.0, 10.0)) * 0.045, 0.55, 1.12)


def carry(folder: Path, level: str, old: Path) -> int:
    source, before = capture(folder, level), capture(old, level)
    if source.shape != before.shape:
        raise SystemExit(f"{level} 的牆從 {before.shape} 變成 {source.shape}，不能沿用")
    kept = lit(json.loads((folder / f"{level}.json").read_text(encoding="utf-8")), source.shape[:2])  # 發光的地方本來就照新的牆，換了不用重畫
    changed = (np.abs(source.astype(np.int16) - before).max(2) > 6) & ~kept
    changed = cv2.dilate(cv2.morphologyEx(changed.astype(np.uint8), cv2.MORPH_OPEN, np.ones((2, 2), np.uint8)), np.ones((25, 25), np.uint8)) > 0
    done = (np.asarray(Image.open(old / f"{level}_done.png")) > 0) & ~changed
    canvas = source.copy()
    old_paint = done & ~kept
    canvas[old_paint, :3] = np.asarray(Image.open(old / f"{level}_painted.png").convert("RGBA"))[old_paint, :3]
    Image.fromarray(canvas).save(folder / f"{level}_painted.png", compress_level=1)
    Image.fromarray((done * 255).astype(np.uint8)).save(folder / f"{level}_done.png")
    print(f"{level}: 變了 {changed.mean():.1%}，沿用 {done.mean():.1%}")
    return 0


def placed(prop: dict, px: int) -> tuple[np.ndarray, int, int]:
    """擺設在畫布上的樣子（貼圖縮到牆的密度）、左上角。"""
    x, y, w, h = prop["rect"]
    size = (max(1, round(w * px)), max(1, round(h * px)))
    path = ROOT / prop["texture"].removeprefix("res://")
    found = cv2.cvtColor(cv2.imread(str(path), cv2.IMREAD_UNCHANGED), cv2.COLOR_BGRA2RGBA)
    picture = Image.fromarray(found).convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")
    picture = np.asarray(picture)
    return (picture[:, ::-1] if prop["flip"] else picture), round(x * px), round(y * px)


def grime(shape: tuple[int, int], px: int, seed: int) -> np.ndarray:
    """往下流的髒污 0～1：直向拉長的雜訊，和牆上的鏽水同一個方向。"""
    rng = np.random.default_rng(seed)
    height, width = shape
    soft = lambda wide, tall: cv2.GaussianBlur(np.tile(rng.random((height, width), np.float32), (3, 3)), (0, 0), sigmaX=wide * px, sigmaY=tall * px)[height:-height, width:-width]  # noqa: E731
    streaks, patches = soft(0.5, 6.0), soft(3.0, 3.0)
    spread = lambda a: np.clip((a - a.mean()) / (a.std() * 2 + 1e-6), 0, 1)  # noqa: E731
    return np.clip(spread(streaks) * 0.7 + spread(patches) * 0.6, 0, 1)


def prop_tone(original: np.ndarray, level: str) -> dict:
    """擺設在遊戲裡要調成什麼樣子（PropNode.set_tone）：最亮的地方壓到這面牆的一倍半左右、顏色留六成、流一點鏽水。
    有人住、有人打理的地方整張少調幾成（wall_moods.json 的 lived_in，0～1）；只有幾件要看得清楚就寫 keep。"""
    solid = original[original[..., 3] == 255][:, :3]
    bright = float(np.percentile(solid @ np.array([0.299, 0.587, 0.114], np.float32), 98))
    mood = json.loads(MOODS.read_text(encoding="utf-8")).get(level, {})
    full = bright * 2.1 / 255
    spare = max(float(mood.get("lived_in", 0.0)), min(1.0 - full, 0.7))  # 牆本來就暗：再壓擺設就看不見了，越暗調得越少
    ease = lambda worn, clean: round(worn + (clean - worn) * spare, 3)  # noqa: E731
    return {"top": max(DIMMEST, ease(full, 1.0)), "colour": ease(0.62, 1.0), "dirt": ease(1.0, 0.0), "keep": mood.get("keep", {})}


def save_grime() -> int:
    """全部擺設共用的鏽水圖（白色，濃淡在透明度）：256 貼圖像素＝64 世界像素，四邊接得起來。"""
    streaks = Image.fromarray((grime((256, 256), 4, 7) * 255).round().astype(np.uint8))
    Image.merge("LA", (Image.new("L", streaks.size, 255), streaks)).save(ROOT / "art/environment/walls/prop_grime.png", optimize=True)
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("job", choices=["cut", "paint", "wash", "grime", "carry"])
    parser.add_argument("folder", type=Path)
    parser.add_argument("level")
    parser.add_argument("--picture", type=Path)
    parser.add_argument("--old", type=Path)
    box = lambda text: [int(v) for v in text.split(",")]  # noqa: E731
    parser.add_argument("--area", type=box)
    parser.add_argument("--redo", type=box, help="這一小塊（世界像素）丟掉重畫，配合 --area 指定用哪一格、--seed 換種子")
    parser.add_argument("--seed", type=int, default=412)
    parser.add_argument("--limit", type=int, default=99)
    args = parser.parse_args()
    if args.job == "cut":
        return cut(args.folder, args.level, args.picture)
    if args.job == "carry":
        return carry(args.folder, args.level, args.old)
    if args.job == "grime":
        return save_grime()
    if args.job == "wash":
        return wash(args.folder, args.level, args.area, args.seed)
    layout = json.loads((args.folder / f"{args.level}.json").read_text(encoding="utf-8"))
    for area in [args.area] if args.area else areas(load(args.folder, f"{args.level}_wall.png"), layout["px"]):
        paint(args.folder, args.level, area, args.seed, args.limit, args.redo)
    return 0


if __name__ == "__main__":
    sys.exit(main())
