#!/usr/bin/env python3
"""第五章後巷自己的擺設與牆（BG-163）：爐台、防火門，和廚房那棟樓上的磚牆（磚跟樓下同一張，窗戶跟隔壁紅磚樓同一款）。

    python tools/assets/build_back_alley.py

原圖在 assets_src/generated/stands/。跑完要重跑 scenery_contacts.py 與 prop_survey.py，並用 text_review.py 登記。
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

import build_stands
import depth_normals

ROOT = Path(__file__).resolve().parents[2]
PROPS = ROOT / "art/environment/scene_props/back_alley"
FACADES = ROOT / "art/environment/facades"
MATERIALS = ROOT / "art/environment/materials"
WALL_PX = 4   # 牆面一個世界像素幾點


def save_prop(name: str, image: Image.Image) -> None:
    PROPS.mkdir(parents=True, exist_ok=True)
    image.save(PROPS / f"back_alley__{name}.png")
    normal = depth_normals.depth_normal_map(np.asarray(image).astype(np.float32) / 255.0, "flat", round_px=5.0)
    Image.fromarray((normal * 255.0 + 0.5).astype(np.uint8), "RGBA").save(PROPS / f"back_alley__{name}_n.png")


def wok_range() -> None:
    raw = np.asarray(build_stands.keyed("stove")).copy()
    page = np.asarray(Image.open(build_stands.SOURCE / "stove_raw.png").convert("RGB")).max(axis=2)
    raw[584:, :, 3] = np.where(page[584:] > 130, 0, raw[584:, :, 3])   # 地上那塊灰影子不要，影子由遊戲畫
    raw[358:396, 764:794, :3] = (34, 38, 44)                            # 原圖點著的小火苗換成遊戲裡會動的火
    save_prop("wok_range", build_stands.cut(Image.fromarray(raw, "RGBA"), (65, 180, 1021, 679), 47, 24.5))


def fire_door() -> None:
    save_prop("fire_door", build_stands.cut(build_stands.keyed("fire_door"), (116, 160, 648, 888), 49.6, 68))   # 切掉最下面的門檻，門直接落地


def window(name: str, left: int, right: int, suffix: str) -> Image.Image:
    """從隔壁紅磚樓的立面剪一扇窗：八角窗框加窗台。"""
    facade = Image.open(FACADES / f"{name}{suffix}.png").convert("RGBA")
    mask, cut = Image.new("L", facade.size), 17
    pen = ImageDraw.Draw(mask)
    pen.polygon([(left + cut, 113), (right - cut, 113), (right, 113 + cut), (right, 246 - cut), (right - cut, 246), (left + cut, 246), (left, 246 - cut), (left, 113 + cut)], fill=255)
    pen.rectangle([left - 6, 246, right + 6, 255], fill=255)
    facade.putalpha(mask)
    return facade.crop((left - 6, 113, right + 7, 256))


def storey() -> None:
    """樓上的磚牆：192 × 96 世界像素重複，兩扇暗的、一扇亮的。"""
    for suffix in ("", "_n"):
        brick = Image.open(MATERIALS / f"brick_body{suffix}.png").convert("RGBA")
        wall = Image.new("RGBA", (192 * WALL_PX, 96 * WALL_PX))
        for x in range(0, wall.width, brick.width):
            wall.paste(brick, (x, 0))
        if not suffix:
            wall = Image.fromarray((np.asarray(wall) * np.array([0.72, 0.72, 0.76, 1.0])).astype(np.uint8), "RGBA")   # 樓上沒有燈，比樓下暗一截
        for name, left, right, x in (("street_brick_b0", 30, 114, 8), ("street_brick_b0", 142, 226, 36), ("street_brick_b1", 78, 178, 124)):
            wall.alpha_composite(window(name, left, right, suffix), (x * WALL_PX, 26 * WALL_PX))
        wall.save(MATERIALS / f"brick_storey_body{suffix}.png")


def stairs() -> None:
    """樓梯的側面：抹平的水泥，剝落的地方露出裡面的磚；跟後面的磚牆一眼分得開。四邊接得起來。"""
    side = 96 * WALL_PX
    rng = np.random.default_rng(163)
    def blotch(sigma: float) -> np.ndarray:
        field = ndimage.gaussian_filter(rng.standard_normal((side, side * 2)), sigma, mode="wrap")
        return (field - field.mean()) / field.std()
    tone = np.digitize(blotch(26) + blotch(7) * 0.3, [-0.7, 0.5])
    wall = np.array([(97, 91, 84), (103, 97, 90), (108, 101, 94)], np.uint8)[tone]
    field = blotch(20) + blotch(4) * 0.22
    bare = field > 1.25
    rim = (field > 1.1) & ~bare
    brick, normal = (np.tile(np.asarray(Image.open(MATERIALS / f"brick_body{s}.png").convert("RGB")), (1, 2, 1)) for s in ("", "_n"))
    wall[rim] = (58, 54, 51)
    wall[bare] = brick[bare]
    flat = np.full_like(wall, (128, 128, 255))
    flat[bare] = normal[bare]
    Image.fromarray(wall).save(MATERIALS / "brick_stairs_body.png")
    Image.fromarray(flat).save(MATERIALS / "brick_stairs_body_n.png")


if __name__ == "__main__":
    wok_range(), fire_door(), storey(), stairs()
