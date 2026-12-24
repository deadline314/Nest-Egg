"""整條背牆重畫成一張、切塊放回關卡（BG-156）。

  先在遊戲裡擷取（要顯示卡，見 tools/scenarios/wall_plate_scenario.gd）：
    godot --path . res://tools/screenshot.tscn -- --out=<資料夾> --scenario=wall_plate --level=ch1_street
  python tools/assets/wall_plate.py cut   <資料夾> ch1_street [--picture <重畫好的長圖>]
      切塊寫進 art/environment/walls/<關卡>/ 與 data/environment/wall_plates/<關卡>.json；不給 --picture 就放原圖（前後應該一樣）
  python tools/assets/wall_plate.py paint <資料夾> ch1_street --area x0,y0,x1,y1
      用 ComfyUI 一格一格重畫（世界像素的範圍），成品 <關卡>_painted.png；每一格都帶著隔壁已經畫好的一截，接縫不會斷。
      顯示卡的鎖由 comfy_api 自己拿，不要再包 gpu_lock。

  python tools/assets/wall_plate.py props <資料夾> ch1_street --area x0,y0,x1,y1
      把這個範圍裡的擺設放在畫好的牆前面，同一個畫法重畫，再照原本的輪廓切成這一關自己的擺設圖（art/environment/walls/<關卡>/props/）。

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
Image.MAX_IMAGE_PIXELS = None
CELL = (320, 256)  # 一塊的世界像素
NORMAL_SCALE = 0.5
TILE = (1280, 832)  # 一次重畫的貼圖像素（要是 32 的倍數）
OVERLAP = 192
PROMPT = (
    "Repaint this wall of buildings from a side-scrolling game as ONE single hand-painted picture made by one artist in one sitting. "
    "Keep the exact composition: every building, wall edge, window, door, shutter, pipe, ledge, broken plaster patch and roof line stays in the same place, "
    "same size and same shape, flat side view, no perspective change. "
    "Cold, gritty, realistic cyberpunk harbour street, dark inked cel-shaded style, same muted colours and the same darkness as the input. "
    "Identical line weight and brushwork everywhere. Dirt, damp streaks, soot and rust run continuously across the joints between buildings, "
    "so that no straight vertical seam is left between two buildings; a few thin cables and brackets cross from one building to the next. "
    "Flat, even, shadowless light: no lamp glow, no light beams, no lit windows, no rain, no fog, no highlights from lamps. "
    "The plain dark blue area is empty sky and the plain dark strip at the bottom is the ground: leave both exactly as they are. "
    "Blank walls, no text, no letters, no numbers, no signs, no posters, no people, no animals, no added objects.")
PROPS_PROMPT = (
    "Repaint only the free-standing objects in front of this wall so that they look painted by the same artist, in the same sitting, as the wall behind them. "
    "Keep every object exactly in the same place, same size, same outline, same parts and same function, flat side view. "
    "Same line weight, same brushwork, same amount of small detail, same muted cold colours, dirt, rust and damp as the wall. "
    "Flat, even, shadowless light: no lamp glow, no light beams, no highlights from lamps, no rain, no fog. "
    "Blank surfaces: no text, no letters, no numbers, no logos. No people, no animals, no added objects.")
SKY = (24, 32, 48)
GROUND = (30, 30, 34)
DRIFT = 2.0  # 重畫後門窗最多可以移幾個貼圖像素（半個世界像素）


def load(folder: Path, name: str) -> np.ndarray:
    return np.asarray(Image.open(folder / name).convert("RGBA"))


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


def normals(folder: Path, level: str, picture: np.ndarray, repainted: bool) -> np.ndarray:
    """原本立面的法線打底（門窗、窗台的立體不變），重畫的圖再加上筆觸的細凹凸。"""
    raw = straight(load(folder, f"{level}_wall_n.png"))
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
    original = straight(load(folder, f"{level}_wall.png"))
    picture = original
    if picture_path:
        picture = np.asarray(Image.open(picture_path).convert("RGBA")).copy()
        if picture.shape != original.shape:
            raise SystemExit(f"{picture_path} 是 {picture.shape}，擷取是 {original.shape}，不能放回去")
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
    for old in out.glob("*.webp*"):
        if old.name.removesuffix(".import") not in written:
            old.unlink()
    data = ROOT / "data/environment/wall_plates" / f"{level}.json"
    data.parent.mkdir(parents=True, exist_ok=True)
    data.write_text(json.dumps({"source": layout["source"], "cells": listed}, separators=(",", ":")) + "\n", encoding="utf-8", newline="\n")
    size = sum(f.stat().st_size for f in out.glob("*.webp")) / 1e6
    memory = sum(w * h * px * px * (1 + NORMAL_SCALE ** 2) for _, _, w, h in listed) / 1e6
    print(f"{level}: {len(listed)} 塊，檔案 {size:.1f} MB，全部載入 {memory:.1f} MB（遊戲只留鏡頭附近幾塊）")
    import texture_import
    return texture_import.finish_pipeline(0)


def surround(rgba: np.ndarray) -> np.ndarray:
    """牆的四周：上面是天空、牆腳以下是地面。沒有地面的話模型會自己補一條，整張就往上移。"""
    solid = rgba[..., 3] > 0
    below = np.logical_or.accumulate(solid, axis=0) & ~np.logical_or.accumulate(solid[::-1], axis=0)[::-1]
    around = np.where(below[..., None], np.array(GROUND), np.array(SKY))
    share = rgba[..., 3:] / 255.0
    return rgba[..., :3] * share + around * (1 - share)


def drift(before: np.ndarray, after: np.ndarray, area: np.ndarray) -> float:
    """線條最多移了多少（貼圖像素）：分成幾塊各量一次，取最大的。"""
    def lines(picture: np.ndarray) -> np.ndarray:
        gray = cv2.cvtColor(picture.astype(np.uint8), cv2.COLOR_RGB2GRAY).astype(np.float32)
        return cv2.GaussianBlur(np.hypot(cv2.Sobel(gray, cv2.CV_32F, 1, 0), cv2.Sobel(gray, cv2.CV_32F, 0, 1)), (0, 0), 1.5)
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


def repaint(prompt: str, name: str, work: Path, view: np.ndarray, mask: np.ndarray, seed: int) -> np.ndarray:
    """重畫 mask 白色的部分；門窗移位了就換種子再畫，三次都不行就停下來。"""
    from comfy_api import qwen
    work.mkdir(exist_ok=True)
    Image.fromarray(view.astype(np.uint8)).save(work / f"{name}_in.png")
    Image.fromarray(mask).save(work / f"{name}_mask.png")
    for turn in range(3):
        result = qwen(prompt, images=[work / f"{name}_in.png"], mask=work / f"{name}_mask.png", resolution=0, seed=seed + turn, steps=25, prefix=f"{name}_s{seed + turn}")
        new = np.asarray(Image.open(result[0]).convert("RGB"))
        moved = drift(view, new, mask > 0)
        print(f"{name} 種子 {seed + turn}：最多移位 {moved:.1f} 像素", flush=True)
        if moved <= DRIFT:
            return new
    raise SystemExit(f"{name}：三個種子都移位，沒有採用（圖在 OUT_DIR）")


def steps(x0: int, x1: int, tile: int) -> list[int]:
    """起點：每格重疊 OVERLAP，最後一格靠齊尾端。"""
    if x1 - x0 <= tile:
        return [x0]
    found = list(range(x0, x1 - tile, tile - OVERLAP))
    return found + [x1 - tile]


def ramp(height: int, width: int, left: bool, top: bool) -> np.ndarray:
    """新的一格蓋上去的份量：碰到已經畫好的那幾邊，在重疊的中段由 0 漸變到 1。"""
    weight = np.ones((height, width), np.float32)
    edge = np.clip((np.arange(max(height, width), dtype=np.float32) - OVERLAP * 0.5) / (OVERLAP * 0.4), 0, 1)
    if left:
        weight = np.minimum(weight, edge[None, :width])
    if top:
        weight = np.minimum(weight, edge[:height, None])
    return weight


def paint(folder: Path, level: str, area: list[int], seed: int, limit: int) -> int:
    px = json.loads((folder / f"{level}.json").read_text(encoding="utf-8"))["px"]
    source = straight(load(folder, f"{level}_wall.png"))
    finished = folder / f"{level}_painted.png"
    canvas = np.asarray(Image.open(finished).convert("RGBA")).copy() if finished.exists() else source.copy()
    done_path = folder / f"{level}_done.png"
    done = np.asarray(Image.open(done_path)).copy() if done_path.exists() else np.zeros(source.shape[:2], np.uint8)
    x0, y0, x1, y1 = [v * px for v in area]
    made = 0
    for y in steps(y0, max(y1, y0 + TILE[1]), TILE[1]):
        for x in steps(x0, max(x1, x0 + TILE[0]), TILE[0]):
            box = np.s_[y:y + TILE[1], x:x + TILE[0]]
            wall, before = source[box], done[box] > 0
            if before.all() or not (wall[..., 3] > 0).any():
                continue
            if made >= limit:
                print("這次先到這裡")
                return 0
            view = surround(np.dstack([canvas[box][..., :3], wall[..., 3]]))
            left, top = bool(before[:, :8].any()), bool(before[:8].any())
            weight = ramp(*before.shape, left, top)
            near_wall = cv2.dilate((wall[..., 3] > 0).astype(np.uint8), np.ones((9, 9), np.uint8)) > 0
            name = f"{level}_{x // px}_{y // px}"
            new = repaint(PROMPT, name, folder / "tiles", view, (((weight > 0) & near_wall) * 255).astype(np.uint8), seed).astype(np.float32)
            blend = weight[..., None]
            canvas[box][..., :3] = (canvas[box][..., :3] * (1 - blend) + new * blend).round().astype(np.uint8)
            done[box] = 255
            made += 1
            Image.fromarray(canvas).save(finished, compress_level=1)
            Image.fromarray(done).save(done_path)
            print("畫好", name, flush=True)
    return 0


def placed(prop: dict, px: int) -> tuple[np.ndarray, np.ndarray | None, int, int]:
    """擺設在畫布上的樣子（貼圖縮到牆的密度）、它的法線、左上角。"""
    x, y, w, h = prop["rect"]
    size = (max(1, round(w * px)), max(1, round(h * px)))
    path = ROOT / prop["texture"].removeprefix("res://")
    found = [cv2.cvtColor(cv2.imread(str(p), cv2.IMREAD_UNCHANGED), cv2.COLOR_BGRA2RGBA) if p.exists() else None
             for p in (path, path.with_name(path.stem + "_n" + path.suffix))]
    picture = Image.fromarray(found[0]).convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")
    relief = np.asarray(Image.fromarray(found[1]).convert("RGB").resize(size, Image.LANCZOS)) if found[1] is not None else None
    picture = np.asarray(picture)
    return (picture[:, ::-1] if prop["flip"] else picture), relief, round(x * px), round(y * px)


def paint_props(folder: Path, level: str, area: list[int], seed: int) -> int:
    layout = json.loads((folder / f"{level}.json").read_text(encoding="utf-8"))
    px = layout["px"]
    wall = np.asarray(Image.open(folder / f"{level}_painted.png").convert("RGBA"))
    out = ROOT / "art/environment/walls" / level / "props"
    out.mkdir(parents=True, exist_ok=True)
    waiting = []
    for prop in layout["props"]:
        x, y, w, h = prop["rect"]
        name = prop["texture"].rsplit("/", 1)[-1]
        inside = area[0] <= x and x + w <= area[2] and area[1] <= y and y + h <= area[3]
        if inside and prop["texture"].endswith(".png") and h >= 8 and w * px <= TILE[0] - 64 and h * px <= TILE[1] - 64 and name not in [n for n, _ in waiting]:
            waiting.append((name, prop))
    turn = 0
    while waiting:
        # 一次放得進一格、彼此不重疊的一起畫
        first = waiting[0][1]["rect"]
        limit_x, limit_y = wall.shape[1] - TILE[0], wall.shape[0] - TILE[1]
        x0 = int(np.clip(round(first[0] * px) - 32, 0, limit_x))
        y0 = int(np.clip(round((first[1] + first[3]) * px) - TILE[1] + 32, 0, limit_y))
        box = np.s_[y0:y0 + TILE[1], x0:x0 + TILE[0]]
        view = surround(wall[box])
        mask = np.zeros(TILE[::-1], np.uint8)
        here, later = [], []
        for name, prop in waiting:
            art, relief, x, y = placed(prop, px)
            spot = np.s_[y - y0:y - y0 + art.shape[0], x - x0:x - x0 + art.shape[1]]
            if x < x0 or y < y0 or mask[spot].shape != art.shape[:2] or mask[spot].any():
                later.append((name, prop))
                continue
            share = art[..., 3:] / 255.0
            view[spot] = view[spot] * (1 - share) + art[..., :3] * share
            mask[spot] = np.maximum(mask[spot], ((art[..., 3] > 8) * 255).astype(np.uint8))
            here.append((name, prop, art, relief, spot))
        mask = cv2.dilate(mask, np.ones((9, 9), np.uint8))
        tag = f"{level}_props_{area[0]}_{turn}"
        new = repaint(PROPS_PROMPT, tag, folder / "tiles", view, mask, seed)
        for name, prop, art, relief, spot in here:
            picture = bleed(np.dstack([new[spot], art[..., 3]]))
            if prop["flip"]:
                picture = picture[:, ::-1]
            Image.fromarray(picture).save(out / name)
            if relief is not None:
                Image.fromarray(relief).save(out / name.replace(".png", "_n.png"))
            print("換好", name, flush=True)
        waiting, turn = later, turn + 1
    import texture_import
    return texture_import.finish_pipeline(0)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("job", choices=["cut", "paint", "props"])
    parser.add_argument("folder", type=Path)
    parser.add_argument("level")
    parser.add_argument("--picture", type=Path)
    parser.add_argument("--area", type=lambda text: [int(v) for v in text.split(",")])
    parser.add_argument("--seed", type=int, default=412)
    parser.add_argument("--limit", type=int, default=99)
    args = parser.parse_args()
    if args.job == "cut":
        return cut(args.folder, args.level, args.picture)
    if args.job == "props":
        return paint_props(args.folder, args.level, args.area, args.seed)
    return paint(args.folder, args.level, args.area, args.seed, args.limit)


if __name__ == "__main__":
    sys.exit(main())
