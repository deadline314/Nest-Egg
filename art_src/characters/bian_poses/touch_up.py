"""Hand touch-ups on the refined torso parts, all of them in places the hanging arm covers and a lifted arm shows (NE-559).

    python art_src/characters/bian_poses/touch_up.py        the recipes call it (source_rebuilds), after the parts are refined

- both outfits: the outline of the back, which the sleeve covered
- with the coat: the folds run on under the arm
- without the coat: the local edit left the rolled sleeve on the ribs; the side of the vest is drawn there instead
"""
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

CHARACTERS = Path(__file__).resolve().parents[1]
INK = (15, 17, 21)
WIDTH, ROWS = 3, (290, 581)  # the rows the sleeve covered, down to the end of the torso part
FINE = 4                     # drawn this much larger, then reduced
CLOTH, SHADE, WEBBING, FRAY = (80, 74, 59), (62, 57, 44), (50, 45, 36), (140, 131, 111)
BACK = [(359, 366), (364, 392), (372, 415), (378, 440), (384, 470), (391, 505), (398, 540), (406, 577)]
ARMHOLE = [(359, 366), (368, 381), (380, 393), (398, 403), (422, 409), (446, 408), (466, 402), (480, 393), (490, 383)]
FRONT = [(486, 400), (481, 420), (481, 440), (479, 470), (474, 500), (472, 530), (476, 553)]


def vest_side(torso: np.ndarray) -> np.ndarray:
    big = Image.new("RGBA", (torso.shape[1] * FINE, torso.shape[0] * FINE))
    draw = ImageDraw.Draw(big)
    at = lambda points: [(x * FINE, y * FINE) for x, y in points]  # noqa: E731
    panel = ARMHOLE + FRONT + BACK[::-1]
    draw.polygon(at(panel), fill=CLOTH)
    draw.polygon(at([(372, 415), (400, 428), (436, 440), (481, 432), (479, 470), (474, 500), (472, 530), (476, 553), (406, 577), (398, 540), (384, 470)]), fill=SHADE)
    draw.polygon(at([(379, 447), (430, 451), (482, 447), (479, 479), (430, 483), (387, 480)]), fill=WEBBING)
    for line, width in (([(379, 447), (430, 451), (482, 447)], 1.6), ([(387, 480), (430, 483), (479, 479)], 1.6), ([(406, 577), (440, 567), (476, 553)], 2.4),
                        ([(436, 409), (432, 428), (434, 446)], 1.0), ([(404, 486), (412, 520), (416, 566)], 1.0), ([(452, 486), (449, 520), (453, 556)], 1.0)):
        draw.line(at(line), fill=INK, width=round(width * FINE), joint="curve")
    along = np.linspace(0, len(ARMHOLE) - 1, 60)
    torn = np.random.default_rng(559).uniform(-1.6, 1.6, along.size)
    fray = [(np.interp(t, range(len(ARMHOLE)), [p[0] for p in ARMHOLE]), np.interp(t, range(len(ARMHOLE)), [p[1] for p in ARMHOLE]) + d) for t, d in zip(along, torn)]
    draw.line(at([(x, y + 1.5) for x, y in fray]), fill=INK, width=round(5.5 * FINE))
    draw.line(at(ARMHOLE), fill=FRAY, width=3 * FINE, joint="curve")
    draw.line(at(fray), fill=FRAY, width=round(2.4 * FINE))
    drawn = np.array(big.resize((torso.shape[1], torso.shape[0]), Image.LANCZOS))
    out = torso.copy()
    ys = np.arange(torso.shape[0])
    edge = np.interp(ys, [p[1] for p in BACK], [p[0] for p in BACK])
    for y in range(BACK[0][1], BACK[-1][1]):
        out[y, :int(edge[y]), 3] = 0  # the sleeve hung out behind his back
    cover = drawn[..., 3:].astype(np.float32) / 255.0
    out[..., :3] = np.round(out[..., :3] * (1 - cover) + drawn[..., :3] * cover)
    out[..., 3] = np.maximum(out[..., 3], np.where(drawn[..., 3] > 127, drawn[..., 3], 0))
    return out


def coat_folds(torso: np.ndarray) -> np.ndarray:
    """The joint plug is one flat colour with a round edge: let the shading above and the folds below run into it."""
    values, counts = np.unique(torso[ROWS[0]:ROWS[1], 380:480, :3].reshape(-1, 3), axis=0, return_counts=True)
    plug = values[counts.argmax()].astype(np.float32)
    flat = (np.abs(torso[..., :3] - plug).max(axis=2) < 2) & (torso[..., 3] > 127)
    flat = cv2.morphologyEx(flat.astype(np.uint8), cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
    _, labels, stats, _ = cv2.connectedComponentsWithStats(flat)
    largest = 1 + stats[1:, cv2.CC_STAT_AREA].argmax() if len(stats) > 1 else 0
    if not largest or stats[largest, cv2.CC_STAT_AREA] < 5000:
        return torso  # already done
    flat = (labels == largest).astype(np.uint8)
    flat = cv2.dilate(flat, np.ones((5, 5), np.uint8)).astype(bool) & (torso[..., 3] > 127)
    drawn = torso[..., :3].astype(np.float32)
    source = drawn.copy()
    cloth = cv2.erode((torso[..., 3] > 127).astype(np.uint8), np.ones((9, 9), np.uint8)).astype(bool) & (drawn.max(axis=2) > 60) & ~flat
    def near(x: int, first: int, last: int) -> np.ndarray:  # the cloth there, never the outline or what is outside it
        found = cloth[first:last, x]
        return np.median(source[first:last, x][found], axis=0) if found.any() else plug
    for x in np.flatnonzero(flat.any(axis=0)):
        rows = np.flatnonzero(flat[:, x])
        top, end = rows[0], rows[-1]
        above, below = near(x, top - 12, top - 2), near(x, end + 3, end + 14)
        y = np.arange(top, end + 1)[:, None]
        down, up = np.clip(1 - (y - top) / 60, 0, 1), np.clip(1 - (end - y) / 150, 0, 1)
        drawn[top:end + 1, x] = plug + (above - plug) * down + (below - plug) * up
    drawn[~cloth & ~flat] = plug  # neither the outline nor the empty side bleeds in
    soft = cv2.GaussianBlur(drawn, (0, 0), 1.6)
    out = torso.copy()
    out[..., :3][flat] = np.clip(soft[flat], 0, 255).round()
    return out


if __name__ == "__main__":
    for skin in ("bian", "bian_uncoated"):
        path = CHARACTERS / skin / "07_refined/torso.png"
        if not path.is_file():
            continue  # the other outfit is not cut yet
        torso = np.array(Image.open(path).convert("RGBA"))
        if skin == "bian_uncoated":
            torso = vest_side(torso)
        else:
            torso = coat_folds(torso)
        for y in range(*ROWS):
            solid = np.flatnonzero(torso[y, :, 3] > 127)
            if solid.size:
                torso[y, solid[0]:solid[0] + WIDTH, :3] = INK
        Image.fromarray(torso).save(path)
        print(f"{skin}: torso touched up")
