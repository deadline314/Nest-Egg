"""Lift a character whose clothes are so dark that only an outline is left of him in a dim room (BG-158).

The recipe says how bright a tone becomes: "tone": [[from, to], ...], luminance 0 to 255, straight lines in between. The black
lines and the light accents stay, the cloth gets lighter without getting more colourful; glow layers are not touched.

    D:/ComfyUI/.venv/Scripts/python.exe tools/assets/tone_parts.py <character> ... | --test

character.json notes "toned" on the texture, so running it again changes nothing; build_character.py runs it after every cut."""
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from touch_up import ROOT, marked, read, write  # noqa: E402

WEIGHTS = np.array([0.0722, 0.7152, 0.2126], np.float32)  # pictures are read as BGR


def tone(image: np.ndarray, curve: list) -> np.ndarray:
    was, new = np.array(curve, np.float32).T
    if (np.diff(was) <= 0).any() or (np.diff(new) < 0).any():
        raise SystemExit(f"tone_parts: the curve has to rise: {curve}")
    out = image.astype(np.float32)
    light = out[..., :3] @ WEIGHTS
    out[..., :3] += (np.interp(light, was, new) - light)[..., None]  # added, not multiplied: dark blue cloth gets lighter, not bluer
    return np.clip(np.round(out), 0, 255).astype(np.uint8)


def tone_character(folder: Path, curve: list) -> list[str]:
    path = folder / "character.json"
    text, done = path.read_text(encoding="utf-8"), []
    for name, texture in json.loads(text)["textures"].items():
        if texture.get("toned"):
            continue
        file = folder / texture["file"]
        write(file, tone(read(file), curve))
        text = marked(text, name, "toned")
        done.append(f"{folder.name}/{name}: toned")
    if done:
        path.write_text(text, encoding="utf-8", newline="\n")
    return done


def test() -> None:
    curve = [[0, 0], [8, 8], [30, 60], [110, 110], [255, 255]]
    out = tone(np.array([[[4, 4, 4, 255], [45, 30, 20, 128], [30, 120, 240, 255]]], np.uint8), curve)
    assert tuple(out[0, 0]) == (4, 4, 4, 255) and tuple(out[0, 2]) == (30, 120, 240, 255)
    assert out[0, 1, 3] == 128 and 52 < out[0, 1, :3] @ WEIGHTS < 64 and int(out[0, 1, 0]) - int(out[0, 1, 2]) == 25


if __name__ == "__main__":
    if "--test" in sys.argv:
        sys.exit(test())
    names = [a for a in sys.argv[1:] if not a.startswith("-")]
    if not names:
        sys.exit(__doc__)
    for character in names:
        wanted = json.loads((ROOT / f"tools/comfyui/recipes/{character}.json").read_text(encoding="utf-8")).get("tone")
        print("\n".join(tone_character(ROOT / "art/characters" / character, wanted) if wanted else []) or f"{character}: nothing to do")
