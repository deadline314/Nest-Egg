"""把部件貼圖上的假字清掉（BG-139）：用 Qwen 的遮罩編輯在原圖上只改字的範圍，遮罩外逐位元組不變。

用法（ComfyUI 的 Python，GPU 鎖由 comfy_api 自己拿，不要再包 gpu_lock）：
    COMFYUI_DIR=D:/ComfyUI D:/ComfyUI/.venv/Scripts/python.exe tools/assets/clean_art_text.py <貼圖 id> [更多 id…] [--step 名稱] [--preview 資料夾]

配方：assets_src/pipeline/text_cleanup.json。每張貼圖記原圖的雜湊與所在的 commit（原圖從 git 取，不另存一份），
steps 依序做：polys 是貼圖座標，加上 seed、prompt（模型重畫）、
copy_from（平整的面，從同一張圖搬）、
smooth（素面上的小字，用周圍的顏色補平）、fill（小牌子整塊塗成牌子自己的底色）、scribble（紙上的字換成不成字的筆劃）、strokes（清乾淨的紙上照原來的行補淡線）、neon（霓虹字改幾劃）或 paint（噴漆、罐子、洗淡的墨、去背，見 repaint.py）；做完把遮罩、模型輸出與結果的雜湊寫回 record。
--preview 只把結果放進資料夾，不寫貼圖；--step 做到那一步為止（一次看一張）。
法線照原本的產生方式（配方的 profile，沒寫是 pillow）重算，只換掉有變的像素；normal_of 是和另一張共用法線；
unlit 把同一塊自發光關掉（原本的漆或章會發光，清掉之後不該還亮著）；
只換顏色的配方（全部是 regrade 或 rim）法線照用原本的；同一張圖之後又要修，另開一筆，source_commit 寫已經修過的那個 commit；
normal_drift 給當時參數略有不同的舊法線，只加上前後的差；遮罩壓到自發光就停下來（glow_kept：只清掉霓虹燈後面那層霧，光本來就該留著，不用停）。
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import os
import subprocess
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
GLOW_FLOOR = 16  # 自發光的模糊邊（透明度 16/255 以下）看不見，不算壓到
RECIPES = ROOT / "assets_src/pipeline/text_cleanup.json"
sys.path[:0] = [str(ROOT / "tools/comfyui"), str(ROOT / "tools/assets")]

import repaint  # noqa: E402


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def committed(entry: dict, path: Path) -> bytes:
    return subprocess.run(["git", "show", f"{entry['source_commit']}:{path.relative_to(ROOT).as_posix()}"], cwd=ROOT, check=True,
                          capture_output=True).stdout


def source_bytes(entry: dict) -> bytes:
    """修之前的貼圖：工作目錄的檔案已經換掉就從 git 取；雜湊不符就停。"""
    data = (ROOT / entry["texture"]).read_bytes()
    if sha(data) != entry["source_sha256"]:
        data = committed(entry, ROOT / entry["texture"])
    if sha(data) != entry["source_sha256"]:
        raise SystemExit(f"[text_cleanup] {entry['texture']}: source_sha256 matches neither the file nor {entry['source_commit']}")
    return data


def rgba(data: bytes) -> np.ndarray:
    return np.array(Image.open(io.BytesIO(data)).convert("RGBA"))


def area_of(polys: list, shape: tuple[int, int], scale: int = 1) -> np.ndarray:
    drawn = np.zeros(shape, np.uint8)
    for poly in polys:
        cv2.fillPoly(drawn, [np.array(poly, np.int32) * scale], 1)
    return drawn > 0


def edit(picture: np.ndarray, step: dict, scale: int, name: str, work: Path) -> np.ndarray:
    """放大、補到 32 的倍數、只重畫遮罩，再縮回原尺寸貼進遮罩；原圖的透明度不動。"""
    from comfy_api import paste_masked, qwen
    h, w = picture.shape[:2]
    big = Image.fromarray(picture).resize((w * scale, h * scale), Image.LANCZOS)
    size = tuple((side + 31) // 32 * 32 for side in big.size)
    canvas = Image.new("RGBA", size, (0, 0, 0, 0))
    canvas.paste(big, (0, 0))
    work.mkdir(parents=True, exist_ok=True)
    reference, mask = work / f"{name}_ref.png", work / f"{name}_mask.png"
    canvas.save(reference)
    Image.fromarray(area_of(step["polys"], size[::-1], scale).astype(np.uint8) * 255).save(mask)
    made = Path(qwen("This is an RGBA image with transparency. " + step["prompt"] + " No text, no letters, no characters anywhere in the changed area."
                     " The image has alpha channel and the background is transparent.",
                     images=[str(reference)], mask=str(mask), seed=step["seed"], prefix=f"text_{name}", resolution=0)[0])
    raw = Image.open(made).convert("RGBA")
    if raw.size != size:
        raise SystemExit(f"[text_cleanup] {name}: model returned {raw.size}, expected {size}")
    small = np.array(raw.crop((0, 0, w * scale, h * scale)).resize((w, h), Image.LANCZOS))
    small[..., 3] = picture[..., 3]
    result = paste_masked(picture, small, area_of(step["polys"], (h, w)))
    step["record"] = {"mask_sha256": sha(mask.read_bytes()), "raw_sha256": sha(made.read_bytes()), "pixels_sha256": sha(result.tobytes())}
    return result


def copy(picture: np.ndarray, step: dict, channels: int) -> np.ndarray:
    """平整的面不用模型：從同一張圖旁邊乾淨的地方，照 copy_from 的位移搬過來。"""
    dx, dy = step["copy_from"]
    area = area_of(step["polys"], picture.shape[:2])
    ys, xs = np.nonzero(area)
    if min(ys.min() + dy, xs.min() + dx) < 0 or ys.max() + dy >= picture.shape[0] or xs.max() + dx >= picture.shape[1]:
        raise SystemExit(f"[text_cleanup] {step['name']}: copy_from {step['copy_from']} reaches outside the picture")
    if area[ys + dy, xs + dx].any():
        raise SystemExit(f"[text_cleanup] {step['name']}: copy_from {step['copy_from']} reads from the area being cleaned")
    result = picture.copy()
    result[ys, xs, :channels] = picture[ys + dy, xs + dx, :channels]
    step["record"] = {"pixels_sha256": sha(result.tobytes())}
    return result


def smooth(picture: np.ndarray, step: dict) -> np.ndarray:
    """十幾像素高的素面小字：用範圍外的顏色往內補平。大塊或有紋理的面用模型。
    across：鐵捲門這種一條一條的橫紋，每一橫排用左右兩端的顏色接起來，橫紋不會糊掉；
    寫 "down" 就改成每一直排用上下兩端接（直的燈箱、有上下漸層的面）。
    ink：只補範圍裡比四周深（"dark"）或亮（"light"）的筆畫，紙的皺褶與撕邊留著。"""
    area = area_of(step["polys"], picture.shape[:2])
    if step.get("ink"):
        grey = cv2.cvtColor(np.ascontiguousarray(picture[..., :3]), cv2.COLOR_RGB2GRAY).astype(int)
        lift = (grey - cv2.medianBlur(grey.astype(np.uint8), 11).astype(int)) * (1 if step["ink"] == "light" else -1)
        area &= cv2.dilate((area & (lift > step.get("lift", 14))).astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
    result = picture.copy()
    if step.get("across"):
        down = step["across"] == "down"
        source, hole = (picture.swapaxes(0, 1), area.T) if down else (picture, area)
        target = result.swapaxes(0, 1) if down else result
        for line in np.nonzero(hole.any(axis=1))[0]:
            places = np.nonzero(hole[line])[0]
            for run in np.split(places, np.nonzero(np.diff(places) > 1)[0] + 1):
                first, last = (np.median(source[line, max(at, 0):at + 4, :3], axis=0) for at in (run[0] - 4, run[-1] + 1))
                blend = ((run - run[0] + 1) / (len(run) + 1))[:, None]
                target[line, run, :3] = (first * (1 - blend) + last * blend).round()
    else:
        filled = cv2.inpaint(np.ascontiguousarray(picture[..., :3]), area.astype(np.uint8), 3, cv2.INPAINT_TELEA)
        result[area, :3] = filled[area]
    step["record"] = {"pixels_sha256": sha(result.tobytes())}
    return result


def fill(picture: np.ndarray, step: dict) -> np.ndarray:
    """幾像素高的牌子、吊牌：每個範圍塗成自己的底色。fill 是亮度的百分位：75 取最亮的四分之一（淺底深字），25 取最暗的四分之一（深底亮字）。"""
    result = picture.copy()
    grey = cv2.cvtColor(np.ascontiguousarray(picture[..., :3]), cv2.COLOR_RGB2GRAY)
    for poly in step["polys"]:
        area = area_of([poly], picture.shape[:2])
        shade = np.percentile(grey[area], step["fill"])
        base = area & (grey >= shade if step["fill"] >= 50 else grey <= shade)
        result[area, :3] = np.median(picture[base][:, :3], axis=0).round()
    step["record"] = {"pixels_sha256": sha(result.tobytes())}
    return result


def rub_out(rgb: np.ndarray, erase: np.ndarray, keep: np.ndarray, light: bool) -> np.ndarray:
    """擦回紙色：每一直排用上下兩端的平均補；兩端差太多（有一端還是墨或影子）就用比較亮的那端（亮字用比較暗的）。書溝、直的陰影邊與格線不會被抹糊。"""
    result = rgb.copy()
    for x in np.nonzero(erase.any(axis=0))[0]:
        rows = np.nonzero(erase[:, x])[0]
        for run in np.split(rows, np.nonzero(np.diff(rows) > 1)[0] + 1):
            ends = []
            for y, away in ((run[0] - 1, -1), (run[-1] + 1, 1)):
                while 0 <= y < rgb.shape[0] and (keep[y, x] or erase[y, x]):
                    y += away
                if 0 <= y < rgb.shape[0]:
                    ends.append(rgb[y, x])
            ends.sort(key=lambda colour: int(colour.astype(int).sum()), reverse=light)
            close = int(np.abs(ends[0].astype(int) - ends[-1]).max()) <= 12
            result[run, x] = np.mean(ends, axis=0) if close else ends[-1]
    return result


def pen(points: np.ndarray, width: float, shape: tuple[int, int]) -> np.ndarray:
    """沿著一串點畫一筆，回傳每個像素的濃淡（0～1）；放大八倍畫再縮回來，邊緣才平順。"""
    page = np.zeros((shape[0] * 8, shape[1] * 8), np.uint8)
    cv2.polylines(page, [(points * 8).round().astype(np.int32)], False, 255, max(6, round(width * 8)), cv2.LINE_AA)
    return cv2.resize(page, shape[::-1], interpolation=cv2.INTER_AREA).astype(np.float32) / 255.0


def strokes(picture: np.ndarray, step: dict) -> np.ndarray:
    """清乾淨之後變空的紙：照原來的行，補上不成字的淡線。lines 是每一段的起訖點，直的、斜的都可以；width 是粗細，strength 是濃淡，wave 是起伏的幅度。"""
    options = {"width": 1.0, "strength": 0.5, "wave": 0.4, **step["strokes"]}
    soft = np.zeros(picture.shape[:2], np.float32)
    for x0, y0, x1, y1 in options["lines"]:
        length = float(np.hypot(x1 - x0, y1 - y0))
        if length < 1.0:
            raise SystemExit(f"[text_cleanup] {step['name']}: line {[x0, y0, x1, y1]} has no length")
        along = np.arange(0.0, length + 0.5, 0.5)
        wave = (np.sin(along * 0.83 + x0) + 0.7 * np.sin(along * 1.47 + y0) + 0.8 * np.sin(along * 0.31 + x1)) * options["wave"]
        ux, uy = (x1 - x0) / length, (y1 - y0) / length
        points = np.stack([x0 + ux * along - uy * wave, y0 + uy * along + ux * wave], axis=1)
        soft = np.maximum(soft, pen(points, options["width"], soft.shape))
    soft = (soft * options["strength"])[..., None]
    result = picture.copy()
    result[..., :3] = (picture[..., :3] * (1 - soft) + np.array(options["colour"], np.float32) * soft + 0.5).clip(0, 255).astype(np.uint8)
    step["record"] = {"pixels_sha256": sha(result.tobytes())}
    return result


def scribble(picture: np.ndarray, step: dict) -> np.ndarray:
    """紙上的假字換成不成字的筆劃：找出範圍裡的墨跡，照字距併成一段一段，擦回紙色，再用同樣的墨色畫一條一樣長的線。

    ink：比旁邊的紙暗多少才算墨跡；gap：相隔幾像素以內併成同一段；細長的格線（line 像素以上）留著不擦；
    reach：比筆劃寬、比陰影窄的尺寸，大片的影子不算墨跡；least：少於幾像素的碎點只擦不畫；edge：擦的範圍比墨跡寬多少（3＝左右各一像素，字旁邊有白邊用 5）；
    light：深色底上的亮字；neutral：只認沒有顏色的墨，紅筆圈留著；flat：整張紙同一個顏色時直接補紙色（上緣有反光、旁邊有東西壓著時用）。
    """
    options = {"ink": 24, "gap": 3, "line": 13, "reach": 7, "least": 4, "edge": 3, "light": False, "neutral": False, "flat": False, "strength": 0.8, **step["scribble"]}
    area = area_of(step["polys"], picture.shape[:2])
    rgb = np.ascontiguousarray(picture[..., :3])
    grey = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
    reach = options["reach"]
    shape = cv2.MORPH_TOPHAT if options["light"] else cv2.MORPH_BLACKHAT
    stands_out = cv2.morphologyEx(grey, shape, np.ones((reach, reach), np.uint8))
    keep = np.zeros_like(area)
    if options["neutral"]:  # 紅筆：比這張紙平均再紅一點的像素，不算墨也不擦
        red = rgb[..., 0].astype(int) - rgb[..., 1]
        keep = red > np.median(red[area]) + 12
        area = area & ~keep
    ink = ((stands_out > options["ink"]) & area).astype(np.uint8)
    for kernel in ((1, options["line"]), (options["line"], 1)):
        ink &= 1 - cv2.morphologyEx(ink, cv2.MORPH_OPEN, np.ones(kernel, np.uint8))
    joined = cv2.dilate(ink, np.ones((1, 2 * options["gap"] + 1), np.uint8)) & area.astype(np.uint8)
    count, labels, stats, _ = cv2.connectedComponentsWithStats(joined, connectivity=8)
    words = [i for i in range(1, count) if int(ink[labels == i].sum()) >= options["least"]]
    erase = area & (cv2.dilate(ink, np.ones((options["edge"], options["edge"]), np.uint8)) > 0)  # 沒併成一段的碎點也擦掉
    if options["flat"]:
        rubbed = rgb.copy()
        rubbed[erase] = np.median(rgb[area & ~erase], axis=0)
    else:
        rubbed = rub_out(rgb, erase, keep, options["light"])
    soft, colour = np.zeros(area.shape, np.float32), rubbed.astype(np.float32)
    for i in words:
        ys, xs = np.nonzero((labels == i) & (ink > 0))
        shade = np.percentile(rgb[ys, xs], 75 if options["light"] else 25, axis=0)
        x0, x1, middle, height = xs.min(), xs.max(), (ys.min() + ys.max()) / 2.0, ys.max() - ys.min() + 1
        spine = [ys[np.abs(xs - x) <= 6].mean() if (np.abs(xs - x) <= 6).any() else middle for x in np.arange(x0, x1 + 1)]
        spine = cv2.blur(np.array(spine, np.float32).reshape(1, -1), (15, 1), borderType=cv2.BORDER_REPLICATE).ravel()
        along = np.arange(x1 - x0 + 1)
        wave = (np.sin(along * 0.83 + x0) + 0.7 * np.sin(along * 1.47 + ys.min()) + 0.8 * np.sin(along * 0.31 + x1)) * min(height * 0.045, 0.45)
        points = np.stack([np.arange(x0, x1 + 1) + 0.5, spine + wave + 0.5], axis=1)
        stroke = pen(points, height * 0.12, area.shape)
        new = stroke > soft
        soft[new], colour[new] = stroke[new], shade
    soft = (soft * options["strength"] * area)[..., None]
    result = picture.copy()
    result[..., :3] = (rubbed * (1 - soft) + colour * soft + 0.5).clip(0, 255).astype(np.uint8)
    result[~area] = picture[~area]
    step["record"] = {"words": len(words), "pixels_sha256": sha(result.tobytes())}
    return result


def neon(layers: list[np.ndarray], step: dict) -> list[np.ndarray]:
    """霓虹字改幾劃：從同一塊招牌的燈管量出「離燈管邊緣多遠是什麼顏色」，照新的筆劃重畫 polys 裡面。

    layers 是貼圖與自發光，兩張用同一份距離各量各的；learn 是拿來量的方框；core 是燈管芯的顏色下限（紅、綠）與上限（藍）。
    """
    options = step["neon"]
    red, green, blue = (layers[0][..., i] for i in range(3))
    core = (red > options["core"][0]) & (green > options["core"][1]) & (blue < options["core"][2])
    area = area_of(step["polys"], core.shape)

    def inside(tubes: np.ndarray) -> np.ndarray:  # 燈管裡是正的，外面是負的，邊緣是 0
        within, outside = (cv2.distanceTransform(part.astype(np.uint8), cv2.DIST_L2, 5) for part in (tubes, ~tubes))
        return np.where(tubes, within - 0.5, 0.5 - outside)
    x0, y0, x1, y1 = options["learn"]
    known = inside(core)[y0:y1, x0:x1]
    new = np.full(core.shape, -99.0, np.float32)
    ys, xs = np.mgrid[:core.shape[0], :core.shape[1]].astype(np.float32) + 0.5
    for stroke in options["strokes"]:
        for (ax, ay), (bx, by) in zip(stroke[:-1], stroke[1:]):
            along = np.clip(((xs - ax) * (bx - ax) + (ys - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2), 0.0, 1.0)
            new = np.maximum(new, options["width"] / 2.0 - np.hypot(xs - ax - along * (bx - ax), ys - ay - along * (by - ay)))
    distance = np.maximum(new, inside(core & ~area))
    blend = np.clip((np.maximum(distance, inside(core)) + 6.0) / 3.0, 0.0, 1.0)  # 離新舊燈管都遠的地方留原來的，範圍邊緣看不出接縫
    marks = np.arange(-6.0, 3.1, 0.5)
    result = []
    for layer in layers:
        samples = layer[y0:y1, x0:x1].astype(np.float32)
        near = [np.abs(known - mark) <= 0.5 for mark in marks]
        used = [i for i, pick in enumerate(near) if pick.sum() >= 8]
        table = np.array([np.median(samples[near[i]], axis=0) for i in used])
        drawn = layer.copy()
        for channel in range(4):
            lit = np.interp(distance[area], marks[used], table[:, channel])
            drawn[area, channel] = (lit * blend[area] + layer[area, channel] * (1.0 - blend[area])).round()
        result.append(drawn)
    result[0][..., 3] = layers[0][..., 3]
    step["record"] = {"pixels_sha256": [sha(layer.tobytes()) for layer in result]}
    return result


def rebuilt_normal(before: np.ndarray, after: np.ndarray, stored: np.ndarray, label: str, profile: str,
                   drift: bool = False) -> np.ndarray:
    from qwen_matte import normal_map

    def build(picture: np.ndarray) -> np.ndarray:
        return (normal_map(picture.astype(np.float32) / 255.0, profile=profile) * 255.0 + 0.5).clip(0, 255).astype(np.uint8)
    old, new = build(before), build(after)
    solid = before[..., 3] > 127
    if drift:  # 當時的參數和現在差一點：只把前後的差加到原本的法線上
        if np.median(np.abs(old[solid].astype(int) - stored[solid])) > 6:
            raise SystemExit(f"[text_cleanup] {label}: the stored normal map is too far from the {profile} profile to add a difference to")
        return (stored.astype(int) + new - old).clip(0, 255).astype(np.uint8)
    if np.abs(old[solid].astype(int) - stored[solid]).max() > 2:
        raise SystemExit(f"[text_cleanup] {label}: the stored normal map was not made with the {profile} profile, set the right one in the recipe")
    changed = (old != new).any(axis=2)
    result = stored.copy()
    result[changed] = new[changed]
    return result


def clean_one(recipes: dict, name: str, args: argparse.Namespace) -> None:
    entry = recipes["textures"].get(name)
    if entry is None:
        raise SystemExit(f"[text_cleanup] no recipe for {name!r}; known: {', '.join(recipes['textures'])}")
    if args.step and args.step not in [step["name"] for step in entry["steps"]]:
        raise SystemExit(f"[text_cleanup] {name} has no step {args.step!r}")
    work = Path(os.environ.get("OUT_DIR", ROOT / "tools/comfyui/out")) / "text_cleanup"
    texture = ROOT / entry["texture"]
    before = rgba(source_bytes(entry))
    glow = texture.with_name(f"{texture.stem}_glow{texture.suffix}")  # 過場背景的自發光也是 webp
    glow_before = rgba(committed(entry, glow)) if glow.exists() else None
    picture, shine = before, glow_before
    for step in entry["steps"]:
        if "copy_from" in step:
            picture = copy(picture, step, 4 if step.get("cutout") else 3)  # cutout：飄在透明處的記號，連透明度一起搬
            if step.get("glow"):  # 會發光的紙：自發光同一塊也搬，連透明度
                shine = copy(shine, dict(step), 4)
        elif "paint" in step:
            made_picture, made_shine = repaint.paint([picture, shine], step["paint"])
            if shine is not None and (made_shine != shine).any():
                shine = made_shine
            picture = made_picture
            step["record"] = {"pixels_sha256": sha(picture.tobytes())}
        elif "neon" in step:
            picture, shine = neon([picture, shine], step)
        elif "strokes" in step:
            picture = strokes(picture, step)
            if step.get("glow"):  # 會發光的面板：自發光圖上也有同樣的字，照樣處理
                shine = strokes(shine, dict(step))
        elif "scribble" in step:
            picture = scribble(picture, step)
            if step.get("glow"):  # 自發光圖的顏色與透明度各自都有字的形狀，兩邊都換
                veil = np.dstack([shine[..., 3]] * 3 + [np.full(shine.shape[:2], 255, np.uint8)])
                veil = scribble(veil, dict(step))[..., 0]
                shine = scribble(shine, dict(step))
                shine[..., 3] = veil
        elif step.get("smooth") or "fill" in step:
            clean = fill if "fill" in step else smooth
            picture = clean(picture, step)
            if step.get("glow"):
                shine = clean(shine, dict(step))
        else:
            picture = edit(picture, step, entry["scale"], f"{name}_{step['name']}", work)
        if step.get("unlit"):  # 原本會發光的漆或章清掉之後不再發光：自發光同一塊變透明
            shine = shine.copy()
            shine[area_of(step["polys"], shine.shape[:2])] = 0
        if step["name"] == args.step:
            break
    touched = (before != picture).any(axis=2)
    if shine is glow_before and glow.exists() and not entry.get("glow_kept") and (glow_before[..., 3][touched] > GLOW_FLOOR).any():
        raise SystemExit(f"[text_cleanup] {glow.name} shines where the picture changed: the glow map has to be cleaned too")
    made = {texture: picture}
    if shine is not glow_before:
        made[glow] = shine
    normal = texture.with_name(texture.stem + "_n.png")
    if "normal_of" in entry:  # 換燈色的第二張沿用第一張的法線：先清第一張
        made[normal] = rgba(texture.with_name(f"{entry['normal_of']}_n.png").read_bytes())
    elif entry["texture"].startswith("art/characters/"):  # 角色零件的法線由引擎的工具產生
        character = entry["texture"].split("/")[2]
        print(f"[text_cleanup] then: godot --headless --path . res://tools/art/paint_normals.tscn -- --only={character}")
    elif normal.exists() and all(step.get("paint", {}).get("kind") in ("regrade", "rim") for step in entry["steps"]):  # 只換顏色，形狀沒變
        made[normal] = rgba(committed(entry, normal))
    elif normal.exists():  # 從原本那張算起，重跑幾次結果都一樣
        made[normal] = rebuilt_normal(before, picture, rgba(committed(entry, normal)), name,
                                     entry.get("profile", "pillow"), entry.get("normal_drift", False))
    folder = args.preview or texture.parent
    folder.mkdir(parents=True, exist_ok=True)
    for path, layer in made.items():
        if not args.preview and np.array_equal(rgba(path.read_bytes()), layer):
            continue  # 像素沒變就不重存，免得只有壓縮方式不同也算一次改動
        if path.suffix == ".webp":  # 過場背景是有損的 webp：重存的品質比原本高，沒改到的地方看不出差別
            Image.fromarray(layer).convert("RGBA" if (layer[..., 3] < 255).any() else "RGB").save(folder / path.name, quality=95, method=6)
        else:
            Image.fromarray(layer).save(folder / path.name, optimize=True)
    if not args.preview:
        if args.step:
            print("[text_cleanup] warning: --step without --preview wrote a partly cleaned texture")
        entry["result_sha256"] = {path.name: sha(path.read_bytes()) for path in made}
    print(f"[text_cleanup] {name}: {int((before != picture).any(axis=2).sum())} pixels changed -> {folder}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("ids", nargs="+", metavar="id")
    parser.add_argument("--step")
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args()
    recipes = json.loads(RECIPES.read_text(encoding="utf-8"))
    for name in args.ids:
        clean_one(recipes, name, args)
        if not args.preview:  # 每做完一張就存，中途停下來也不會有圖改了、紀錄沒改
            RECIPES.write_text(json.dumps(recipes, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
