#!/usr/bin/env python3
"""Kneel/half-squat pose parts for a rig whose long coat skirt is painted on the thighs.

With the skirt on leg_upper, a horizontal thigh carries the coat out like a flat board. These parts
move the skirt onto the hip bone so it hangs under gravity, and give the legs plain trouser pieces:
  pelvis_coat.png        pelvis + both thigh panels + the hem band from leg_lower, in the standing
                         arrangement, with the part below --keep shortened so the hem ends --hem
                         world px under the hip (a kneeling hip is only about one thigh above the floor)
  leg_upper_trouser.png  a trouser thigh built from leg_lower's trouser rows (same size and pivot as leg_upper)
  leg_lower_trouser.png  leg_lower with the coat hem band at its top repainted as trouser
Each comes with a matching _n normal map. The back-leg pieces baked into pelvis_coat carry the back
leg's tint, since the pelvis slot is drawn untinted.

Usage: python tools/coat_drape_parts.py <character.json> <out dir> [--band=36] [--hem=12.5] [--keep=60]
--band is the number of rows at the top of leg_lower that are coat rather than trouser (ch2_greycoat: 36).
Prints the texture entries to paste into the skin's "textures".
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]


def load(base: Path, file: str, normal: bool) -> np.ndarray:
    path = base / file
    if normal:
        path = path.with_name(path.stem + "_n" + path.suffix)
    return np.array(Image.open(path).convert("RGBA")).astype(np.float32)


def paste(dst: np.ndarray, src: np.ndarray, x: int, y: int, tint: float = 1.0) -> None:
    """Alpha-over src onto dst at (x, y); tint multiplies colour only."""
    h, w = src.shape[:2]
    region = dst[y:y + h, x:x + w]
    a = src[..., 3:4] / 255.0
    colour = src[..., :3] * tint
    region[..., :3] = colour * a + region[..., :3] * (1 - a)
    region[..., 3:4] = src[..., 3:4] + region[..., 3:4] * (1 - a)


def resize(img: np.ndarray, w: int, h: int) -> np.ndarray:
    return np.array(Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).resize((w, h), Image.LANCZOS)).astype(np.float32)


def save(img: np.ndarray, path: Path) -> None:
    Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(path, optimize=True)


def main(argv: list[str]) -> int:
    skin_path, out_dir = Path(argv[0]), Path(argv[1])
    opts = {a.split("=", 1)[0]: float(a.split("=", 1)[1]) for a in argv[2:] if "=" in a}
    band, hem, keep = int(opts.get("--band", 36)), opts.get("--hem", 12.5), int(opts.get("--keep", 60))
    skin = json.loads(skin_path.read_text(encoding="utf-8"))
    rig = json.loads((ROOT / skin["rig"].replace("res://", "")).read_text(encoding="utf-8"))
    bones = {b["name"]: np.array(b["pos"], np.float32) for b in rig["bones"]}
    parts = {p["name"]: p for p in skin["parts"]}
    tex, scale, base = skin["textures"], float(skin["texture_scale"]), skin_path.parent
    piv = {k: np.array(v["pivot"], np.float32) for k, v in tex.items()}
    back_tint = float(parts["leg_back_upper"].get("tint", 1.0))
    knee = bones["leg_front_lower"] / scale
    out_dir.mkdir(parents=True, exist_ok=True)
    entries = {}
    cut = band + 2  # two blended rows between coat and trouser
    # Keep only the coat in the band: the dark trouser top it overlaps stays on the shin piece.
    colour_band = load(base, tex["leg_lower"]["file"], False)[:cut]
    coat_in_band = (colour_band[..., :3] @ np.array([0.299, 0.587, 0.114], np.float32)) >= 60
    for normal in (False, True):
        pelvis, thigh, shin = (load(base, tex[k]["file"], normal) for k in ("pelvis", "leg_upper", "leg_lower"))
        # Trouser source: the shin rows just under the coat band, cropped to their columns.
        rows = shin[cut:cut + 100]
        cols = np.where((rows[..., 3] > 200).any(0))[0]
        trouser = rows[:, cols.min():cols.max() + 1]
        # leg_lower_trouser: repaint the band with the trouser rows directly beneath it.
        shin_t = shin.copy()
        shin_t[:cut] = 0
        shin_t[:cut, cols.min():cols.max() + 1] = shin[cut:2 * cut, cols.min():cols.max() + 1][::-1]
        # leg_upper_trouser: a tube along the bone, a little wider than the shin, rounded at the hip.
        th = np.zeros_like(thigh)
        tw = int(trouser.shape[1] * 1.1)
        cx = int(round(piv["leg_upper"][0] + (cols.min() + cols.max()) / 2 - piv["leg_lower"][0]))
        top, bottom = int(piv["leg_upper"][1]) - tw // 2, thigh.shape[0]
        tube = resize(trouser, tw, bottom - top)
        yy, xx = np.mgrid[0:bottom - top, 0:tw]
        r = tw / 2
        tube[..., 3] *= ((yy >= r) | ((xx - r + 0.5) ** 2 + (yy - r + 0.5) ** 2 <= r * r)).astype(np.float32)
        x0 = max(cx - tw // 2, 0)
        tube = tube[:, : th.shape[1] - x0]
        th[top:bottom, x0:x0 + tube.shape[1]] = tube
        # pelvis_coat: the standing coat around the hip, origin at hip (pad keeps everything on canvas).
        back = bones["leg_back_upper"] / scale
        left = int(np.ceil(max(piv["pelvis"][0], piv["leg_upper"][0] - back[0], piv["leg_upper"][0])))
        right = int(np.ceil(max(pelvis.shape[1] - piv["pelvis"][0], thigh.shape[1] - piv["leg_upper"][0])))
        up = int(np.ceil(max(piv["pelvis"][1], piv["leg_upper"][1])))
        down = int(np.ceil(knee[1] + cut - piv["leg_lower"][1]))
        canvas = np.zeros((up + down, left + right, 4), np.float32)
        hip = np.array([left, up], np.float32)
        band_img = shin[:cut].copy()
        band_img[..., 3] *= coat_in_band

        def at(p: np.ndarray, pivot: np.ndarray) -> tuple[int, int]:
            q = np.round(hip + p - pivot).astype(int)
            return int(q[0]), int(q[1])

        paste(canvas, thigh, *at(back, piv["leg_upper"]), tint=1.0 if normal else back_tint)
        paste(canvas, band_img, *at(back + knee, piv["leg_lower"]), tint=1.0 if normal else back_tint)
        paste(canvas, pelvis, *at(np.zeros(2, np.float32), piv["pelvis"]))
        paste(canvas, thigh, *at(np.zeros(2, np.float32), piv["leg_upper"]))
        paste(canvas, band_img, *at(knee, piv["leg_lower"]))
        target = int(round(hem / scale))
        if target < down:
            upper = canvas[: up + keep]
            lower = resize(canvas[up + keep:], canvas.shape[1], target - keep)
            canvas = np.concatenate([upper, lower])
        suffix = "_n" if normal else ""
        for name, img, pivot in (("pelvis_coat", canvas, hip), ("leg_upper_trouser", th, piv["leg_upper"]), ("leg_lower_trouser", shin_t, piv["leg_lower"])):
            save(img, out_dir / f"{name}{suffix}.png")
            entries[name] = {"size": [img.shape[1], img.shape[0]], "pivot": [round(float(pivot[0]), 2), round(float(pivot[1]), 2)]}
    print(json.dumps(entries, indent=1))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
