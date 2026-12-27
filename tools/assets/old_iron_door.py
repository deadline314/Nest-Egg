"""畫舊鐵門（二樓帳房的家屬出口，地圖和過場 S13 是同一扇）：倉庫那扇鐵門的底圖，加上掉漆和上下的鏽；門框嵌進磚牆，上面一根水泥過梁。

同一種嵌法也用在榕伯的木拉門（公眾攤道和裝卸間兩頭），和倉庫上層通外面的灰鐵門（service：外面是水泥過梁，裡面是跟柱子同一種的鋼樑）。

用法：python tools/assets/old_iron_door.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

PARTS = Path(__file__).resolve().parents[2] / "art/environment/scene_props/door_parts"
STAGE_PANEL = PARTS.parent / "ch2_medic_transport/ch2_medic_transport__exit_panel.png"
MARGIN = (22, 44, 22, 0)   # 門框外面的牆：左、上、右、下（貼圖點）
rng = np.random.default_rng(638)


def noise(height, width, sizes):
    """幾種粗細疊在一起的斑塊，0～1。"""
    total = np.zeros((height, width))
    for size, share in sizes:
        small = rng.random((max(2, height // size), max(2, width // size)))
        big = np.asarray(Image.fromarray((small * 255).astype(np.uint8)).resize((width, height), Image.BICUBIC)) / 255.0
        total += big * share
    low, high = np.percentile(total, (1, 99))
    return np.clip((total - low) / (high - low), 0, 1)


def grown(mask, by):
    return np.asarray(Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(by * 2 + 1))) > 127


def weathered(image, ends, spots):
    """掉漆：邊緣有一道深線和一點亮邊，底下是鏽。ends 是上下兩端鏽得多重。"""
    art = np.asarray(image.convert("RGBA")).astype(float) / 255.0
    height, width = art.shape[:2]
    light = art[..., :3] @ [0.3, 0.59, 0.11]
    down = np.linspace(0, 1, height)[:, None]
    near = np.clip(1 - down / 0.13, 0, 1) * 0.8 + np.clip((down - 0.74) / 0.26, 0, 1)
    patch = noise(height, width, [(40, 0.36), (15, 0.36), (6, 0.28)])
    bare = patch + near * ends > spots
    painted = light > 0.13          # 深色的線（門縫、螺絲、窗）留著
    bare &= painted
    grain = noise(height, width, [(24, 0.4), (6, 0.35), (2, 0.25)])[..., None]
    rust = np.array([0.15, 0.08, 0.06]) * (1 - grain) + np.array([0.37, 0.19, 0.11]) * grain
    rust *= (0.72 + light * 0.9)[..., None]
    out = art.copy()
    dusty = noise(height, width, [(60, 0.6), (14, 0.4)])[..., None]
    out[..., :3] = art[..., :3] * (0.82 + 0.2 * dusty)
    glare = np.clip(0.42 / np.maximum(light, 1e-3), 0, 1)[..., None]   # 原圖外緣那一圈白邊壓下來
    out[..., :3] *= glare
    out[..., :3][bare] = rust[bare]
    edge = grown(bare, 1) & ~bare & painted
    out[..., :3][edge] = np.minimum(1, (art * 1.0)[..., :3][edge] * glare[edge] * 1.25 + 0.03)
    inner = bare & grown(~bare & painted, 1)
    out[..., :3][inner] *= 0.45
    # 鏽水往下流
    for _ in range(9):
        x, y, long = rng.integers(8, width - 8), rng.integers(int(height * 0.08), int(height * 0.6)), rng.integers(40, 130)
        if light[y, x] < 0.13:
            continue
        for i in range(long):
            if y + i >= height or light[y + i, x] < 0.13:
                break
            wide = 2 if i < long * 0.5 else 1
            k = 0.5 * (1 - i / long)
            out[y + i, x:x + wide, :3] = out[y + i, x:x + wide, :3] * (1 - k) + np.array([0.34, 0.16, 0.09]) * k
    return Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA")


def repainted(image, tint, keep):
    """換一種漆：保留明暗，顏色往 tint 靠，keep 是原本的顏色留幾成。"""
    art = np.asarray(image.convert("RGBA")).astype(float) / 255.0
    light = (art[..., :3] @ [0.3, 0.59, 0.11])[..., None]
    art[..., :3] = np.clip(art[..., :3] * keep + light * np.array(tint) * (1 - keep), 0, 1)
    return Image.fromarray((art * 255).astype(np.uint8), "RGBA")


def set_in_wall(frame, beam=(0.2, 0.195, 0.2)):
    """門框往牆裡退：上面一根過梁（預設水泥），框和磚之間一圈陰影；磚就是牆上原本的磚。"""
    left, top, right, bottom = MARGIN
    width, height = frame.width + left + right, frame.height + top + bottom
    out = np.zeros((height, width, 4))
    tone = noise(height, width, [(30, 0.5), (8, 0.3), (3, 0.2)])[..., None]
    ink = np.array([0.055, 0.04, 0.045])

    def block(x0, y0, x1, y1, color, chip):
        yy, xx = np.mgrid[y0:y1, x0:x1]
        gap = np.minimum.reduce([xx - x0, x1 - 1 - xx, yy - y0, y1 - 1 - yy]).astype(float)
        gap += (noise(y1 - y0, x1 - x0, [(9, 0.6), (4, 0.4)]) - 0.75) * chip
        shade = color * (0.72 + 0.5 * tone[y0:y1, x0:x1]) * np.where(yy - y0 < 5, 1.22, 1.0)[..., None]
        shade = np.where((gap < 2.6)[..., None], ink, shade)
        keep = gap > 0
        out[y0:y1, x0:x1, :3][keep] = shade[keep]
        out[y0:y1, x0:x1, 3][keep] = 1

    block(4, 4, width - 4, top + 4, np.array(beam), 5)
    # 過梁下緣、牆往門框投的陰影
    image = Image.fromarray((out * 255).astype(np.uint8), "RGBA")
    shade = Image.new("RGBA", image.size, (0, 0, 0, 0))
    shade.paste((8, 6, 8, 215), (left - 7, top - 4, width - right + 7, height))
    image.alpha_composite(shade.filter(ImageFilter.GaussianBlur(4)))
    image.alpha_composite(frame, (left, top))
    fall = np.zeros((height, width))
    fall[top:top + 26, left:width - right] = np.linspace(0.62, 0, 26)[:, None]
    fall[top:, left:left + 12] = np.maximum(fall[top:, left:left + 12], np.linspace(0.5, 0, 12))
    fallen = np.asarray(image).astype(float)
    fallen[..., :3] *= (1 - fall)[..., None]
    return Image.fromarray(fallen.astype(np.uint8), "RGBA")


def calm(image, most):
    """太亮的邊壓到 most 以下，不動其他地方。"""
    art = np.asarray(image.convert("RGBA")).astype(float) / 255.0
    light = art[..., :3] @ [0.3, 0.59, 0.11]
    art[..., :3] *= np.clip(most / np.maximum(light, 1e-3), 0, 1)[..., None]
    return Image.fromarray((art * 255).astype(np.uint8), "RGBA")


def finger_pull(leaf):
    """拉門沒有球形把手：換成凹進去的長條把手。"""
    leaf = leaf.copy()
    x, y = round(leaf.width * 0.9), round(leaf.height * 0.475)
    wide, tall = round(leaf.width * 0.14), round(leaf.height * 0.165)
    patch = leaf.crop((x - wide // 2, y + tall // 2 + 4, x - wide // 2 + wide, y + tall // 2 + 4 + tall))
    leaf.paste(patch, (x - wide // 2, y - tall // 2))
    draw = ImageDraw.Draw(leaf)
    draw.rounded_rectangle((x - 9, y - 38, x + 9, y + 38), 8, (112, 84, 44, 255), (24, 16, 12, 255), 2)
    draw.rounded_rectangle((x - 5, y - 32, x + 5, y + 32), 5, (20, 14, 12, 255))
    return leaf


def shorter(image, size):
    """過場的門比較矮：等比縮到一樣寬，再從門中間那塊素面抽掉一段。"""
    image = image.convert("RGBA").resize((size[0], round(image.height * size[0] / image.width)), Image.LANCZOS)
    cut = round(image.height * 0.52)
    out = Image.new("RGBA", size)
    out.paste(image.crop((0, 0, size[0], cut)), (0, 0))
    out.paste(image.crop((0, image.height - (size[1] - cut), size[0], image.height)), (0, cut))
    return out


def flat_around(normal):
    """門框的法線放進大一圈的圖；牆的部分朝正面。"""
    left, top, right, bottom = MARGIN
    out = Image.new("RGBA", (normal.width + left + right, normal.height + top + bottom), (128, 128, 255, 255))
    out.paste(normal.convert("RGBA"), (left, top))
    return out


def normals(source, name):
    for part in ("leaf", "frame"):
        path = PARTS / f"door_parts__{source}_{part}_n.png"
        if path.exists():
            image = Image.open(path)
            (flat_around(image) if part == "frame" else image).save(PARTS / f"door_parts__{name}_{part}_n.png", optimize=True)


def opening(name, frame, whole, hole):
    """印出 door_looks.json 要填的門洞；hole 是原本門框圖裡的門洞。"""
    left, top = MARGIN[:2]
    x0, y0, x1, y1 = hole
    print(name, "size", whole.size, "opening", [round(v, 4) for v in (
        (left + x0 * frame.width) / whole.width, (top + y0 * frame.height) / whole.height,
        (left + x1 * frame.width) / whole.width, (top + y1 * frame.height) / whole.height)])


if __name__ == "__main__":
    leaf = Image.open(PARTS / "door_parts__steel_leaf.png")
    frame = Image.open(PARTS / "door_parts__steel_frame.png").convert("RGBA")
    weathered(leaf, 0.5, 0.84).save(PARTS / "door_parts__old_iron_leaf.png", optimize=True)
    whole = set_in_wall(weathered(frame, 0.3, 0.9))
    whole.save(PARTS / "door_parts__old_iron_frame.png", optimize=True)
    normals("steel", "old_iron")
    for suffix in ("", "_n"):
        panel = STAGE_PANEL.with_name(STAGE_PANEL.stem + suffix + ".png")
        shorter(Image.open(PARTS / f"door_parts__old_iron_leaf{suffix}.png"), (206, 405)).save(panel, optimize=True)
    opening("old_iron", frame, whole, (0.1187, 0.0574, 0.8406, 0.9471))
    # 榕伯的拉門
    frame = Image.open(PARTS / "door_parts__wood_frame.png").convert("RGBA")
    finger_pull(calm(Image.open(PARTS / "door_parts__wood_leaf.png"), 0.34)).save(PARTS / "door_parts__old_wood_leaf.png", optimize=True)
    whole = set_in_wall(calm(frame, 0.3))
    whole.save(PARTS / "door_parts__old_wood_frame.png", optimize=True)
    normals("wood", "old_wood")
    opening("old_wood", frame, whole, (0.1437, 0.1118, 0.8438, 0.9529))
    # 倉庫上層通外面的灰鐵門：兩頭是同一扇門板，過梁各跟自己那面牆
    frame = repainted(Image.open(PARTS / "door_parts__steel_frame.png"), (0.98, 1.0, 1.0), 0.25)
    leaf = calm(repainted(Image.open(PARTS / "door_parts__steel_leaf.png"), (1.0, 1.0, 0.92), 0.12), 0.42)
    weathered(leaf, 0.42, 0.93).save(PARTS / "door_parts__service_leaf.png", optimize=True)
    worn = weathered(frame, 0.2, 0.95)
    for name, beam in (("service", (0.25, 0.255, 0.265)), ("service_in", (0.1, 0.125, 0.145))):
        whole = set_in_wall(worn, beam)
        whole.save(PARTS / f"door_parts__{name}_frame.png", optimize=True)
        flat_around(Image.open(PARTS / "door_parts__steel_frame_n.png")).save(PARTS / f"door_parts__{name}_frame_n.png", optimize=True)
        opening(name, frame, whole, (0.1187, 0.0574, 0.8406, 0.9471))
    Image.open(PARTS / "door_parts__steel_leaf_n.png").save(PARTS / "door_parts__service_leaf_n.png", optimize=True)
