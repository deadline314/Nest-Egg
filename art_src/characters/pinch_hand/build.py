"""捏紙的手（NE-531）：fine/ 是畫好的大圖；描好外框線、縮到和其他部件一樣細，
做成收帳人那一輪用的手、紙、帳本，再把捏著的手換成凜與老K的膚色，登記成角色的握法 pinch。

    python art_src/characters/pinch_hand/build.py
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image

import line

ROOT = Path(__file__).resolve().parents[3]
FINE = Path(__file__).resolve().parent / "fine"
ROUND = ROOT / "art/minigames/collector_round"
TEXEL = 0.05             # 遊戲裡一個像素多大（骨架單位）
PINCH, LEDGER = 0.35, 0.704       # collector_round.gd 的 FINGERS：0.0175 ÷ 0.05、0.0352 ÷ 0.05
INK = 0.1                # 外框線多粗（骨架單位），和手臂一樣
PIN = (273.0, 92.0)      # 食指和拇指夾住紙的那一點
# 角色：哪隻手、縮多少（骨架單位／大圖的像素）、膚色照哪張手、手腕在圖上哪裡（往左留一截收進袖口）
WHO = {"rin": ("hand_back", 0.0107, "hand_left", (72.0, 128.0)), "old_k": ("hand_front", 0.0128, "hand", (34.0, 128.0))}


def skin(path: Path) -> np.ndarray:
    """手的膚色：不透明、偏紅的亮部的中間值。"""
    p = np.array(Image.open(path).convert("RGBA")).astype(float)
    ok = (p[..., 3] > 240) & (p[..., 0] - p[..., 2] > 40) & (p[..., 0] > 130)
    return np.median(p[ok][:, :3], axis=0)


def scaled(name: str, factor: float, ink: float, **how) -> Image.Image:
    """大圖描線再縮小；ink 是縮小以後的線寬（像素）。"""
    image = line.draw(Image.open(FINE / f"{name}.png"), ink / factor, ink / factor * 0.5, **how)
    return line.shrink(image, (round(image.width * factor), round(image.height * factor)))


SMALL = 0.72      # 公會小姐的手縮成這麼大（collector_round.gd 的 HAND_SIZE），線先畫粗，縮完才不會斷


def build_round() -> None:
    for name in ("pinch", "pinch_thumb"):
        scaled(name, PINCH, INK / TEXEL).save(ROUND / f"{name}.png")
        scaled(name, PINCH, INK / TEXEL / SMALL).save(ROUND / f"{name}_small.png")
    for name in ("list_held", "receipt_held"):
        scaled(name, PINCH, INK / TEXEL * 0.7).save(ROUND / f"{name}.png")
    fingers = scaled("ledger_fingers", LEDGER, INK / TEXEL, wrist=150)
    book = line.shrink(Image.open(FINE / "ledger_hand.png"), fingers.size)
    book.alpha_composite(fingers)
    fingers.save(ROUND / "ledger_fingers.png")
    book.save(ROUND / "ledger_hand.png")


def build_open_hands() -> None:
    """凜的左手（張開、握拳、端碗）：去背時輪廓的線斷成一粒一粒，照輪廓重描。"""
    parts = ROOT / "art/characters/rin/parts"
    line.draw(Image.open(FINE / "rin_hand_left.png"), 2.4, 1.5, closed=((0, 0, 999, 999),), wrist=10).save(parts / "hand_left.png")
    line.draw(Image.open(FINE / "rin_hand_left_grip.png"), 4.4, 3.0, closed=((55, 0, 226, 142),), wrist=3).save(parts / "hand_left_grip.png")
    line.draw(Image.open(FINE / "rin_hand_bowl.png"), 3.2, 1.5, wrist=5).save(parts / "hand_bowl.png")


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
            p = np.array(scaled(source, factor, INK / texel)).astype(float)
            p[..., :3] = np.clip(p[..., :3] * gain, 0, 255)
            Image.fromarray(np.round(p).astype("uint8")).save(folder / f"parts/{name}.png")
            done = {"touched_up": True} if spec["textures"].get(name, {}).get("touched_up") else {}      # 膚色照調亮過的手，touch_up.py 不要再調一次
            spec["textures"][name] = {**done, "file": f"parts/{name}.png", "size": [p.shape[1], p.shape[0]], "pivot": [round(v * factor, 2) for v in wrist],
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
