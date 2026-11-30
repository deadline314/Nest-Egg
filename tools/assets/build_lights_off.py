"""過場背景的「熄燈」版本與窗光光束（NE-508）：同一張背景圖，吊燈熄掉之後的樣子；以及從窗口斜落到地上的一道光。

吊燈照亮的地方整張壓暗、偏冷；仍然亮著的光源（例如粉紅小房間、電池檯燈）保留原亮度，邊緣柔化。
資料：assets_src/pipeline/lights_off.json，每一項 {"source", "output", "dim", "tint", "keep": [[x0, y0, x1, y1, 保留比例], ...]}，
座標是原圖像素。舞台用 light_states 把這張圖淡入淡出（game/cutscene/stage_library.gd）。
光束 shafts：{"output", "top": [左x, 右x, y], "bottom": [左x, 右x, y], "pool": [cx, cy, 半寬, 半高], "color"}，舞台座標；
貼圖每個舞台像素畫 SCALE 格，上亮下淡、邊緣柔化，舞台用加亮混色疊上去。

用法：python tools/assets/build_lights_off.py
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
CONFIG = ROOT / "assets_src" / "pipeline" / "lights_off.json"


def build(entry: dict) -> Path:
    src = Image.open(ROOT / entry["source"]).convert("RGB")
    keep = Image.new("L", src.size, 0)
    for x0, y0, x1, y1, amount in entry["keep"]:
        box = Image.new("L", (x1 - x0, y1 - y0), int(255 * amount))
        keep.paste(box, (x0, y0), box)
    keep = keep.filter(ImageFilter.GaussianBlur(entry.get("feather", 14)))
    rgb = np.asarray(src, dtype=np.float32) / 255.0
    k = np.asarray(keep, dtype=np.float32)[..., None] / 255.0
    dark = rgb * float(entry["dim"]) * np.asarray(entry.get("tint", [1.0, 1.0, 1.0]), dtype=np.float32)
    out = dark * (1.0 - k) + rgb * k
    path = ROOT / entry["output"]
    Image.fromarray(np.clip(out * 255.0 + 0.5, 0, 255).astype(np.uint8)).save(path, quality=90, method=6)
    return path


SCALE = 4


def build_shaft(entry: dict) -> tuple[Path, list[float]]:
    """光束貼圖與它在舞台上的左上角。"""
    from PIL import ImageDraw
    (tl, tr, ty), (bl, br, by) = entry["top"], entry["bottom"]
    cx, cy, rx, ry = entry["pool"]
    x0, x1 = min(tl, bl, cx - rx) - 12, max(tr, br, cx + rx) + 12
    y0, y1 = ty - 6, max(by, cy + ry) + 8
    size = (int((x1 - x0) * SCALE), int((y1 - y0) * SCALE))
    to = lambda x, y: ((x - x0) * SCALE, (y - y0) * SCALE)  # noqa: E731
    beam = Image.new("L", size, 0)
    ImageDraw.Draw(beam).polygon([to(tl, ty), to(tr, ty), to(br, by), to(bl, by)], fill=255)
    beam = beam.filter(ImageFilter.GaussianBlur(5 * SCALE))
    fade = np.linspace(1.0, entry.get("fade", 0.45), size[1], dtype=np.float32)[:, None]
    a = np.asarray(beam, dtype=np.float32) / 255.0 * fade * entry.get("beam", 0.55)
    pool = Image.new("L", size, 0)
    px, py = to(cx, cy)
    ImageDraw.Draw(pool).ellipse([px - rx * SCALE, py - ry * SCALE, px + rx * SCALE, py + ry * SCALE], fill=255)
    pool = pool.filter(ImageFilter.GaussianBlur(4 * SCALE))
    a = np.maximum(a, np.asarray(pool, dtype=np.float32) / 255.0 * entry.get("pool_alpha", 0.6))
    rgb = np.ones(a.shape + (3,), dtype=np.float32) * np.asarray([int(entry["color"][i:i + 2], 16) / 255.0 for i in (1, 3, 5)], dtype=np.float32)
    out = np.dstack([rgb, a])
    path = ROOT / entry["output"]
    Image.fromarray(np.clip(out * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGBA").save(path, optimize=True)
    return path, [x0, y0]


def main() -> None:
    config = json.loads(CONFIG.read_text(encoding="utf-8"))
    for entry in config["images"]:
        print("ok", build(entry).relative_to(ROOT).as_posix())
    for entry in config.get("shafts", []):
        path, origin = build_shaft(entry)
        print("ok", path.relative_to(ROOT).as_posix(), "stage origin", origin, "scale", 1.0 / SCALE)


if __name__ == "__main__":
    main()
