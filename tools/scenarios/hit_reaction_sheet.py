"""把 hit_reaction_film 拍的逐格圖拼成一張：每一列是一種情況。用法：hit_reaction_sheet.py <輸出.jpg> <高度> <標題=資料夾:敵人_情況> ..."""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

out, height, rows = Path(sys.argv[1]), int(sys.argv[2]), sys.argv[3:]
font = ImageFont.truetype("C:/Windows/Fonts/msjh.ttc", 15)
strips = []
for row in rows:
    title, source = row.split("=", 1)
    folder, name = source.rsplit(":", 1)
    images = [Image.open(p).convert("RGB") for p in sorted(Path(folder).glob(f"{name}_[0-9][0-9].png"))]
    images = [i.resize((round(i.width * height / i.height), height), Image.LANCZOS) for i in images]
    strip = Image.new("RGB", (sum(i.width + 2 for i in images), height + 20), (18, 18, 22))
    ImageDraw.Draw(strip).text((4, 1), title, font=font, fill=(230, 230, 230))
    x = 0
    for image in images:
        strip.paste(image, (x, 20))
        x += image.width + 2
    strips.append(strip)
sheet = Image.new("RGB", (max(s.width for s in strips), sum(s.height for s in strips)), (18, 18, 22))
y = 0
for strip in strips:
    sheet.paste(strip, (0, y))
    y += strip.height
sheet.save(out, quality=88)
print(out, sheet.size)
