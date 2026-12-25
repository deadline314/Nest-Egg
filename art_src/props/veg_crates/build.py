"""菜車上一箱一箱的菜（NE-681）：從第二章菜攤的圖切出來，兩章看到的是同一批籃子。
執行：python art_src/props/veg_crates/build.py"""
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parents[3]
STALL = ROOT / "art/environment/scene_props/neon_market/neon_market__produce_stall.png"
OUT = ROOT / "art/props/veg_crates"
CUTS = {
    "lettuce": [(16, 266), (18, 260), (23, 248), (38, 240), (44, 228), (54, 224), (55, 215), (70, 208), (84, 213), (89, 220), (103, 218), (117, 231), (129, 242), (131, 253), (131, 266), (131, 300), (16, 300)],
    "tomato": [(136, 275), (137, 262), (139, 250), (147, 240), (156, 236), (165, 243), (174, 236), (184, 236), (186, 244), (198, 249), (200, 262), (200, 300), (135, 300)],
    "radish": [(289, 262), (286, 246), (284, 230), (292, 222), (312, 224), (330, 230), (336, 226), (341, 226), (342, 262), (354, 274), (354, 301), (293, 301)],
}


def cut(points):
    stall = Image.open(STALL).convert("RGBA")
    mask = Image.new("L", (stall.width * 4, stall.height * 4))
    ImageDraw.Draw(mask).polygon([(x * 4, y * 4) for x, y in points], fill=255)
    stall.putalpha(ImageChops.multiply(stall.getchannel("A"), mask.resize(stall.size, Image.LANCZOS)))
    return stall.crop(stall.getchannel("A").getbbox())


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for name, points in CUTS.items():
        cut(points).save(OUT / f"{name}.png")
