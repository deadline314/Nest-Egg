"""有人在地下室的痕跡（ST-97）：老K濕掉的褲管與靴子、地上的濕腳印、煤油桶旁的油漬，以及門縫不亮的地下室鐵門。

都從現有的圖做，不另外生圖：褲管與靴子是他自己的零件壓暗、加反光；鐵門是原圖把門縫壓暗；腳印和油漬是程式畫的。
    python tools/assets/build_basement_traces.py
"""
from __future__ import annotations

import json
import math
import random
import shutil
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
OLD_K = ROOT / "art/characters/old_k"
WET = OLD_K / "wet"
DOOR = ROOT / "art/environment/scene_props/basement_door"
SHOP = ROOT / "art/environment/scene_props/pawnshop_front"

WATER_LINE = 92          # 褲管濕到這一列（leg_lower 高 218），上面留一截乾的才看得出是濕的
CLOTH, LEATHER = (0.40, 0.46, 0.50), (0.56, 0.58, 0.62)
SHINE = np.array([150, 172, 178], float)

UNIT = 8                 # 腳印圖一個世界像素幾個貼圖像素
FLOOR_SIZE = (308, 2.2)  # 世界像素：從後院的門到老K站的地方
STRIDE, SOLE = 21.0, 11.0
WATER, OIL = (16, 18, 22), (24, 18, 13)


def _load(path: Path) -> np.ndarray:
    return np.array(Image.open(path).convert("RGBA")).astype(float)


def _save(pixels: np.ndarray, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(pixels.clip(0, 255).round().astype(np.uint8)).save(path, optimize=True)


def _save_flat(pixels: np.ndarray, name: str) -> None:
    """貼在地上的痕跡：圖和一張全平的受光圖。"""
    _save(pixels, SHOP / f"{name}.png")
    flat = np.full(pixels.shape, 255.0)
    flat[..., :2] = 128.0
    flat[..., 3] = pixels[..., 3]
    _save(flat, SHOP / f"{name}_n.png")


def _shine(pixels: np.ndarray, wet: np.ndarray, strokes: list[list[tuple[int, int]]], strength: float) -> None:
    """濕布上的硬邊反光：沿著衣褶的幾道細線。"""
    k = 4
    mask = Image.new("L", (pixels.shape[1] * k, pixels.shape[0] * k))
    draw = ImageDraw.Draw(mask)
    for stroke in strokes:
        points = np.array(stroke, float) * k
        for t in np.linspace(0, 1, 160):          # 兩頭收尖，才像順著布流下來的光
            x, y = (np.interp(t * (len(points) - 1), range(len(points)), points[:, axis]) for axis in (0, 1))
            r = 3.6 * math.sin(math.pi * t) ** 0.8
            draw.ellipse([x - r, y - r, x + r, y + r], fill=255)
    line = np.array(mask.resize((pixels.shape[1], pixels.shape[0]), Image.LANCZOS)) / 255.0 * wet * strength
    pixels[..., :3] = pixels[..., :3] * (1 - line[..., None]) + SHINE * line[..., None]


def wet_leg() -> np.ndarray:
    pixels = _load(OLD_K / "parts/leg_lower.png")
    y, x = np.mgrid[0:pixels.shape[0], 0:pixels.shape[1]]
    edge = WATER_LINE + 7 * np.sin(x / 13.0) + 4 * np.sin(x / 5.3 + 1.0)   # 水往上滲，邊緣不齊
    wet = np.clip((y - edge) / 2.5, 0, 1)
    pixels[..., :3] *= 1 - wet[..., None] * (1 - np.array(CLOTH))
    _shine(pixels, wet, [[(20, 150), (38, 142), (62, 131)], [(26, 188), (46, 184), (58, 176)], [(82, 170), (100, 164), (112, 162)],
                         [(88, 112), (97, 122), (101, 130)], [(34, 108), (33, 122)]], 0.42)
    return pixels


def wet_boot() -> np.ndarray:
    pixels = _load(OLD_K / "parts/foot.png")
    pixels[..., :3] *= np.array(LEATHER)
    _shine(pixels, np.ones(pixels.shape[:2]), [[(104, 92), (122, 88), (138, 91)], [(48, 88), (66, 83)], [(28, 40), (27, 58)]], 0.4)
    return pixels


def wet_skin() -> None:
    """老K的外觀，只換小腿和靴子；其他零件共用。"""
    for name, pixels in (("leg_lower", wet_leg()), ("foot", wet_boot())):
        _save(pixels, WET / f"parts/{name}.png")
        shutil.copyfile(OLD_K / f"parts/{name}_n.png", WET / f"parts/{name}_n.png")
    skin = json.loads((OLD_K / "character.json").read_text(encoding="utf-8"))
    for name, texture in skin["textures"].items():
        if name not in ("leg_lower", "foot"):
            for key in ("file", "glow"):
                if key in texture:
                    texture[key] = "../" + texture[key]
    skin |= {"id": "old_k/wet", "display_name": "老K（褲管濕了）",
             "description": "第二章早上的老K（ST-97）：小腿和靴子是濕的，其他零件共用 old_k；由 tools/assets/build_basement_traces.py 產生。"}
    (WET / "character.json").write_text(json.dumps(skin, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    motion = json.loads((ROOT / "art/motion/old_k.json").read_text(encoding="utf-8"))
    motion |= {"skin": "old_k/wet", "description": "和 old_k 同一份動作（ST-97 只換濕的小腿和靴子）；由 tools/assets/build_basement_traces.py 產生。"}
    path = ROOT / "art/motion/old_k/wet.json"
    path.parent.mkdir(exist_ok=True)
    path.write_text(json.dumps(motion, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")


def dark_door() -> None:
    """門縫不亮的鐵門。數值和鐵鍊垂下來的那扇（tools/story/basement_door_art.py）相同，兩扇接得起來。"""
    pixels = _load(DOOR / "basement_door__locked_iron_door.png")
    height, width = pixels.shape[:2]
    y = np.arange(height)[:, None]
    warm = np.clip((pixels[..., 0] - pixels[..., 2] - 4) / 24, 0, 1) * (y > 474)
    grey = np.minimum(pixels[..., :3].mean(2), 90)
    for i, tone in enumerate((0.20, 0.21, 0.25)):
        pixels[..., i] = pixels[..., i] * (1 - warm) + grey * tone * warm
    gap = np.clip(1 - np.abs(y - 492) / 4.5, 0, 1) * ((np.arange(width) > 26) & (np.arange(width) < 222))[None]
    pixels[..., :3] *= (1 - 0.92 * gap)[..., None]
    _save(pixels, DOOR / "basement_door__locked_iron_door_unlit.png")
    shutil.copyfile(DOOR / "basement_door__locked_iron_door_n.png", DOOR / "basement_door__locked_iron_door_unlit_n.png")


def _pool(x: float, y: float, rx: float, ry: float, k: int) -> list[tuple[float, float]]:
    """一灘水或油的邊：不是正圓。x、rx 是世界像素，y、ry 是貼圖像素。"""
    turns = [math.tau * i / 48 for i in range(48)]
    shores = [1 + 0.12 * math.sin(turn * 2 + 0.6) + 0.09 * math.sin(turn * 5) for turn in turns]
    return [((x + rx * shore * math.cos(turn)) * UNIT, (y + ry * shore * math.sin(turn)) * k) for turn, shore in zip(turns, shores)]


def oil_stain() -> None:
    """煤油桶腳邊的一小塊油漬：滲進地板，外圈淡、中間深，旁邊滴了兩滴。"""
    width, height, k = 18, 2, 3
    layer = Image.new("L", (width * UNIT, height * UNIT * k))
    draw = ImageDraw.Draw(layer)
    draw.polygon(_pool(8.5, 8, 6.6, 6.2, k), fill=105)
    draw.polygon(_pool(8.0, 8, 4.6, 4.2, k), fill=165)
    for x, y, r in ((15.8, 6.5, 0.55), (16.9, 9.5, 0.35)):
        draw.ellipse([(x - r) * UNIT, (y - 1.4) * k, (x + r) * UNIT, (y + 1.4) * k], fill=150)
    alpha = np.array(layer.filter(ImageFilter.GaussianBlur(1.2)).resize((width * UNIT, height * UNIT), Image.LANCZOS)).astype(float)
    _save_flat(np.dstack([np.full(alpha.shape, value, float) for value in OIL] + [alpha]), "pawnshop_front__oil_stain")


def footprints() -> None:
    """一排往右走的濕腳印：越走越乾，最後停下來的地方滴成一小灘。先畫大再壓扁成地面的角度。"""
    k, rng = 3, random.Random(97)
    width, height = int(FLOOR_SIZE[0] * UNIT), round(FLOOR_SIZE[1] * UNIT)
    tall = height * k
    layer = Image.new("L", (width, tall))
    draw = ImageDraw.Draw(layer)

    def blob(x: float, y: float, w: float, h: float, alpha: int) -> None:
        draw.ellipse([(x - w / 2) * UNIT, y * k - h * k / 2, (x + w / 2) * UNIT, y * k + h * k / 2], fill=alpha)

    x, side, last = 5.0, 0, FLOOR_SIZE[0] - 26
    while x < last:
        alpha = int(225 - 95 * x / last)
        y = 5.0 if side else 11.5
        blob(x + 1.9, y, 3.6, 4.4, alpha)              # 腳跟
        blob(x + SOLE - 3.6, y, 7.0, 5.4, alpha)       # 前掌
        for _ in range(2):                             # 褲管滴下來的水
            blob(x + rng.uniform(4, STRIDE), rng.uniform(4, 14), rng.uniform(0.6, 1.3), 2.2, int(alpha * 0.8))
        x, side = x + STRIDE / 2 + rng.uniform(-0.8, 0.8) + 4.0, 1 - side
    draw.polygon(_pool(FLOOR_SIZE[0] - 13, 8.8, 11, 6.4, k), fill=205)
    alpha = np.array(layer.filter(ImageFilter.GaussianBlur(1.0)).resize((width, height), Image.LANCZOS)).astype(float)
    pixels = np.dstack([np.full(alpha.shape, value, float) for value in WATER] + [alpha])
    below = np.vstack([alpha[1:], np.zeros((1, width))])
    rim = np.clip((alpha - below) / 160, 0, 1)[..., None] * 0.5     # 靠近鏡頭那一側的水邊反光
    pixels[..., :3] = pixels[..., :3] * (1 - rim) + SHINE * rim
    _save_flat(pixels, "pawnshop_front__wet_footprints")


if __name__ == "__main__":
    wet_skin()
    dark_door()
    footprints()
    oil_stain()
