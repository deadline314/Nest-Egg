"""港區廣場天際線上的廣播塔（NE-638）：前庭的天線塔，肩上掛著前庭那對白燈。輸出一張圖和它的發光層。

python art_src/environment/broadcast_tower/build.py
"""
from pathlib import Path
from PIL import Image, ImageEnhance

ROOT = Path(__file__).resolve().parents[3]
YARD = ROOT / "art/environment/scene_props/broadcast_outside"
OUT = ROOT / "art/environment/backdrop"
SIZE = (208, 1000)          # 一個遊戲單位 5 點
LAMPS = (0, 0, 152, 92)     # 燈桿圖上那對白燈和紅燈
LAMPS_WIDE = 84
LAMPS_AT = 196              # 白燈掛在第幾列


def layer(suffix):
    out = Image.new("RGBA", SIZE)
    tower = Image.open(YARD / f"broadcast_outside__antenna_tower{suffix}.png").convert("RGBA")
    wide = round(tower.width * SIZE[1] / tower.height)
    if suffix:   # 紅燈在遠處，不要比白燈還亮
        tower = ImageEnhance.Brightness(tower).enhance(0.5)
    out.alpha_composite(tower.resize((wide, SIZE[1]), Image.LANCZOS), ((SIZE[0] - wide) // 2, 0))
    lamps = Image.open(YARD / f"broadcast_outside__lamp_mast{suffix}.png").convert("RGBA").crop(LAMPS)
    if suffix:
        lamps = ImageEnhance.Brightness(lamps).enhance(0.7)
    lamps = lamps.resize((LAMPS_WIDE, round(lamps.height * LAMPS_WIDE / lamps.width)), Image.LANCZOS)
    out.alpha_composite(lamps, ((SIZE[0] - LAMPS_WIDE) // 2, LAMPS_AT))
    return out


for suffix in ("", "_glow"):
    layer(suffix).save(OUT / f"broadcast_tower{suffix}.png")
