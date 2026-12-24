"""夜班工人脫了鞋的腳（ST-90）：襪子用阿渡（wataru）現成畫好的那隻腳，對齊夜班工人的支點與腳底；另外把靴子從腳上「拿下來」（去掉褲管、補上鞋口）。
用法：python tools/assets/draw_socked_foot.py（要 Pillow）；輸出在 art/characters/night_worker/shoes_off/。"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance

ART = Path(__file__).resolve().parents[2] / "art/characters"
OUT = ART / "night_worker/shoes_off"
SOCK_PIVOT, BOOT_PIVOT = (25.68, 10.5), (57.25, 53.95)   # 兩個人 character.json 的 foot.pivot
SOCK_SOLE, BOOT_SOLE = 57, 131
INK = (26, 24, 30, 255)


def sock(size):
    """放大到腳底和靴底同一條線，腳踝才不會短一截。"""
    source = Image.open(ART / "wataru/parts/foot.png").convert("RGBA")
    scale = (BOOT_SOLE - BOOT_PIVOT[1]) / (SOCK_SOLE - SOCK_PIVOT[1])
    source = source.resize((round(source.width * scale), round(source.height * scale)), Image.LANCZOS)
    alpha = source.getchannel("A")
    source = ImageEnhance.Brightness(source.convert("RGB")).enhance(0.62)   # 踩過整條街的襪子
    source.putalpha(alpha)
    image = Image.new("RGBA", size)
    image.alpha_composite(source, (round(BOOT_PIVOT[0] - SOCK_PIVOT[0] * scale), round(BOOT_PIVOT[1] - SOCK_PIVOT[1] * scale)))
    return image


def boot(foot):
    """靴子本身：褲管那一截擦掉，鞋口畫成看得到裡面的橢圓。"""
    image = foot.copy()
    mask = Image.new("L", image.size, 255)
    ImageDraw.Draw(mask).polygon([(0, 0), (186, 0), (186, 14), (96, 16), (12, 24), (0, 24)], fill=0)
    image.putalpha(Image.composite(image.getchannel("A"), Image.new("L", image.size), mask))
    ImageDraw.Draw(image).ellipse([14, 12, 98, 32], fill=(34, 27, 26, 255), outline=INK, width=4)
    return image


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    foot = Image.open(ART / "night_worker/parts/foot.png").convert("RGBA")
    sock(foot.size).save(OUT / "sock.png")
    boot(foot).save(OUT / "boot.png")
