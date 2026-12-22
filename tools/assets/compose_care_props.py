"""NE-570、NE-571 的三件擺設，都用現有的圖組成，不另外生圖：

    python tools/assets/compose_care_props.py

revival_lounge__hat_coat_rack_jacket：門邊的衣帽架掛上凜的外套（角色身上那件外套的零件）。
pawnshop_bathroom__heat_lamp_rack_wet：老 K 換好以後的架子——毛巾和睡袍拿走，掛著他的濕外套。
radio_workbench__worn_stool_alone：木凳與靠墊那張圖只留凳子（凜把凳子提走時，旁邊的油壺不能跟著飄起來）。
濕外套的底圖（wet_coat.png）是唯一生成的一張，來源記在 art_src/characters/old_k_robe/source.json。
"""
import shutil
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from qwen_matte import normal_map

ROOT = Path(__file__).resolve().parents[2]
PROPS = ROOT / "art/environment/scene_props"
RIN = ROOT / "art/characters/rin/parts"
WET_COAT = ROOT / "art_src/characters/old_k_robe/wet_coat.png"
INK = (14, 10, 24)


def smooth(alpha: Image.Image, radius: float) -> Image.Image:
    return alpha.filter(ImageFilter.GaussianBlur(radius)).point(lambda v: max(0, min(255, (v - 96) * 4)))


def rin_part(name: str, drop=None) -> Image.Image:
    data = np.array(Image.open(RIN / f"{name}.png").convert("RGBA"))
    rows, cols = np.mgrid[0:data.shape[0], 0:data.shape[1]]
    color = data[..., :3].astype(int)
    lining = (color.min(-1) > 120) & (data[..., 3] > 0)          # 領口裡露出的白襯衫
    skin_tight = (color[..., 1] > color[..., 0] + 25) & (color[..., 1] > 70)  # 外套外面的青色衣襬
    data[lining, :3] = (38, 20, 56)
    data[skin_tight] = 0
    if drop is not None:
        data[drop(cols, rows, color)] = 0
    return Image.fromarray(data)


def rack_with_jacket() -> Image.Image:
    rack = Image.open(PROPS / "revival_lounge/revival_lounge__hat_coat_rack.png").convert("RGBA")
    up = 3
    size = ((rack.width + 16) * up, rack.height * up)
    big = Image.new("RGBA", size)
    big.alpha_composite(rack.resize((rack.width * up, rack.height * up), Image.LANCZOS))
    coat = Image.new("RGBA", size)

    def hang(image: Image.Image, at: tuple, angle: float, scale: float) -> None:
        image = image.resize((round(image.width * scale), round(image.height * scale)), Image.LANCZOS)
        coat.alpha_composite(image.rotate(angle, expand=True, resample=Image.BICUBIC), (round(at[0] * up), round(at[1] * up)))

    # 遠側的衣領和衣襬下的裡衣不要；袖子推到手肘，和她穿著時一樣
    jacket = rin_part("armor_jacket", lambda x, y, c: ((x > 104 + y * 0.2) & (y < 78)) | ((x > 126) & (y < 112)) | (y > 338))
    is_pink = lambda x, y, c: (x < 30) & (y > 185) & (c[..., 0] > 120)
    hang(jacket, (63, 36), -4, 1.2)
    hang(rin_part("jacket_sleeve_lower"), (62.5, 131), 0, 1.03)
    hang(rin_part("jacket_sleeve_upper", is_pink), (59, 53), 2, 1.1)
    data = np.array(coat)
    hole = data[..., 3] < 250
    alpha = smooth(coat.getchannel("A").filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5)), 2.2)
    grown = smooth(coat.getchannel("A").filter(ImageFilter.MaxFilter(9)), 2.2)
    data[hole, :3] = INK
    data[..., 3] = np.array(alpha)
    outline = Image.new("RGBA", size, INK + (0,))
    outline.putalpha(grown)
    outline.alpha_composite(Image.fromarray(data))
    big.alpha_composite(outline)
    return big.resize((rack.width + 16, rack.height), Image.LANCZOS)


def rack_after_care() -> Image.Image:
    source = Image.open(PROPS / "pawnshop_bathroom/pawnshop_bathroom__heat_lamp_rack.png").convert("RGBA")
    up, left, top = 3, 5, 12
    size = (512, 1248)
    base = Image.new("RGBA", size)
    base.alpha_composite(source.resize((source.width * up, source.height * up), Image.LANCZOS), (left, top))
    out = Image.new("RGBA", size)
    # 毛巾桿＝原圖的上桿；兩根柱子＝原圖的左柱和它的鏡像（右柱原本被睡袍蓋住）
    rail = Image.new("RGBA", (390, 36))
    rail.paste(base.crop((66, 240, 106, 276)), (0, 0))
    rail.paste(base.crop((106, 240, 232, 276)).resize((350, 36)), (40, 0))
    out.alpha_composite(rail.resize((390, 28), Image.LANCZOS), (52, 384))
    post = np.array(base.crop((0, 205, 66, 1240)))
    post[:, 63:, 3] = 0
    post = Image.fromarray(post)
    out.alpha_composite(post, (0, 205))
    out.alpha_composite(post.transpose(Image.FLIP_LEFT_RIGHT), (422, 205))
    out.alpha_composite(base.crop((0, 0, size[0], 274)))
    hook = ImageDraw.Draw(out)
    hook.line([(388, 270), (389, 292)], fill=(24, 24, 34, 255), width=7)
    hook.line([(388, 270), (389, 292)], fill=(120, 150, 160, 255), width=3)
    out.alpha_composite(Image.open(WET_COAT).convert("RGBA"))
    return out.crop((left, top, left + source.width * up, top + source.height * up)).resize(source.size, Image.LANCZOS)


def stool_alone() -> Image.Image:
    source = Image.open(PROPS / "radio_workbench/radio_workbench__worn_stool.png").convert("RGBA")
    gap = 165                 # 凳腳和油壺之間那幾行全透明
    if np.asarray(source)[:, gap, 3].any():
        raise ValueError("木凳與靠墊的圖換過了：第 165 行不再是凳子和油壺之間的空隙")
    return source.crop((0, 0, gap, source.height))


def save(image: Image.Image, path: Path) -> None:
    image.save(path)
    rgba = np.asarray(image, dtype=np.float32) / 255.0
    Image.fromarray((normal_map(rgba) * 255.0 + 0.5).clip(0, 255).astype(np.uint8)).save(path.with_name(path.stem + "_n.png"))
    print(f"wrote {path.relative_to(ROOT)} {image.size}")


if __name__ == "__main__":
    save(stool_alone(), PROPS / "radio_workbench/radio_workbench__worn_stool_alone.png")
    bath = PROPS / "pawnshop_bathroom/pawnshop_bathroom__heat_lamp_rack"
    save(rack_with_jacket(), PROPS / "revival_lounge/revival_lounge__hat_coat_rack_jacket.png")
    save(rack_after_care(), bath.with_name(bath.name + "_wet.png"))
    shutil.copyfile(bath.with_name(bath.name + "_glow.png"), bath.with_name(bath.name + "_wet_glow.png"))   # 暖燈沒有動
