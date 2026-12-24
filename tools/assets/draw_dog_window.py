"""卸貨口的鐵網窗（ST-90 的 2-1）：後牆與鐵網兩張，看門狗在中間繞柱子。都用現有素材組，不另外畫。
用法：python tools/assets/draw_dog_window.py（要 Pillow）；輸出 art/props/dog_window/，尺寸與位置寫在 data/street_acts/ch1_dog_wound_up.json。"""
from pathlib import Path

from PIL import Image, ImageChops

ART = Path(__file__).resolve().parents[2] / "art"
OUT = ART / "props/dog_window"
SIZE = (440, 300)           # 後牆，4 倍於遊戲裡的大小
LAMP = (300, 40)            # 燈在畫面外上方偏右
WIDE, POST = 455, 48       # 圍籬左邊連續取這麼寬，右邊只接上柱子，接縫藏在柱子旁


def back():
    sheet = Image.open(ART / "environment/materials/factory_sheet_body.png").convert("RGB").resize((192, 192), Image.LANCZOS)
    wall = Image.new("RGB", SIZE)
    for x in range(0, SIZE[0], 192):
        for y in range(0, SIZE[1], 192):
            wall.paste(sheet, (x, y))
    floor = Image.open(ART / "environment/materials/poured_concrete_body.png").convert("RGB").crop((0, 0, 384, 26))
    wall.paste(floor.resize((SIZE[0], 26)), (0, SIZE[1] - 26))
    light = Image.new("RGB", SIZE)
    light.putdata([lit(x, y) for y in range(SIZE[1]) for x in range(SIZE[0])])
    return ImageChops.multiply(wall, light)


def lit(x, y):
    far = ((x - LAMP[0]) ** 2 + ((y - LAMP[1]) * 1.2) ** 2) ** 0.5 / 330
    glow = max(0.0, 1 - far) ** 1.4
    return min(255, int(95 + 260 * glow)), int(88 + 167 * glow), int(92 + 95 * glow)


def mesh():
    fence = Image.open(ART / "environment/props/fence.png").convert("RGBA")
    out = Image.new("RGBA", (WIDE + POST, fence.height))
    out.paste(fence.crop((0, 0, WIDE, fence.height)), (0, 0))
    out.paste(fence.crop((fence.width - POST, 0, fence.width, fence.height)), (WIDE, 0))
    return out


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    back().save(OUT / "back.png", optimize=True)
    mesh().save(OUT / "mesh.png", optimize=True)
