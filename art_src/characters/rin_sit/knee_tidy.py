"""Give the seated thigh a knee instead of a ball: the cut in register.py leaves a full disc at the knee whose lower edge lies on the
shin as a hard circle, with a notch behind the kneecap. Run once after register.py and the cut:

    python art_src/characters/rin_sit/knee_tidy.py

What it does, in the leg's own frame (knee at 0, +down along the thigh, +front towards the kneecap):
  the notch in the front line is filled from the cloth beside it; the disc is trimmed to a kneecap that turns into the line of the shin;
  the part of the disc that lies on the shin is cut away along the front line the shin has in the deepest crouch, so nothing sticks out in
  front of it at any bend; the front gets the same thin dark line as the rest of the leg.
"""
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
PARTS = ROOT / "art/characters/rin/parts"
HIP = np.array([91.72, 59.77])      # pivot of the cut part (character.json)
THIGH = 327.0                       # hip to knee in the cut part, pixels
CANVAS_HIP, CANVAS_KNEE = (531.0, 672.0), (641.0, 972.0)   # the same two joints in rin_field's picture
CAP, SHIN_FRONT = 46.0, 19.0        # how far past the knee the kneecap and the front line of the shin lie
TURN = (20.0, -20.0)                # between these (towards the back of the thigh = down the shin of a bent leg) one becomes the other
DEEPEST = np.radians(40.0)          # how far past a right angle the knee folds in a crouch; the shin's front line leans back this much
EDGE = 6.0                          # the cut is this soft where it lies on the shin (less than one pixel on the screen)
LINE = np.array([18.0, 15.0, 24.0])


def finish(image: np.ndarray, knee, down, unit: float) -> np.ndarray:
    """image: RGBA; knee: its place; down: unit vector along the thigh; unit: how many of these pixels one pixel of the cut part is."""
    out = image.astype(np.float32)
    down = np.asarray(down, np.float32)
    front = np.array([down[1], -down[0]], np.float32)
    yy, xx = np.mgrid[0:image.shape[0], 0:image.shape[1]].astype(np.float32)
    along = ((xx - knee[0]) * down[0] + (yy - knee[1]) * down[1]) / unit
    ahead = ((xx - knee[0]) * front[0] + (yy - knee[1]) * front[1]) / unit
    solid = out[:, :, 3] > 127
    near = np.abs(along) < 90
    # 1. the notch
    disc = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (int(161 * unit) | 1,) * 2)
    padded = cv2.copyMakeBorder(solid.astype(np.uint8), 170, 170, 170, 170, cv2.BORDER_CONSTANT)
    closed = cv2.morphologyEx(padded, cv2.MORPH_CLOSE, disc)[170:-170, 170:-170] > 0
    hole = closed & (out[:, :, 3] < 250) & near & (ahead > 10) & (along < 0)
    patch = cv2.dilate(hole.astype(np.uint8), np.ones((13, 13), np.uint8)) | (cv2.dilate(hole.astype(np.uint8), np.ones((41, 41), np.uint8)) & ~solid)
    out[:, :, :3] = cv2.inpaint(out[:, :, :3].round().astype(np.uint8), patch * 255, 5, cv2.INPAINT_TELEA)
    out[hole, 3] = 255
    # 2. the kneecap: below it the outline runs into the front line of the shin instead of closing a circle
    on_shin = np.clip((TURN[0] - ahead) / (TURN[0] - TURN[1]), 0, 1)
    on_shin = on_shin * on_shin * (3 - 2 * on_shin)
    limit = CAP + (SHIN_FRONT / np.cos(DEEPEST) + np.minimum(ahead, 0) * np.tan(DEEPEST) - CAP) * on_shin
    out[:, :, 3] *= np.clip((limit - along) * unit / (1 + (EDGE - 1) * on_shin) + 0.5, 0, 1)
    # 3. the line along the front
    shape = (out[:, :, 3] > 127).astype(np.uint8)
    inner = cv2.erode(cv2.copyMakeBorder(shape, 8, 8, 8, 8, cv2.BORDER_CONSTANT), np.ones((3, 3), np.uint8), iterations=max(1, round(1.2 * unit)))[8:-8, 8:-8]
    rim = (shape > 0) & (inner == 0) & near & (along > -80) & ((ahead > 14) | (along > 8) & (ahead > -8))
    soft = cv2.GaussianBlur(rim.astype(np.float32), (3, 3), 0)[:, :, None] * 0.85
    out[:, :, :3] = out[:, :, :3] * (1 - soft) + LINE * soft
    return out.clip(0, 255).round().astype(np.uint8)


def main(target: Path) -> None:
    if target == PARTS:   # the uncut layers too, so a new cut gives the same parts
        for name in ("leg_upper", "leg_upper_dmg"):
            path = ROOT / f"art_src/characters/rin_field/poses/sit/{name}.png"
            thigh = np.array(CANVAS_KNEE) - CANVAS_HIP
            length = np.linalg.norm(thigh)
            Image.fromarray(finish(np.asarray(Image.open(path).convert("RGBA")), CANVAS_KNEE, thigh / length, length / THIGH)).save(path)
    for name in ("leg_upper_sit", "leg_upper_dmg_sit"):
        part = np.asarray(Image.open(PARTS / f"{name}.png").convert("RGBA"))
        Image.fromarray(finish(part, HIP + [0, THIGH], (0, 1), 1.0)).save(target / f"{name}.png")


if __name__ == "__main__":
    main(Path(sys.argv[1]) if len(sys.argv) > 1 else PARTS)
