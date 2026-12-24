"""天線師傅要爬的那支梯子（ST-90 的 7-2）：從前庭那疊放倒的梯子切出最前面那支的側面。
用法：python tools/assets/cut_side_ladder.py（要 Pillow）；輸出 art/props/side_ladder.png，遊戲裡縮成 0.125 倍，和那疊一樣大。"""
from pathlib import Path

from PIL import Image

ART = Path(__file__).resolve().parents[2] / "art"
TOP, BOTTOM = 77, 98


def main():
    pile = Image.open(ART / "environment/scene_props/broadcast_outside/broadcast_outside__ladders_down.png").convert("RGBA")
    pile.crop((0, TOP, pile.width, BOTTOM)).save(ART / "props/side_ladder.png", optimize=True)


if __name__ == "__main__":
    main()
