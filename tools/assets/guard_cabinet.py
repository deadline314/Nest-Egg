#!/usr/bin/env python3
"""倉庫入口的守衛櫃（NE-637）：收帳人的槍櫃裡掛著收合的護板，拿走後換回空的那一張。

護板用凜手上那一副的同一組圖（art/equipment/forearm_deflector），比例也和手上一樣。用法：python tools/assets/guard_cabinet.py
"""
from pathlib import Path

from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
RACKS = ROOT / "art/environment/scene_props/weapon_racks"
PARTS = ROOT / "art/equipment/forearm_deflector"
SCALE = 0.4  # 手上的長板 25 個世界像素，櫃子每世界像素 10 貼圖像素
HANG_AT = (151, 112)  # 兩根掛桿的中間


def part(name: str) -> Image.Image:
    image = Image.open(PARTS / f"{name}.png").convert("RGBA")
    return image.resize((round(image.width * SCALE), round(image.height * SCALE)), Image.LANCZOS)


def main() -> None:
    cabinet = Image.open(RACKS / "weapon_racks__collector_cabinet.png").convert("RGBA")
    normal = Image.open(RACKS / "weapon_racks__collector_cabinet_n.png").convert("RGBA")
    guard = Image.new("RGBA", (260, 60))
    guard.alpha_composite(part("root"), (8, 6))
    guard.alpha_composite(part("cuff"), (24, 7))
    guard = guard.rotate(-90, expand=True)
    at = (HANG_AT[0] - guard.width // 2, HANG_AT[1])
    shadow = Image.new("RGBA", cabinet.size)
    shadow.paste((0, 0, 0, 120), (at[0] + 6, at[1] + 6), guard.getchannel("A"))
    result = cabinet.copy()
    result.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(4)))
    result.alpha_composite(guard, at)
    result.putalpha(cabinet.getchannel("A"))
    result.save(RACKS / "weapon_racks__guard_cabinet.png")
    bumps = normal.copy()
    bumps.paste(Image.new("RGBA", guard.size, (128, 128, 255, 255)), at, guard.getchannel("A").point(lambda a: 255 if a > 127 else 0))
    bumps.putalpha(normal.getchannel("A"))
    bumps.save(RACKS / "weapon_racks__guard_cabinet_n.png")


if __name__ == "__main__":
    main()
