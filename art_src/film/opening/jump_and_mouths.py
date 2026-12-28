"""The opening's last jump and the noodle stall's mouths (ST-89).

    python art_src/film/opening/jump_and_mouths.py <folder with the three poses> <folder with the mouths>

The poses stand on a smooth grey-green wash: a curved surface is fitted to it and everything that matches it from the
outside in is cleared. A mouth is only the masked patch of a full face, laid back on the painted stall.
Prints where each piece sits, for shot_up.gd and shot_stall.gd.
"""
import sys
from pathlib import Path

import cv2
import numpy as np

OUT = Path(__file__).resolve().parents[3] / "art/film/opening"
POSES, MOUTHS = Path(sys.argv[1]), Path(sys.argv[2])
NAMES = {"圖一-蹬出去": "s7_go", "圖二-飛過": "s7_over", "圖三-落地": "s7_land"}
SIZE = 0.75                    # the poses are painted at 1600, 1200 is enough on a 1920 screen
FACES = {"年輕人": ("s6_he", (1010, 150)), "阿伯": ("s6_guest", (470, 340))}      # the 320 px square of the 1792 px painting each face was cut from
SHAPES = {"小開": "small", "開": "open", "圓": "round", "咧嘴": "grin"}


def save(name, rgba):
    cv2.imencode(".webp", rgba, [cv2.IMWRITE_WEBP_QUALITY, 92])[1].tofile(str(OUT / (name + ".webp")))


for src, name in NAMES.items():
    im = cv2.imdecode(np.fromfile(str(POSES / (src + ".png")), np.uint8), cv2.IMREAD_COLOR).astype(np.float32)
    h, w = im.shape[:2]; y, x = np.mgrid[0:h, 0:w].astype(np.float32); x = x / w * 2 - 1; y = y / h * 2 - 1
    basis = np.stack([x ** i * y ** j for i in range(5) for j in range(5 - i)], -1)
    use = np.zeros((h, w), bool); use[:60] = use[-30:] = True; use[:, :25] = use[:, -10:] = True
    for turn in range(6):
        k = np.linalg.lstsq(basis[use][::7], im[use][::7], rcond=None)[0]; bg = basis @ k
        far = np.abs(im - bg).max(-1); use = far < (14 if turn < 3 else 9)
    near = (cv2.GaussianBlur(far, (0, 0), .8) < 11).astype(np.uint8)
    n, lab, st, _ = cv2.connectedComponentsWithStats(near, connectivity=4)
    keep = np.zeros(n, bool); edge = np.unique(np.r_[lab[0], lab[-1], lab[:, 0], lab[:, -1]]); keep[edge] = True
    big = [i for i in range(1, n) if st[i, 4] > 500 and not keep[i]]
    keep[big] = True; keep[0] = False
    out = keep[lab]
    solid = (~out).astype(np.uint8); m, l2, s2, _ = cv2.connectedComponentsWithStats(solid)
    solid = np.isin(l2, [i for i in range(1, m) if s2[i, 4] > 400]).astype(np.float32)
    a = cv2.GaussianBlur(solid, (0, 0), .9); a = np.clip((a - .35) / .5, 0, 1) * solid
    rgb = np.where((a > .02)[..., None], (im - bg * (1 - a[..., None])) / np.maximum(a[..., None], .02), 0).clip(0, 255)
    rgba = cv2.resize(np.dstack([rgb, a * 255]).astype(np.uint8), None, fx=SIZE, fy=SIZE, interpolation=cv2.INTER_AREA)
    ys, xs = np.where(rgba[..., 3] > 4)
    save(name, rgba[ys.min():ys.max() + 1, xs.min():xs.max() + 1])
    print(name, "origin", (int(xs.min()), int(ys.min())))

for who, (name, at) in FACES.items():
    mask = cv2.imdecode(np.fromfile(str(MOUTHS / (who + "-遮罩.png")), np.uint8), cv2.IMREAD_GRAYSCALE)
    soft = cv2.GaussianBlur(cv2.erode(mask, np.ones((9, 9))), (0, 0), 4)
    for shape, part in SHAPES.items():
        source = MOUTHS / f"{who}-{shape}.png"
        if not source.exists():
            continue
        face = cv2.imdecode(np.fromfile(str(source), np.uint8), cv2.IMREAD_COLOR)
        rgba = cv2.resize(np.dstack([face, soft]), (320, 320), interpolation=cv2.INTER_AREA)
        ys, xs = np.where(rgba[..., 3] > 0)
        save(f"{name}_{part}", rgba[ys.min():ys.max() + 1, xs.min():xs.max() + 1])
        print(name, part, "origin", (at[0] + int(xs.min()), at[1] + int(ys.min())))
