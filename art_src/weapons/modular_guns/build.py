"""從高解析的槍圖產生遊戲用的槍：整把、拿掉護木的槍身、護木、每個零件換上去的那一塊、法線、燈、兩種圖示，並寫回 weapons.json。

python art_src/weapons/modular_guns/build.py [槍的 id ...]
原圖在 source/（和 guns.json 的座標同一個大小）；零件的圖要和原圖對齊，換上去才不會有接縫。
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "art_src/equipment/field_weapons"))
from split import maps_for_firearm  # noqa: E402  法線和其他槍同一種算法

PAD = 1  # 圖的四周留一格透明，邊緣才有柔邊
OUT = ROOT / "art/weapons"
PARTS = OUT / "parts"


def load(name):
    pixels = np.asarray(Image.open(HERE / "source" / name).convert("RGBA"), dtype=np.float32) / 255
    pixels[..., 3] = np.where(pixels[..., 3] < 0.12, 0, pixels[..., 3])  # 去背剩下的雜點
    return pixels


def widen(pixels, width):
    return np.pad(pixels, ((0, 0), (0, max(0, width - pixels.shape[1])), (0, 0)))


def shrink(pixels, scale, highlight, rust=0.0):
    """縮到遊戲大小。先乘透明度再縮，邊緣不發灰；再把鐵管上緣的亮線和鏽色拉回來（縮小會把一條細亮線平均掉）。"""
    height, width = pixels.shape[:2]
    size = (round(width * scale), round(height * scale))
    box = (0, 0, size[0] / scale, size[1] / scale)
    flat = np.pad(np.dstack([pixels[..., :3] * pixels[..., 3:], pixels[..., 3]]), ((0, 8), (0, 8), (0, 0)))  # 除不盡時會多要半格
    small = np.dstack([np.asarray(Image.fromarray(flat[..., i]).resize(size, Image.Resampling.LANCZOS, box=box)) for i in range(4)]).clip(0, 1)
    alpha = small[..., 3:]
    rgb = np.where(alpha > 0.02, small[..., :3] / np.maximum(alpha, 0.02), 0).clip(0, 1)
    light = rgb @ np.array([0.3, 0.59, 0.11], dtype=np.float32)
    around = gaussian_filter(light * alpha[..., 0], 1.4) / np.maximum(gaussian_filter(alpha[..., 0], 1.4), 0.05)
    lift = np.clip(light - around, 0, 1) * highlight * 2.2
    rgb = rgb * (1.0 + 0.28 * highlight) + rgb / np.maximum(light, 0.05)[..., None] * lift[..., None]
    grey = rgb.mean(axis=2, keepdims=True)
    # 冷光會把鏽色壓成灰的：暖色的地方先畫濃一點，本來就灰的鐵不變。
    warm = np.clip((rgb[..., :1] - rgb[..., 2:3]) * 5 - 0.25, 0, 1)
    out = np.dstack([(grey + (rgb - grey) * (1.12 + rust * warm)).clip(0, 1), alpha])
    return np.pad(out, ((PAD, PAD), (PAD, PAD), (0, 0)))


def image(pixels):
    return Image.fromarray(np.uint8(pixels.clip(0, 1) * 255 + 0.5), "RGBA")


def save(pixels, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    picture = image(pixels)
    picture.save(path, optimize=True)
    maps_for_firearm(picture).save(path.with_name(path.stem + "_n.png"), optimize=True)


def without_pump(pixels, pump):
    """拿掉護木：後面的鐵管接回來（用旁邊同一根管子的橫斷面）。"""
    x, y, w, h = pump["rect"]
    out = pixels.copy()
    split = pump["tube_rows"][0]
    for rows, source in ((slice(y, split), pump["barrel_from"]), (slice(split, y + h), pump["tube_from"])):
        strip = pixels[rows, source[0]:source[1]]
        strip = np.concatenate([strip, strip[:, ::-1]], axis=1)  # 來回鋪，接頭看不出來
        out[rows, x:x + w] = np.tile(strip, (1, w // strip.shape[1] + 1, 1))[:, :w]
    return out


def lamp_only(pixels, lamp):
    x, y, r = lamp
    rows, columns = np.mgrid[:pixels.shape[0], :pixels.shape[1]]
    inside = np.clip((r - np.hypot(columns - x, rows - y)) / 4 + 0.5, 0, 1)
    chroma = pixels[..., :3].max(axis=2) - pixels[..., :3].min(axis=2)
    return inside * np.clip((chroma - 0.25) * 3, 0, 1)


def take_out(part, shown, slide, box, scale):
    """把會來回動的那塊（頭和簧）切成另一張，原本的地方留空或塗成洞裡的暗色。split 是頭和簧的分界。"""
    x, y, w, h = box
    moving = shown[y:y + h, x:x + w].copy()
    moving[..., :3] = moving[..., :3].clip(0, 1) ** (1 / slide.get("shine", 1.0))  # 洞裡的鐵縮小後太暗，看不出在動
    save(moving, PARTS / f"{part}_slide.png")
    rest = shown.copy()
    rest[y:y + h, x:x + w] = 0 if slide["behind"] is None else np.append(np.array(slide["behind"], dtype=np.float32) / 255, 1)
    entry = {"file": f"parts/{part}_slide.png", "at": [x, y], "split": round(slide["split"] * scale + PAD) - x, "travel": round(slide["travel"] * scale, 1), "time": slide["time"]}
    if slide.get("locks"):
        entry["locks"] = True
    return rest, entry


def build(name, gun, weapons):
    base = load(gun["source"])
    scale = gun["width"] / base.shape[1]
    lit = lamp_only(base, gun["lamp"])
    dark = base.copy()
    dark[..., :3] *= (1 - 0.72 * lit)[..., None]  # 燈沒亮的樣子畫在槍身上，亮的那一層另外疊

    def small(pixels):
        return shrink(pixels, scale, gun["highlight"], gun["rust"])

    def point(at):
        return [round(at[0] * scale + PAD, 1), round(at[1] * scale + PAD, 1)]

    def rect(box):  # 對齊整數格，切下來的邊和原圖同一格
        a, b = (np.floor(np.array(box[:2]) * scale + PAD), np.ceil((np.array(box[:2]) + box[2:]) * scale + PAD))
        return [int(a[0]), int(a[1]), int(b[0] - a[0]), int(b[1] - a[1])]

    whole = small(dark)
    save(whole, OUT / f"{name}.png")
    lamp = np.dstack([base[..., :3], lit])
    glow = np.pad(np.dstack([np.asarray(Image.fromarray(np.float32(c)).resize((whole.shape[1] - 2 * PAD, whole.shape[0] - 2 * PAD), Image.Resampling.BOX))
            for c in np.moveaxis(np.dstack([lamp[..., :3] * lamp[..., 3:], lamp[..., 3]]), 2, 0)]), ((PAD, PAD), (PAD, PAD), (0, 0)))
    glow[..., :3] = np.where(glow[..., 3:] > 0.01, glow[..., :3] / np.maximum(glow[..., 3:], 0.01), 0)
    image(glow).save(OUT / f"{name}_glow.png", optimize=True)

    pump = gun["pump"]
    gap = without_pump(dark, pump)
    save(small(gap), PARTS / f"{name}_bare.png")
    x, y, w, h = pump["rect"]
    only = np.zeros_like(dark)
    only[y:y + h, x:x + w] = dark[y:y + h, x:x + w]
    # 護木上緣後面是鐵管，不是護木：和拿掉護木的圖一樣的地方就不算。
    same = np.abs(only[..., :3] - gap[..., :3]).max(axis=2) < 0.03
    top = np.zeros(same.shape, bool)
    top[y:y + 10, x:x + w] = True
    only[..., 3] *= ~(same & top)
    box = rect(pump["rect"])
    save(small(only)[box[1]:box[1] + box[3], box[0]:box[0] + box[2]], PARTS / f"{name}_pump.png")

    entry = {"file": f"{name}.png", "glow": f"{name}_glow.png", "size": [whole.shape[1], whole.shape[0]], "grip": point(gun["grip"]),
             "foregrip": point(gun["foregrip"]), "muzzle": point(gun["muzzle"]), "texture_scale": 0.125, "style": weapons[name]["style"],
             "bare": f"parts/{name}_bare.png", "port": rect(gun["port"]), "glow_when_loaded": True, "round": gun["round"],
             "pump": {"file": f"parts/{name}_pump.png", "at": box[:2], "travel": round(pump["travel"] * scale, 1)}, "parts": {}}
    # 換零件時真正拿下來的那一塊（零件的圖會連著旁邊的管子和握把）；stock 是原本的零件，hole 是拿掉後露出的顏色。
    entry["swap"] = {slot: {key: value if key == "hole" else [rect(one) for one in value] for key, value in data.items()}
                     for slot, data in gun.get("swap", {}).items()}
    for part, data in gun["parts"].items():
        with_part = widen(load(data["source"]), base.shape[1])
        box = rect(data["region"])
        shown = small(with_part)
        box[2], box[3] = min(box[2], shown.shape[1] - box[0]), min(box[3], shown.shape[0] - box[1])
        slide = None
        if "slide" in data:
            shown, slide = take_out(part, shown, data["slide"], rect(data["slide"]["rect"]), scale)
        picture = image(shown)
        normal = maps_for_firearm(picture)
        cut = (box[0], box[1], box[0] + box[2], box[1] + box[3])
        picture.crop(cut).save(PARTS / f"{part}.png", optimize=True)
        normal.crop(cut).save(PARTS / f"{part}_n.png", optimize=True)
        entry["parts"][part] = {"file": f"parts/{part}.png", "at": box[:2]}
        if slide:
            entry["parts"][part]["slide"] = slide
        if "muzzle" in data:
            entry["parts"][part]["muzzle"] = point(data["muzzle"])
        if data.get("over"):  # 疊上去，不整塊蓋掉：旁邊有別的零件伸過來
            entry["parts"][part]["over"] = True
        for key in ("hot", "sparks"):  # 開槍後會發紅的那一段；電在上下兩緣之間跳的那一段
            if key in data:
                entry["parts"][part][key] = rect(data[key])
    weapons[name] = entry
    icons(name, whole, glow)
    large = image(shrink(base, 366 / base.shape[1], gun["highlight"] * 0.5))  # 選單的大圖直接從原圖縮，不用手上那張放大
    card = Image.new("RGBA", (384, 384))
    card.alpha_composite(large, ((384 - large.width) // 2, (384 - large.height) // 2))
    card.save(ROOT / f"art/items/icons/{name}_hd.png", optimize=True)


def icons(name, body, glow):
    """背包的小圖與地上撿的那一把：和手上同一張。"""
    lit = Image.alpha_composite(image(body), image(glow))
    lit = lit.crop(lit.getchannel("A").getbbox())

    def fit(picture, size, margin):
        ratio = min((size[0] - margin[0]) / picture.width, (size[1] - margin[1]) / picture.height)
        small_picture = picture.resize((round(picture.width * ratio), round(picture.height * ratio)), Image.Resampling.LANCZOS)
        at = ((size[0] - small_picture.width) // 2, (size[1] - small_picture.height) // 2)
        out = Image.new("RGBA", size)
        out.alpha_composite(small_picture, at)
        return out, ratio, at

    fit(lit, (64, 24), (6, 2))[0].save(ROOT / f"art/items/weapons/{name}.png", optimize=True)
    turned = image(body).rotate(18, Image.Resampling.BICUBIC, expand=True)
    bounds = turned.getchannel("A").getbbox()
    world, ratio, at = fit(turned.crop(bounds), (96, 96), (12, 12))
    world.save(ROOT / f"art/items/world/{name}.png", optimize=True)
    light = image(glow).rotate(18, Image.Resampling.BICUBIC, expand=True).crop(bounds)
    layer = Image.new("RGBA", (96, 96))
    layer.alpha_composite(light.resize((round(light.width * ratio), round(light.height * ratio)), Image.Resampling.LANCZOS), at)
    layer.save(ROOT / f"art/items/world/{name}_glow.png", optimize=True)


def main():
    guns = json.loads((HERE / "guns.json").read_text(encoding="utf-8"))["guns"]
    path = OUT / "weapons.json"
    data = json.loads(path.read_text(encoding="utf-8"))
    for name in sys.argv[1:] or guns:
        build(name, guns[name], data["weapons"])
        print(name, json.dumps(data["weapons"][name], ensure_ascii=False))
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
