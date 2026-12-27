"""捏紙的手（NE-531）：把收帳人那一輪畫好的兩層（手指和手掌、拇指）換成凜與老K的膚色，登記成角色的握法 pinch。

    python art_src/characters/pinch_hand/build.py
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
SOURCE = ROOT / "art/minigames/collector_round"
PIN = (273.0, 92.0)      # 食指和拇指夾住紙的那一點
# 角色：哪隻手、縮多少（骨架單位／像素）、膚色照哪張手、手腕在圖上哪裡（往左留一截收進袖口）
WHO = {"rin": ("hand_back", 0.0107, "hand_left", (72.0, 128.0)), "old_k": ("hand_front", 0.0128, "hand", (34.0, 128.0))}


def skin(path: Path) -> np.ndarray:
    """手的膚色：不透明、偏紅的亮部的中間值。"""
    p = np.array(Image.open(path).convert("RGBA")).astype(float)
    ok = (p[..., 3] > 240) & (p[..., 0] - p[..., 2] > 40) & (p[..., 0] > 130)
    return np.median(p[ok][:, :3], axis=0)


def main() -> None:
    for who, (bone, scale, like, wrist) in WHO.items():
        folder = ROOT / "art/characters" / who
        gain = skin(folder / f"parts/{like}.png") / skin(SOURCE / "pinch.png")
        path = folder / "character.json"
        spec = json.loads(path.read_text(encoding="utf8"))
        for name, source in (("hand_pinch", "pinch"), ("hand_pinch_thumb", "pinch_thumb")):
            p = np.array(Image.open(SOURCE / f"{source}.png").convert("RGBA")).astype(float)
            p[..., :3] = np.clip(p[..., :3] * gain, 0, 255)
            Image.fromarray(np.round(p).astype("uint8")).save(folder / f"parts/{name}.png")
            spec["textures"][name] = {"file": f"parts/{name}.png", "size": [p.shape[1], p.shape[0]], "pivot": list(wrist), "texture_scale": scale,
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
