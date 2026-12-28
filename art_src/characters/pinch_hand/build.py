"""捏紙的手（NE-531）：fine/ 是畫好的大圖；描好外框線、縮到和其他部件一樣細，
做成收帳人那一輪用的手、紙、帳本，再把捏著的手換成凜與老K的膚色，登記成角色的握法 pinch。

    python art_src/characters/pinch_hand/build.py
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageOps

import ledger
import line

ROOT = Path(__file__).resolve().parents[3]
FINE = Path(__file__).resolve().parent / "fine"
ROUND = ROOT / "art/minigames/collector_round"
TEXEL = 0.05             # 遊戲裡一個像素多大（骨架單位）
PINCH = 0.35             # collector_round.gd 的 FINGERS：0.0175 ÷ 0.05
INK = 0.1                # 外框線多粗（骨架單位），和手臂一樣
THUMB = (1.25, 12.0, (150.0, 84.0))     # 拇指放大幾倍、往下壓幾度、以虎口的哪一點為準：縮到遊戲裡還看得出是拇指壓在紙上（NE-685）
PIN = (285.0, 112.0)     # 拇指腹壓住紙的那一點；紙的邊緣推到虎口，其他手指都在紙後面
# 角色：哪隻手、縮多少（骨架單位／大圖的像素）、膚色照哪張手、手腕在圖上哪裡（往左留一截收進袖口）
WHO = {"rin": ("hand_back", 0.0135, "hand_left", (72.0, 128.0)), "old_k": ("hand_front", 0.0175, "hand", (34.0, 128.0))}


def skin(path: Path) -> np.ndarray:
    """手的膚色：不透明、偏紅的亮部的中間值。"""
    p = np.array(Image.open(path).convert("RGBA")).astype(float)
    ok = (p[..., 3] > 240) & (p[..., 0] - p[..., 2] > 40) & (p[..., 0] > 130)
    return np.median(p[ok][:, :3], axis=0)


def pressed(thumb: Image.Image) -> Image.Image:
    """拇指以虎口為準放大、往下壓。"""
    grow, degrees, (x, y) = THUMB
    c, s = np.cos(np.radians(degrees)) / grow, np.sin(np.radians(degrees)) / grow
    p = np.array(thumb.convert("RGBA")).astype("float32")
    p[..., :3] *= p[..., 3:] / 255
    out = np.stack([np.array(Image.fromarray(p[..., i]).transform(thumb.size, Image.AFFINE, (c, s, x - c * x - s * y, -s, c, y + s * x - c * y), Image.BICUBIC))
                    for i in range(4)], -1)
    out[..., :3] /= np.maximum(out[..., 3:] / 255, 1e-3)
    return Image.fromarray(np.clip(np.round(out), 0, 255).astype("uint8"))


def scaled(name: str, factor: float, ink: float, cap=False, **how) -> Image.Image:
    """大圖描線再縮小；ink 是縮小以後的線寬（像素）。"""
    source = Image.open(FINE / f"{name}.png")
    image = line.draw(pressed(source) if name == "pinch_thumb" else source, ink / factor, ink / factor * 0.5, **how)
    if cap:
        image = rounded(image, ink / factor) if name == "pinch" else ImageOps.expand(image, (CAP, 0, 0, 0), (0, 0, 0, 0))
    small = line.shrink(image, (round(image.width * factor), round(image.height * factor)))
    if name != "pinch_thumb":
        return small
    p = np.array(small)      # 拇指根部疊在手上：縮圖時邊緣亮了一圈，壓回膚色，看不出是另一層
    root = p[:, :round(p.shape[1] * 0.42)]
    root[..., :3] = np.minimum(root[..., :3], np.median(root[root[..., 3] > 250][:, :3], axis=0))
    return Image.fromarray(p)


CAP, CAP_AT = 40, 34     # 大圖往左加寬多少、手腕的圓心在大圖上的哪一欄
SMALL = 0.72      # 公會小姐的手縮成這麼大（collector_round.gd 的 HAND_SIZE），線先畫粗，縮完才不會斷


def build_round() -> None:
    for name in ("pinch", "pinch_thumb"):
        scaled(name, PINCH, INK / TEXEL).save(ROUND / f"{name}.png")
        scaled(name, PINCH, INK / TEXEL / SMALL).save(ROUND / f"{name}_small.png")
    for name in ("list_held", "receipt_held"):
        scaled(name, PINCH, INK / TEXEL * 0.7).save(ROUND / f"{name}.png")
    ledger.main()


def build_open_hands() -> None:
    """凜的左手（張開、握拳、端碗）：去背時輪廓的線斷成一粒一粒，照輪廓重描。"""
    parts = ROOT / "art/characters/rin/parts"
    line.draw(Image.open(FINE / "rin_hand_left.png"), 2.4, 1.5, closed=((0, 0, 999, 999),), wrist=10).save(parts / "hand_left.png")
    line.draw(Image.open(FINE / "rin_hand_left_grip.png"), 4.4, 3.0, closed=((55, 0, 226, 142),), wrist=3).save(parts / "hand_left_grip.png")
    line.draw(Image.open(FINE / "rin_hand_bowl.png"), 3.2, 1.5, wrist=5).save(parts / "hand_bowl.png")


def rounded(image: Image.Image, ink: float) -> Image.Image:
    """手腕端補成圓的、描上外框線（和老K平常那隻手一樣），收進鐵前臂的套口裡，轉手腕時不會露出一道直切口。圖往左加寬 CAP。"""
    p = np.array(image)
    rows = np.nonzero(p[:, CAP_AT, 3] > 128)[0]
    middle, half = (rows[0] + rows[-1]) / 2, (rows[-1] - rows[0]) / 2
    big = Image.new("RGBA", ((image.width + CAP) * 4, image.height * 4))
    box = lambda r: [v * 4 for v in (CAP + CAP_AT - r, middle - r, CAP + CAP_AT + r, middle + r)]
    draw = ImageDraw.Draw(big)
    draw.ellipse(box(half), fill=(*line.INK, 255))
    draw.ellipse(box(half - ink), fill=(*(int(v) for v in np.median(p[rows[0] + 20:rows[-1] - 20, CAP_AT:CAP_AT + 12, :3], axis=(0, 1))), 255))
    out = big.resize((image.width + CAP, image.height), Image.LANCZOS)
    p[:, :CAP_AT, 3] = 0
    out.alpha_composite(Image.fromarray(p), (CAP, 0))
    return out


def main() -> None:
    build_round()
    build_open_hands()
    for who, (bone, scale, like, wrist) in WHO.items():
        folder = ROOT / "art/characters" / who
        gain = skin(folder / f"parts/{like}.png") / skin(FINE / "pinch.png")
        path = folder / "character.json"
        spec = json.loads(path.read_text(encoding="utf8"))
        texel = spec["texture_scale"]
        factor = scale / texel
        for name, source in (("hand_pinch", "pinch"), ("hand_pinch_thumb", "pinch_thumb")):
            hand = scaled(source, factor, INK / texel, cap=who == "old_k")
            p = np.array(hand).astype(float)
            p[..., :3] = np.clip(p[..., :3] * gain, 0, 255)
            Image.fromarray(np.round(p).astype("uint8")).save(folder / f"parts/{name}.png")
            done = {"touched_up": True} if spec["textures"].get(name, {}).get("touched_up") else {}      # 膚色照調亮過的手，touch_up.py 不要再調一次
            spec["textures"][name] = {**done, "file": f"parts/{name}.png", "size": [p.shape[1], p.shape[0]], "pivot": [round((wrist[0] + (CAP if who == "old_k" else 0)) * factor, 2), round(wrist[1] * factor, 2)],
                                      "note": "art_src/characters/pinch_hand/build.py"}
        offset = [round((PIN[i] - wrist[i]) * scale, 3) for i in (0, 1)]
        part = next(p for p in spec["parts"] if p["name"] == bone)
        if who == "old_k":      # 他沒有握拳的圖：平常握東西、拿槍還是原本那隻手，只有寫明 pinch 才捏
            part.update(grip_texture=part["texture"], grip_offset=[0.0, 0.0])
        part.setdefault("grip_shapes", {})["pinch"] = {"texture": "hand_pinch", "over": "hand_pinch_thumb", "offset": offset, "bend": 60}
        path.write_text(json.dumps(spec, ensure_ascii=False, indent=2) + "\n", encoding="utf8", newline="\n")
        print(who, offset, gain.round(2))


if __name__ == "__main__":
    main()
