#!/usr/bin/env python3
"""Chapter one's street: finishing two generated props by hand-written rules (BG-124).

    python tools/assets/qwen_props.py --cfg assets_src/pipeline/scene_props.json --only harbor_street__chained_stall   # the picture (seed 46231), needs ComfyUI
    python tools/assets/street_props.py

The chained stall is cut from the generated picture at full resolution. The generic prop step keeps too little: it shrank the picture, smeared the lettering and left the fittings' key colour in. Here the
outline is given in picture coordinates, the lightbox becomes a dead one with a broken panel (its letters were not real words), and the
plastic stool is brought up to sitting height. The queue sign's face was paper white on a night street; it becomes a backlit panel with a colour.
"""
from __future__ import annotations

import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

import qwen_matte as qm
from build_props import ROOT, fmt, set_field

RAW = ROOT / "assets_src/work/qwen/harbor_street__chained_stall.png"
ART = ROOT / "art/environment/scene_props/harbor_street/harbor_street__chained_stall.png"
TRES = ROOT / "data/environment/scene_props/harbor_street/harbor_street__chained_stall.tres"
SIGN = ROOT / "art/environment/scene_props/harbor_street/harbor_street__restore_queue_sign.png"
SIGN_FACE = (31, 17, 112, 157)
TEXELS = 6.0  # per world pixel, the same as the walls behind it
HEIGHT = 64.7  # world px, 1.9 m
STOOL = 15.3  # world px, 0.45 m
TOP, FEET = 56.0, 785.0  # rows of the picture: top of the lightbox, foot of the castors
SS = 4

BODY = [
    [(216, 57), (669, 57), (664, 156), (225, 156)],  # lightbox
    [(226, 150), (661, 150), (661, 172), (226, 172)],
    [(194, 169), (686, 169), (687, 190), (682, 192), (682, 738), (199, 738), (199, 192), (194, 190)],
    [(204, 734), (678, 734), (678, 743), (204, 743)],
    [(213, 740), (250, 740), (247, 758), (246, 774), (238, 784), (222, 784), (214, 775), (215, 757)],  # castors
    [(641, 740), (673, 740), (674, 758), (677, 774), (670, 785), (655, 785), (647, 775), (644, 757)],
    [(262, 740), (279, 740), (277, 768), (264, 768)],
    [(605, 740), (622, 740), (620, 768), (607, 768)],
]
CHAIN = [(172, 468, 204, 548), (676, 470, 722, 582)]  # links and padlock hanging outside the box: taken by colour
STOOL_OUT = [(681, 645), (700, 641), (730, 638), (765, 641), (785, 647), (790, 690), (804, 766), (795, 768), (786, 740), (752, 745), (752, 776), (737, 779), (723, 776), (722, 746), (691, 741), (688, 766), (676, 766), (681, 735)]
STOOL_HOLES = [[(702, 673), (713, 674), (717, 680), (717, 717), (699, 717)], [(757, 675), (770, 672), (777, 717), (755, 717)]]
PANEL = [(235, 72), (654, 72), (652, 142), (235, 143)]


def polygon(size: tuple[int, int], shapes: list, holes: list = ()) -> np.ndarray:
    mask = Image.new("L", (size[0] * SS, size[1] * SS), 0)
    draw = ImageDraw.Draw(mask)
    for value, group in ((255, shapes), (0, holes)):
        for pts in group:
            draw.polygon([(x * SS, y * SS) for x, y in pts], fill=value)
    return np.asarray(mask.resize(size, Image.BOX)).astype(np.float32) / 255.0


def keyed(rgb: np.ndarray, box: tuple[int, int, int, int]) -> np.ndarray:
    """Alpha of everything in `box` that is not the flat purple behind the picture or its dark halo."""
    spill = np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1]
    share = spill / np.maximum(rgb.max(-1), 0.05)
    alpha = 1.0 - np.clip((share - 0.14) / 0.2, 0.0, 1.0)
    out = np.zeros(alpha.shape, np.float32)
    x0, y0, x1, y1 = box
    out[y0:y1, x0:x1] = alpha[y0:y1, x0:x1]
    return out


def despill(rgb: np.ndarray) -> np.ndarray:
    out = rgb.copy()
    limit = out[..., 1] * 1.15 + 0.03
    both = np.minimum(out[..., 0], out[..., 2]) > limit
    for c in (0, 2):
        out[..., c] = np.where(both, np.minimum(out[..., c], limit), out[..., c])
    return out


def dead_panel(rgb: np.ndarray) -> np.ndarray:
    """The lightbox panel without its letters, unlit, with a corner knocked out and the tubes showing."""
    x0, y0, x1, y1 = 230, 68, 658, 147
    part = rgb[y0:y1, x0:x1].copy()
    red = ndimage.binary_dilation((part[..., 0] - part[..., 1]) > 0.14, iterations=5)
    keep = (~red).astype(np.float32)
    weight = ndimage.gaussian_filter(keep, 9) + 1e-4
    for c in range(3):
        fill = ndimage.gaussian_filter(part[..., c] * keep, 9) / weight
        part[..., c] = np.where(red, fill, part[..., c])
    grain = np.random.default_rng(5)
    noise = ndimage.gaussian_filter(grain.normal(size=part.shape[:2]), (14, 2.2))  # rain streaks down the acrylic
    noise /= np.abs(noise).max()
    rows = np.linspace(1.0, 0.74, part.shape[0])[:, None]
    part = part * (np.array([0.50, 0.53, 0.60]) * (rows * (1.0 + 0.16 * noise))[..., None])
    page = Image.fromarray((np.clip(part, 0, 1) * 255).astype(np.uint8)).resize(((x1 - x0) * SS, (y1 - y0) * SS), Image.LANCZOS)
    draw = ImageDraw.Draw(page)

    def at(pts: list) -> list:
        return [((x - x0) * SS, (y - y0) * SS) for x, y in pts]

    hole = [(512, 72), (519, 90), (511, 101), (526, 113), (541, 111), (556, 126), (580, 119), (594, 130), (611, 116), (604, 98), (616, 84), (611, 72)]
    draw.polygon(at(hole), fill=(17, 20, 28))
    for y, tone in ((86, (74, 80, 92)), (104, (64, 70, 82))):  # dead tubes
        inner = Image.new("L", page.size, 0)
        ImageDraw.Draw(inner).polygon(at(hole), fill=255)
        tube = Image.new("RGB", page.size)
        d = ImageDraw.Draw(tube)
        d.rectangle(at([(500, y), (620, y + 6)]), fill=tone)
        d.rectangle(at([(500, y), (620, y + 1.4)]), fill=tuple(int(v * 1.5) for v in tone))
        d.rectangle(at([(594, y - 1.5), (606, y + 7.5)]), fill=(38, 42, 50))
        mask = Image.new("L", page.size, 0)
        ImageDraw.Draw(mask).rectangle(at([(500, y - 1.5), (620, y + 7.5)]), fill=255)
        page.paste(tube, mask=Image.fromarray(np.minimum(np.asarray(mask), np.asarray(inner))))
    draw = ImageDraw.Draw(page)
    draw.line(at(hole), fill=(12, 13, 18), width=int(2.4 * SS), joint="curve")
    draw.line([(x - 1.3 * SS, y + 1.3 * SS) for x, y in at(hole[1:9])], fill=(150, 148, 146), width=int(1.2 * SS), joint="curve")
    for crack in ([(511, 101), (486, 108), (470, 124), (440, 131)], [(526, 113), (518, 128), (522, 143)], [(594, 130), (601, 143)], [(616, 84), (636, 92), (654, 88)], [(486, 108), (478, 92), (483, 72)]):
        draw.line(at(crack), fill=(34, 34, 40), width=int(1.3 * SS), joint="curve")
        draw.line([(x, y + 1.0 * SS) for x, y in at(crack)], fill=(128, 126, 126), width=int(0.6 * SS))
    flat = np.asarray(page.resize((x1 - x0, y1 - y0), Image.LANCZOS)).astype(np.float32) / 255.0
    mask = polygon(rgb.shape[1::-1], [PANEL])[..., None]
    out = rgb.copy()
    out[y0:y1, x0:x1] = out[y0:y1, x0:x1] * (1 - mask[y0:y1, x0:x1]) + flat * mask[y0:y1, x0:x1]
    return out


def premultiplied(rgba: np.ndarray, size: tuple[int, int]) -> np.ndarray:
    """Resize without dark fringes."""
    bands = [np.asarray(Image.fromarray(band).resize(size, Image.LANCZOS)) for band in (*(rgba[..., c] * rgba[..., 3] for c in range(3)), rgba[..., 3])]
    alpha = np.clip(bands[3], 0, 1)
    return np.dstack([np.clip(b / np.maximum(alpha, 1e-3), 0, 1) for b in bands[:3]] + [alpha]).astype(np.float32)


def queue_sign() -> None:
    """Backlit panel: two tubes behind cold acrylic, dimmer towards the frame, brightest well under white. A second run finds the same lettering and changes little."""
    rgba = np.asarray(Image.open(SIGN).convert("RGBA")).astype(np.float32) / 255.0
    rgb = rgba[..., :3].copy()
    x0, y0, x1, y1 = SIGN_FACE
    face = rgb[y0:y1, x0:x1]
    tone = face.max(-1)  # compared with the bare panel around it, so a second run finds the same lettering
    print_ = np.clip(tone / np.maximum(ndimage.grey_closing(tone, size=(31, 31)), 1e-3), 0, 1)[..., None]
    v, h = np.linspace(0, 1, y1 - y0)[:, None], np.linspace(0, 1, x1 - x0)[None, :]
    tubes = np.exp(-(((h - 0.3) / 0.2) ** 2)) + np.exp(-(((h - 0.7) / 0.2) ** 2))
    level = (0.70 + 0.20 * np.clip(tubes, 0, 1)) * (1.0 - 0.22 * np.abs(v - 0.45) * 2.0)
    rgb[y0:y1, x0:x1] = print_ * level[..., None] * np.array([0.70, 0.92, 0.95])
    stray = (np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1]) > 0.16  # key colour left in the tape and clips
    stray = ndimage.binary_dilation(stray, iterations=1)
    rgb[stray] = rgb[stray].mean(-1, keepdims=True) * np.array([0.55, 0.52, 0.58])
    qm.to_image(np.dstack([rgb, rgba[..., 3]]).astype(np.float32)).save(SIGN, optimize=True)
    glow = np.zeros((*rgb.shape[:2], 4), np.float32)  # only the panel shines: the old one lit the warning tape
    glow[y0:y1, x0:x1, :3] = rgb[y0:y1, x0:x1]
    glow[y0:y1, x0:x1, 3] = 0.9
    qm.to_image(glow).save(SIGN.with_name(SIGN.stem + "_glow.png"), optimize=True)
    print("ok    queue sign")


def main() -> int:
    queue_sign()
    if not RAW.exists():
        print(f"FAIL  {RAW}: generate the picture first (see the top of this file)", file=sys.stderr)
        return 1
    rgb = np.asarray(Image.open(RAW).convert("RGB")).astype(np.float32) / 255.0
    size = rgb.shape[1::-1]
    chains = [keyed(rgb, box) for box in CHAIN]
    rgb = despill(dead_panel(rgb))
    alpha = np.maximum.reduce([polygon(size, BODY), *chains])
    body = np.dstack([rgb, alpha]).astype(np.float32)
    stool = np.dstack([rgb, polygon(size, [STOOL_OUT], STOOL_HOLES)]).astype(np.float32)[636:780, 674:806]

    scale = HEIGHT * TEXELS / (FEET - TOP)
    stool_scale = STOOL * TEXELS / 141.0
    left, right = 172, 686 + int(132 * stool_scale / scale) + 6
    body = body[int(TOP):int(FEET), left:min(right, size[0])]
    height = round(HEIGHT * TEXELS)
    page = np.zeros((height, round((right - left) * scale), 4), np.float32)
    small = premultiplied(body, (round(body.shape[1] * scale), height))
    page[:, :small.shape[1]] = small[:, :page.shape[1]]
    seat = premultiplied(stool, (round(stool.shape[1] * stool_scale), round(stool.shape[0] * stool_scale)))
    x, y = round((684 - left) * scale), height - seat.shape[0]
    under = page[y:y + seat.shape[0], x:x + seat.shape[1]]
    seat = seat[:, :under.shape[1]]
    a = seat[..., 3:] + under[..., 3:] * (1 - seat[..., 3:])
    mixed = (seat[..., :3] * seat[..., 3:] + under[..., :3] * under[..., 3:] * (1 - seat[..., 3:])) / np.maximum(a, 1e-3)
    page[y:y + seat.shape[0], x:x + seat.shape[1]] = np.dstack([mixed, a])
    columns = np.flatnonzero(page[..., 3].max(0) > 0.04)
    page = page[:, columns[0]:columns[-1] + 1]

    color = qm.grade(page[..., :3], {"brightness": 1.28, "saturation": 1.05, "contrast": 1.04, "gamma": 0.94}, "prop")
    peak = color.max(-1, keepdims=True)
    color = color * np.where(peak > 0.62, (0.62 + (peak - 0.62) * 0.55) / np.maximum(peak, 1e-3), 1.0)  # wet paper, not lamps
    color = np.dstack([color, page[..., 3]]).astype(np.float32)
    qm.to_image(color).save(ART, optimize=True)
    qm.to_image(qm.normal_map(color, profile="pillow")).save(ART.with_name(ART.stem + "_n.png"), optimize=True)

    wide = color.shape[1] / TEXELS
    tres = TRES.read_text(encoding="utf-8")
    tres = set_field(tres, "size", f"Vector2({fmt(wide)}, {fmt(HEIGHT)})")
    paper = [(238 - left) * scale - columns[0], (258 - TOP) * scale, (662 - 238) * scale, (528 - 258) * scale]
    tres = set_field(tres, "sway_parts", "Array[Rect2]([Rect2(%.3f, %.3f, %.3f, %.3f)])" % (paper[0] / color.shape[1], paper[1] / height, paper[2] / color.shape[1], paper[3] / height))
    TRES.write_text(tres, encoding="utf-8", newline="\n")
    print(f"ok    chained stall {color.shape[1]}x{height}px  size {wide:.1f}x{HEIGHT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
