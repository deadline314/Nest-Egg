"""阿勇背上那條沒有插的線（ST-90 的 3-2）：從背板垂下來，尾端是一個空的接頭。
用法：python tools/assets/draw_loose_cord.py（要 Pillow）；輸出 art/props/yong/loose_cord.png，遊戲裡縮成 0.1 倍。"""
from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "art/props/yong/loose_cord.png"
INK, RUBBER, SHINE, METAL, PIN = (20, 19, 24, 255), (52, 50, 58, 255), (92, 90, 100, 255), (128, 128, 134, 255), (196, 156, 84, 255)


def curve(t):
    """先往外鼓一點，再垂直掛下來。"""
    x = 3 * t * (1 - t) ** 2 * -30 + 3 * t * t * (1 - t) * -26 + t ** 3 * -8
    return 60 + x, 8 + 200 * t


def main():
    image = Image.new("RGBA", (96, 260))
    draw = ImageDraw.Draw(image)
    path = [curve(i / 40) for i in range(41)]
    for width, color, shift in ((15, INK, 0), (10, RUBBER, 0), (2, SHINE, -2)):
        draw.line([(x + shift, y) for x, y in path], fill=color, width=width, joint="curve")
    x, y = path[-1]
    draw.rounded_rectangle((x - 13, y - 4, x + 13, y + 26), 5, METAL, INK, 3)
    draw.line((x - 8, y + 6, x + 8, y + 6), fill=INK, width=2)
    for pin in (-6, 4):
        draw.rectangle((x + pin, y + 27, x + pin + 3, y + 37), PIN, INK, 1)
    image.save(OUT)


if __name__ == "__main__":
    main()
