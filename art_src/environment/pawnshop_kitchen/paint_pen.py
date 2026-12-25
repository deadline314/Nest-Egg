"""凜寫帳本用的原子筆（NE-683）：72×12，筆尖朝右。python art_src/environment/pawnshop_kitchen/paint_pen.py → rin_notebook/rin_notebook__pen.png"""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[3] / "art/environment/scene_props/rin_notebook/rin_notebook__pen.png"
W, H, S = 72, 12, 8
img = Image.new("RGBA", (W * S, H * S)); d = ImageDraw.Draw(img)
xy = lambda pts: [(x * S, y * S) for x, y in pts]
d.polygon(xy([(2, 4), (4, 3), (58, 3), (70, 5.5), (70, 6.5), (58, 9), (4, 9), (2, 8)]), fill=(18, 20, 26, 255))      # 外框
d.polygon(xy([(3, 5), (4, 4), (57, 4), (57, 8), (4, 8), (3, 7)]), fill=(58, 66, 84, 255))                              # 筆身
d.polygon(xy([(4, 4), (57, 4), (57, 5.2), (4, 5.2)]), fill=(120, 132, 152, 255))                                      # 上緣的光
d.polygon(xy([(44, 4), (57, 4), (57, 8), (44, 8)]), fill=(34, 36, 44, 255))                                           # 握的地方
d.polygon(xy([(58, 4), (68, 5.6), (68, 6.4), (58, 8)]), fill=(158, 156, 150, 255))                                    # 筆尖
d.polygon(xy([(6, 1.6), (24, 1.6), (24, 3), (6, 3)]), fill=(140, 142, 148, 255))                                      # 筆夾
img.resize((W, H), Image.LANCZOS).save(OUT); print(OUT)
