"""遠側的手（NE-663）：身體另一邊的手，我們看到的是手心。
捏紙、零錢、簿子用 fine/pinch.png（手指在後面、拇指在前面）；握傘柄用 bian/hands/far_fist_s55922.png（手指從後面繞到前面，東西在手的後面）。
大小照那個人自己的手，膚色也是；手套和繃帶蓋到指節，指尖露出來。登記成 hand_back 的握法 pinch、fist，沒寫握法的地方還是原本的手。

    python art_src/characters/pinch_hand/far.py
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

import build
import line

ROOT = build.ROOT
FIST = ROOT / "art_src/characters/bian/hands/far_fist_s55922.png"
FIST_BOX = (546, 180, 916, 470)      # 從手腕的切口裡面開始
FIST_WRIST = (62.0, 160.0)
FIST_HELD = (270.0, 145.0)     # 直桿穿過的地方
PINCH_WRIST = (72.0, 128.0)
NOTE = "art_src/characters/pinch_hand/far.py"
GLOVE = (52, 50, 50)
BANDAGE = (190, 178, 162)
RUBBER = (226, 140, 58)
RUBBER_LINE = (120, 62, 22)
FOLD = (120, 106, 94)
DARK = float(np.mean(line.INK))
# 誰：握法、縮多少（骨架單位／大圖的像素）、手腕到指根包著什麼顏色（None＝空手）
WHO = {
    "old_k": ("pinch", 0.0165, None),
    "yong": ("pinch", 0.019, BANDAGE),
    "collector_gunner": ("pinch", 0.0165, None),
    "flyer_mother": ("pinch", 0.0145, None),
    "egret": ("fist", 0.0132, GLOVE),
    "nurse": ("fist", 0.0118, None),
}
SHARED = {"old_k": ["old_k_robe"]}
# 包到哪裡：各張圖上，這一欄以左是手套或繃帶（握拳反過來，指尖在左邊）
WRAPPED = {"pinch": lambda x, y: x < 268 - 0.12 * (y - 110), "pinch_thumb": lambda x, y: x < 222,
           "fist": lambda x, y: ~(((x > 178) & (x < 252) & (y > 62) & (y < 256)) | ((x > 252) & (y < 72)))}
NAILS = [(262, 18, 318, 58), (186, 72, 224, 112), (174, 120, 214, 162), (178, 170, 216, 208), (192, 216, 232, 254)]      # 握拳的五片指甲：戴整隻手套時蓋掉


def fist() -> Image.Image:
    p = np.array(Image.open(FIST).convert("RGBA").crop(FIST_BOX)).astype(float)
    p[(p[..., 3] < 128) | ((p[..., 1] > p[..., 0] + 12) & (p[..., 1] > 40))] = 0      # 背景的淡影子、圖裡那根綠色的直桿
    p[..., 3] = np.where(p[..., 3] > 0, 255, 0)
    p[..., 1] = np.minimum(p[..., 1], p[..., 0])
    return Image.fromarray(p.astype("uint8"))


def skin_of(image: Image.Image) -> np.ndarray:
    p = np.array(image).astype(float)
    return np.median(p[(p[..., 3] > 240) & (p[..., 0] > 150)][:, :3], axis=0)


def cut_fists() -> None:
    """fine/fist.png 空手、fine/fist_glove.png 沒有指甲（整隻手套）。"""
    image = fist()
    image.save(build.FINE / "fist.png")
    p = np.array(image)
    for x0, y0, x1, y1 in NAILS:
        box = p[y0:y1, x0:x1]
        box[box[..., 3] > 200] = [*skin_of(image).astype(int), 255]
    Image.fromarray(p).save(build.FINE / "fist_glove.png")


def coloured(name: str, factor: float, ink: float, wrist: float, base: np.ndarray, tone: np.ndarray, wrap=None, line_tone=None, rim=False) -> Image.Image:
    """描好線、縮好的手換膚色。wrap：包著的地方的顏色，明暗照原圖；line_tone：線的顏色。"""
    p = np.array(build.scaled(name, factor, ink, wrist, rim)).astype(float)
    light = np.clip((p[..., :3].mean(2) - DARK) / (base.mean() - DARK), 0, 1.12)[..., None]
    y, x = np.mgrid[:p.shape[0], :p.shape[1]] / factor
    edge = tone * np.where(x < wrist, 1.0, 1.12)[..., None]      # 指甲只比皮膚亮一點；手腕收在袖口裡的那一截不可以亮一圈
    p[..., :3] = np.minimum(p[..., :3] * tone / base, edge) if line_tone is None else line_tone + (tone - line_tone) * np.minimum(light, 1.05)
    if wrap is not None:
        cover = WRAPPED[name](x, y) & ((wrap != BANDAGE) | (x >= wrist))      # 繃帶從手腕開始纏，前臂是皮膚
        dark = np.array(line.INK, float)
        p[cover, :3] = (dark + (np.array(wrap) - dark) * np.minimum(light, 1.05))[cover]
    return Image.fromarray(np.clip(p, 0, 255).round().astype("uint8"))


def bandage_folds(image: Image.Image, factor: float) -> Image.Image:
    """繃帶一圈一圈的折線：比外框線細、淡。"""
    k = 4
    over = Image.new("RGBA", (image.width * k, image.height * k), (*FOLD, 0))
    d = ImageDraw.Draw(over)
    for x in (76, 88, 112, 142, 162, 196, 222):
        d.line([(v * factor * k, h * factor * k) for v, h in ((x + 20, 10), (x + 4, 80), (x - 4, 130), (x + 10, 225))], fill=(*FOLD, 255), width=k, joint="curve")
    o = np.array(over.resize(image.size, Image.BOX)).astype(float)
    own = np.array(image).astype(float)
    a = o[..., 3:] / 255 * ((own[..., 3:] > 200) & (own[..., :3].mean(2, keepdims=True) > 110) & (np.mgrid[:image.height, :image.width][1] / factor < 236)[..., None])
    own[..., :3] += (np.array(FOLD) - own[..., :3]) * a
    return Image.fromarray(own.round().astype("uint8"))


def build_far() -> None:
    for who, (kind, scale, wrap) in WHO.items():
        folder = ROOT / "art/characters" / who
        spec = json.loads((folder / "character.json").read_text(encoding="utf8"))
        texel = spec["texture_scale"]
        factor = scale / texel
        own = next(p for p in spec["parts"] if p["name"] == "hand_back")["texture"]
        tone = build.skin(folder / spec["textures"][own]["file"])
        wrist, held = (FIST_WRIST, FIST_HELD) if kind == "fist" else (PINCH_WRIST, build.PIN)
        base = skin_of(Image.open(build.FINE / f"{kind}.png"))
        names = {kind: f"hand_far_{kind}", **({"pinch_thumb": "hand_far_thumb"} if kind == "pinch" else {})}
        for name, saved in names.items():
            image = coloured(name, factor, build.INK / texel, wrist[0] if name == kind else 0, base, tone, wrap, rim=who == "old_k")      # 老K的手腕收進鐵前臂的套口，要有外框線
            if wrap == BANDAGE:
                image = bandage_folds(image, factor)
            image.save(folder / f"parts/{saved}.png")
        size = list(Image.open(folder / f"parts/{names[kind]}.png").size)
        for body in [who, *SHARED.get(who, [])]:
            path = ROOT / "art/characters" / body / "character.json"
            spec = json.loads(path.read_text(encoding="utf8"))
            for saved in names.values():
                spec["textures"][saved] = {"file": f"{'' if body == who else f'../{who}/'}parts/{saved}.png", "size": size, "pivot": [round(wrist[i] * factor, 2) for i in (0, 1)], "touched_up": True, "note": NOTE}
            part = next(p for p in spec["parts"] if p["name"] == "hand_back")
            part.update(grip_texture=part["texture"], grip_offset=[0.0, 0.0])      # 沒寫握法時照舊用原本那隻手（拿槍的敵人不變）
            shape = {"texture": names[kind], "offset": [round((held[i] - wrist[i]) * scale, 3) for i in (0, 1)], "bend": 60}
            part["grip_shapes"] = {kind: {**shape, **({"over": "hand_far_thumb"} if kind == "pinch" else {})}}
            path.write_text(json.dumps(spec, ensure_ascii=False, indent=2) + "\n", encoding="utf8", newline="\n")
        print(who, kind, size, part["grip_shapes"][kind]["offset"])


def build_rubber() -> None:
    """橡膠手套的遠側手：和 art/props/rubber_gloves/hand.png 同一個畫布、同一個手腕（換零件時只換圖）。"""
    size, pivot, factor, k = (141, 79), (33.51, 39.05), 0.27, 3
    base = skin_of(Image.open(build.FINE / "fist_glove.png"))
    hand = coloured("fist_glove", factor * k, build.INK / 0.05 * k * 1.35, FIST_WRIST[0], base, np.array(RUBBER, float), None, np.array(RUBBER_LINE, float))
    sheet = Image.new("RGBA", (size[0] * k, size[1] * k))
    sheet.alpha_composite(hand, (round((pivot[0] - FIST_WRIST[0] * factor) * k), max(0, round((pivot[1] - FIST_WRIST[1] * factor) * k))))
    sheet.convert("RGBa").resize(size, Image.BOX).convert("RGBA").save(ROOT / "art/props/rubber_gloves/hand_far.png")


if __name__ == "__main__":
    cut_fists()
    build_far()
    build_rubber()
