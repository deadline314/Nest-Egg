"""第五章的燈籠近看（NE-614）：背後那面磚牆。從遊戲裡掛燈籠的同一塊牆裁下來放大，不另外畫一面。
python art_src/minigames/counter/lantern/build.py
"""
from pathlib import Path

from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[4]
WALL = ROOT / "art/environment/walls/ch5_back_alley/320_104.webp"
CORNER = (320, 104)            # 這張大圖左上角在世界的哪裡
FROM = (450.0, 238.0, 510.0, 283.0)   # 後門旁邊的磚牆（世界像素）
OUT = (1280, 960)

wall = Image.open(WALL).convert("RGB")
k = wall.width / 320
part = wall.crop(tuple(round((v - CORNER[i % 2]) * k) for i, v in enumerate(FROM))).resize(OUT, Image.LANCZOS)
part.filter(ImageFilter.UnsharpMask(6, 70, 0)).save(ROOT / "art/minigames/counter/alley_brick.webp", quality=88)
