"""晴岸晚窗的房間（BG-119）：生成圖畫了兩個掛鐘，兩個都用旁邊同一列的白牆蓋掉。
過場鏡頭的上緣正好切過鐘，留著只會在上方黑邊下露出半個鐘；牆留白。

輸入是 qwen 管線的 clearwater_late_window.webp，輸出 clearwater_late_window_room.webp（舞台用這張）。
用法：python tools/assets/build_clearwater_rooms.py
"""
import pathlib

from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[2]
SCENES = ROOT / "art/environment/scenes"
CLOCKS = ((488, 140, 606, 266), (828, 146, 926, 246))  # 原圖像素，含鐘框的陰影
DONOR_SHIFT = 130  # 往右同一高度的白牆，亮度漸層和鐘的位置一樣


def main() -> int:
    image = Image.open(SCENES / "clearwater_late_window.webp").convert("RGB")
    for x0, y0, x1, y1 in CLOCKS:
        donor = image.crop((x0 + DONOR_SHIFT, y0, x1 + DONOR_SHIFT, y1))
        mask = Image.new("L", donor.size, 0)
        ImageDraw.Draw(mask).ellipse((4, 4, donor.width - 5, donor.height - 5), fill=255)
        image.paste(donor, (x0, y0), mask.filter(ImageFilter.GaussianBlur(4)))
    out = SCENES / "clearwater_late_window_room.webp"
    image.save(out, quality=92, method=6)
    print(out.relative_to(ROOT))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
