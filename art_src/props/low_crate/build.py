"""後巷盡頭的矮木箱（NE-559）：碼頭那張「藍桶與木箱」右邊那只箱子，直板抽掉中段變矮，去掉上面的繩子，壓暗一階。

用法：python art_src/props/low_crate/build.py（在專案根目錄）
"""
from PIL import Image, ImageEnhance

SOURCE = "art/environment/scene_props/dock_warehouse/dock_warehouse__float_drum_crate%s.png"
OUT = "art/environment/scene_props/back_alley/back_alley__low_crate%s.png"
LEFT, RIGHT = 148, 292
TOP, TOP_END = 58, 106      # 上橫條加一截直板
BOTTOM_START, BOTTOM = 172, 237
BLEND = 10


def squat(sheet: Image.Image) -> Image.Image:
    top = sheet.crop((LEFT, TOP, RIGHT, TOP_END))
    bottom = sheet.crop((LEFT, BOTTOM_START, RIGHT, BOTTOM))
    out = Image.new("RGBA", (RIGHT - LEFT, top.height + bottom.height - BLEND))
    out.paste(top, (0, 0))
    seam = Image.new("L", bottom.size, 255)
    for y in range(BLEND):
        seam.paste(int(255 * (y + 1) / (BLEND + 1)), (0, y, bottom.width, y + 1))
    out.paste(bottom, (0, top.height - BLEND), seam)
    out.putalpha(255)
    return out


if __name__ == "__main__":
    look = ImageEnhance.Color(squat(Image.open(SOURCE % "").convert("RGBA"))).enhance(0.72)
    ImageEnhance.Brightness(look).enhance(0.8).save(OUT % "")
    squat(Image.open(SOURCE % "_n").convert("RGBA")).save(OUT % "_n")
    print(look.size)
