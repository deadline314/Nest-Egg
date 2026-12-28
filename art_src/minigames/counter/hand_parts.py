"""櫃台上凜的手（NE-614）：把標準手（看手背）和捏的手（看虎口）照關節拆成零件，筆和鉛筆各一支，接同一截袖子。

用法：python art_src/minigames/counter/hand_parts.py [放檢查圖的資料夾]
輸入 art_src/minigames/counter/hand/*.webp，輸出 art/minigames/counter/hand_parts.png（零件）與 data/minigames/counter_hand.json（每個零件在圖上哪裡、原本在哪個座標）。
座標都是捏的手那張圖的像素；標準手平移過去，手腕對在同一點。關節怎麼轉寫在 game/minigames/counter/hand_rig.gd。
顏色不改：亮銀色就是原圖的顏色。
"""
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[3]
SOURCE = Path(__file__).resolve().parent / "hand"
WIDE = 1400
BACK = (-70, 180)      # 標準手平移多少，手腕才和捏的手對在一起
DARK = (27, 29, 36)

# 後面的零件先畫。dark：關節後面看得到的暗處，用純色墊著。
PINCH = {
    "arm": [[(334, 846), (345, 868), (370, 852), (400, 845), (440, 850), (480, 864), (505, 880), (520, 898), (526, 905), (527, 960), (521, 1062), (290, 1030), (300, 1000), (322, 925), (340, 893)]],
    "palm": [[(396, 622), (420, 606), (430, 588), (440, 580), (458, 574), (470, 562), (487, 558), (505, 564), (516, 578), (520, 592), (530, 592), (545, 588), (560, 594), (570, 606), (574, 624), (583, 628), (597, 632), (607, 650), (607, 668), (598, 690),
              (590, 720), (546, 880), (536, 902), (522, 902), (510, 884), (480, 866), (440, 851), (400, 845), (370, 852), (342, 869), (333, 862), (330, 835), (324, 818), (350, 782), (375, 742), (390, 702), (397, 660)]],
    "meta": [[(272, 648), (289, 642), (315, 630), (322, 606), (345, 592), (352, 602), (366, 616), (394, 630), (398, 660), (391, 702), (376, 742), (351, 782), (328, 822), (316, 814), (296, 755)]],
    "thumb": [[(276, 502), (300, 508), (330, 512), (348, 516), (346, 545), (344, 570), (346, 590), (335, 604), (316, 606), (300, 590), (270, 592), (273, 560)]],
    "thumb_tip": [[(300, 452), (322, 434), (345, 400), (360, 384), (372, 386), (384, 402), (388, 422), (382, 440), (355, 490), (350, 514), (335, 518), (322, 508), (324, 480), (312, 458)]],
    "thumb_ball": [("circle", 289, 613, 26, 28.5)],
    "thumb_tip_ball": [("circle", 303.5, 482, 25, 28)],
    "index": [[(458, 490), (466, 484), (480, 482), (505, 484), (532, 484), (532, 500), (526, 545), (523, 580), (512, 566), (487, 560), (468, 572), (452, 582), (444, 578), (448, 562), (455, 548), (460, 530)]],
    "index_mid": [[(464, 401), (478, 398), (490, 404), (512, 426), (522, 434), (520, 470), (490, 478), (478, 480), (466, 468), (446, 440), (452, 424)]],
    "index_tip": [[(396, 372), (402, 361), (440, 374), (466, 384), (474, 394), (464, 404), (452, 428), (447, 443), (438, 442), (430, 432), (410, 414), (398, 392)]],
    "index_ball": [("circle", 487, 590, 28, 32)],
    "index_mid_ball": [("circle", 509.5, 459, 24, 25.5)],
    "sleeve": [[(240, 1184), (250, 1095), (258, 1060), (268, 1030), (280, 1008), (300, 998), (340, 986), (375, 982), (410, 987), (450, 998), (500, 1020), (537, 1046), (556, 1076), (560, 1110), (550, 1184)]],
}
HAND = {
    "back_arm": None,
    "back_palm": [[(276, 393), (300, 384), (344, 366), (348, 334), (368, 329), (372, 346), (446, 341), (438, 324), (462, 323), (470, 346), (541, 357), (538, 341), (552, 343), (556, 360), (580, 384), (621, 398), (624, 420), (622, 620), (612, 664), (604, 704), (590, 688), (560, 671),
                   (520, 659), (480, 656), (440, 661), (400, 673), (370, 688), (350, 702), (338, 670), (318, 615), (304, 560), (292, 480), (280, 430)]],
    "back_thumb_base": [[(200, 575), (208, 560), (228, 530), (258, 508), (264, 520), (276, 560), (287, 600), (270, 625), (260, 652), (200, 597)]],
    "back_thumb": [[(148, 488), (160, 470), (206, 446), (222, 460), (252, 498), (262, 512), (240, 524), (215, 548), (202, 582), (195, 566), (170, 530), (150, 502)]],
    "back_thumb_tip": [[(113, 390), (118, 376), (134, 367), (152, 367), (175, 380), (196, 408), (206, 446), (180, 452), (160, 468), (152, 490), (140, 490), (132, 478), (130, 440)]],
    "back_index": [[(257, 292), (262, 278), (290, 268), (320, 264), (326, 290), (348, 352), (350, 372), (300, 392), (282, 388), (270, 350)]],
    "back_index_mid": [[(256, 284), (264, 254), (266, 215), (272, 206), (318, 204), (322, 215), (324, 266), (290, 270), (264, 282)]],
    "back_index_tip": [[(265, 216), (268, 200), (274, 184), (290, 169), (306, 166), (322, 172), (326, 190), (320, 212), (290, 210)]],
    "back_middle": [[(356, 235), (362, 222), (400, 216), (426, 220), (434, 236), (440, 300), (440, 346), (372, 352), (366, 318), (358, 290)]],
    "back_middle_mid": [[(356, 224), (359, 170), (366, 163), (414, 162), (422, 172), (427, 222), (400, 219), (364, 226)]],
    "back_middle_tip": [[(361, 176), (363, 150), (374, 136), (397, 129), (416, 137), (422, 158), (421, 172), (390, 166)]],
    "back_ring": [[(460, 250), (468, 240), (500, 234), (526, 234), (532, 250), (537, 330), (536, 362), (470, 354), (466, 318), (462, 290)]],
    "back_ring_mid": [[(458, 194), (462, 186), (508, 182), (518, 196), (527, 220), (526, 238), (500, 238), (466, 244), (463, 215)]],
    "back_ring_tip": [[(446, 160), (455, 149), (475, 145), (496, 154), (508, 172), (509, 188), (485, 184), (458, 194)]],
    "back_little": [[(566, 304), (600, 296), (626, 296), (630, 315), (622, 396), (600, 390), (558, 370), (558, 350), (566, 324)]],
    "back_little_mid": [[(564, 258), (570, 246), (610, 241), (622, 252), (627, 302), (600, 299), (568, 306), (568, 280)]],
    "back_little_tip": [[(558, 216), (568, 202), (585, 198), (599, 207), (614, 240), (614, 250), (590, 246), (567, 258)]],
}
PEN = [[(196, 330), (275, 348), (300, 350), (826, 510), (832, 536), (815, 552), (270, 392), (196, 346)]]
PENCIL = [[(110, 512), (181, 479), (257, 470), (322, 466), (377, 448), (470, 432), (530, 424), (562, 430), (562, 492), (497, 499), (423, 505), (322, 512), (188, 538), (126, 520)]]


def cut_out(name, holes=False):
    """灰綠底去掉：從外面往裡淹，碰到黑框為止。邊上半透明的那一圈換成框的顏色，再往裡收一點。"""
    rgb = np.array(Image.open(SOURCE / (name + ".webp")).convert("RGB")).astype("float32")
    back = cv2.GaussianBlur(np.median(rgb[:60], (0, 1))[None, None] * np.ones_like(rgb), (0, 0), 1)
    far = np.abs(rgb - back).max(-1)
    green = rgb[..., 1] - (rgb[..., 0] + rgb[..., 2]) * .5   # 金屬的灰偏藍，底色偏綠
    empty = ((far < 13) & (green > 1.5)).astype("uint8")
    empty = cv2.morphologyEx(empty, cv2.MORPH_OPEN, np.ones((3, 3)))
    count, labels, stats, _ = cv2.connectedComponentsWithStats(empty)
    empty = np.isin(labels, np.setdiff1d(np.unique(np.concatenate([labels[0], labels[:, 0], labels[:, -1]] + ([np.flatnonzero(stats[:, cv2.CC_STAT_AREA] > 260)] if holes else []))), [0]))
    near = cv2.dilate(empty.astype("uint8"), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9))) > 0
    ink = cv2.erode(rgb, np.ones((5, 5)))                     # 旁邊最暗的就是框
    solid = cv2.erode((~empty).astype("uint8"), np.ones((3, 3))).astype("float32")
    alpha = np.clip(cv2.GaussianBlur(solid, (0, 0), 1.3) * 1.5 - .25, 0, 1)
    out = np.where(near[..., None], np.minimum(rgb, ink + 10), rgb)
    return np.dstack([out, alpha * 255])


def mask(shape, polygons):
    high, wide = shape[:2]
    big = Image.new("L", (wide * 4, high * 4))
    draw = ImageDraw.Draw(big)
    for p in polygons:
        if p[0] == "circle":
            draw.ellipse([(p[1] - p[3]) * 4, (p[2] - p[4]) * 4, (p[1] + p[3]) * 4, (p[2] + p[4]) * 4], fill=255)
        else:
            draw.polygon([(x * 4, y * 4) for x, y in p], fill=255)
    return np.array(big.resize((wide, high), Image.LANCZOS)) / 255.0


def cut(px, polygons):
    part = px.copy()
    part[..., 3] *= mask(px.shape, polygons)
    return part


def ribs(size, along):
    """關節後面的暗槽：幾條細的亮邊，轉開的時候看得到裡面有東西。"""
    wide, high = size
    y, x = np.mgrid[0:high, 0:wide].astype("float32")
    inside = ((x - wide / 2) / (wide / 2 - 1)) ** 2 + ((y - high / 2) / (high / 2 - 1)) ** 2
    t = (x if along else y) / 9.0 % 1.0
    tone = np.where(t < .16, 118, np.where(t < .3, 70, 30)) * np.clip(1.25 - inside, .25, 1)
    tone = np.where(inside > .8, 8, tone)
    return np.dstack([tone * .97, tone * .98, tone * 1.06, np.clip((1 - inside) * wide / 4, 0, 1) * 255])


def sleeve(px):
    """袖口以下的外套：畫裡只有一小段，照它的深藍接下去；摺痕三階明暗、邊上一條黑線。"""
    long = 2000
    cuff = cut(px, PINCH["sleeve"])
    cuff[..., 3] *= cv2.dilate(cuff[..., :3].max(-1), np.ones((3, 3))) < 96   # 袖口上緣沾到的金屬
    out = np.zeros((long, WIDE, 4), "float32")
    y, x = np.mgrid[0:long, 0:WIDE].astype("float32")
    t = np.clip((y - 1128) / 200, 0, 1)
    puff = np.sin(np.clip(t, 0, 1) * np.pi * .5)
    left = 262 - 46 * puff - (y - 1128) * .035 + 5 * np.sin(y / 47) + 3 * np.sin(y / 19 + 1)
    right = 548 + 44 * puff + (y - 1128) * .035 + 5 * np.sin(y / 53 + 2) + 3 * np.sin(y / 23)
    side = (x - left) / (right - left)
    light = 1.0 - 1.15 * np.abs(side - .36) ** 1.4 * 1.6
    rng = np.random.default_rng(614)
    for i in range(26):   # 摺痕從兩側斜進來，一邊陡一邊緩
        at, lean, deep = 1165 + i * 21 + rng.uniform(-9, 9) + i ** 1.35, rng.uniform(.1, .42) * (1 if i % 2 else -1), rng.uniform(.5, 1)
        line = y - at - (x - 405) * lean - 14 * np.sin(x / 61 + i)
        reach = np.clip(1.15 - side if i % 2 else side + .15, 0, 1) ** 1.6
        light += deep * reach * (np.where(line > 0, np.exp(-np.maximum(line, 0) / 26) * .5, 0) - np.where(line <= 0, np.exp(np.minimum(line, 0) / 11) * .55, 0))
    step = np.digitize(cv2.GaussianBlur(light, (0, 0), 2.0), [.28, .62, .96, 1.24])
    tones = np.array([(14, 17, 33), (19, 24, 44), (25, 32, 56), (32, 41, 69), (44, 55, 86)], "float32")
    cloth = cv2.GaussianBlur(tones[step], (0, 0), 1.1)
    edge = np.minimum(x - left, right - x)
    cloth = np.where((edge < 4.2)[..., None], 8, cloth)
    out[..., :3] = cloth
    out[..., 3] = np.clip(edge + .5, 0, 1) * np.clip(y - 1118, 0, 1) * 255
    top = np.zeros_like(out)
    top[:cuff.shape[0], :cuff.shape[1]] = cuff
    top[..., 3] *= np.clip((1172 - y - 8 * np.sin(x / 40)) / 2, 0, 1)
    shade = np.clip(1 - (y - 1168) / 26, 0, 1) * (y > 1160)    # 袖口底下壓著一道影子
    out[..., :3] *= (1 - .6 * shade)[..., None]
    a = top[..., 3:] / 255
    out[..., :3] = top[..., :3] * a + out[..., :3] * (1 - a)
    out[..., 3:] = np.maximum(top[..., 3:], out[..., 3:])
    return out


def parts():
    side, back = cut_out("pinch"), cut_out("standard")
    out = {}
    for name, shapes in PINCH.items():
        out[name] = (cut(side, shapes), (0, 0)) if name != "sleeve" else (sleeve(side), (0, 0))
    # 手掌底下墊暗色：拇指根轉開時露出來的不是桌面。
    under = np.zeros_like(side)
    under[..., :3] = DARK
    under[..., 3] = mask(side.shape, [[(345, 690), (392, 676), (425, 660), (440, 680), (430, 760), (400, 852), (345, 860), (322, 822), (322, 780), (330, 700)]]) * 255
    out["web"] = (under, (0, 0))
    for name, size in (("socket", (62, 58)), ("socket_small", (46, 44))):
        out[name] = (ribs(size, True), (0, 0))
    taken = 0
    for name, shapes in HAND.items():
        if shapes:
            out[name] = (cut(back, shapes), BACK)
            taken = np.maximum(taken, mask(back.shape, shapes))
    rest = back.copy()
    rest[..., 3] *= (1 - (cv2.dilate(taken.astype('float32'), np.ones((9, 9))) > .5)) * mask(back.shape, [[(262, 480), (300, 470), (320, 600), (352, 700), (610, 690), (640, 860), (640, 905), (330, 905), (300, 740), (250, 660), (275, 600)]])
    fill = mask(back.shape, [[(352, 660), (600, 660), (600, 712), (356, 712)], [(262, 505), (310, 470), (345, 690), (330, 690), (268, 640)]])
    rest[..., :3] = np.where(((rest[..., 3] < 128) & (fill > .5))[..., None], DARK, rest[..., :3])
    rest[..., 3] = np.maximum(rest[..., 3], fill * 255 * (cv2.erode(back[..., 3], np.ones((5, 5))) > 128))
    out["back_arm"] = (rest, BACK)
    for name, shapes in (("pen", PEN), ("pencil", PENCIL)):
        out[name] = (stick(name, shapes), (0, 0))
    return out


def stick(name, shapes):
    """筆被手指壓住的地方照沒被壓住的那一段補起來：先轉成水平，每一欄往旁邊找顏色。"""
    px = cut_out(name, True)
    ends = {"pen": ((200, 341), (818, 534)), "pencil": ((146, 511), (562, 461))}[name]
    turn = np.arctan2(ends[1][1] - ends[0][1], ends[1][0] - ends[0][0])
    size = .72 * 1.0
    c, s = np.cos(turn) * size, np.sin(turn) * size
    high, wide = 60, int(np.hypot(ends[1][0] - ends[0][0], ends[1][1] - ends[0][1]) * size) + 20
    flat = np.array([[c, s, 10 - c * ends[0][0] - s * ends[0][1]], [-s, c, high / 2 + s * ends[0][0] - c * ends[0][1]]])
    pre = px.copy()
    pre[..., 3] *= mask(px.shape, shapes)
    pre[..., :3] *= pre[..., 3:] / 255
    out = cv2.warpAffine(pre, flat, (wide, high), flags=cv2.INTER_AREA)
    out[..., :3] /= np.maximum(out[..., 3:], 1) / 255
    for (a, b), (c, d) in {"pen": [((66, 180), (180, 196))], "pencil": [((92, 186), (190, 216)), ((216, wide), (190, 216))]}[name]:
        run = np.arange(b - a) % (2 * (d - c))                  # 來回鋪，接縫才對得上
        even = np.median(out[:, c:d], axis=1)[:, None]          # 每一列的中間值：邊上的毛點、缺角都不算
        out[:, a:b] = even if name == "pen" else out[:, c + np.where(run < d - c, run, 2 * (d - c) - 1 - run)]
        out[:, a:b, 3] = even[..., 3]
    y, x = np.mgrid[:high, :wide]
    if name == "pencil":
        out[:, 92:] = np.roll(out[:, 92:], 3, axis=0)              # 和筆頭那一截對齊
        under = np.interp(x[0], (0, 14, 32, 92), (31, 39, 48, 48))   # 筆頭下面是紙上的影子，不是筆
        out[..., 3] *= (y <= under) | (x >= 92)
    else:
        out[..., 3] *= ~((out[..., :3].min(-1) > 70) & (y > 38) & (x > 150))   # 筆身下緣露出來的手
    _, labels, stats, _ = cv2.connectedComponentsWithStats((out[..., 3] > 8).astype("uint8"))
    out[..., 3] *= labels == 1 + stats[1:, cv2.CC_STAT_AREA].argmax()
    return out


def main():
    made = parts()
    data, x, y, row = {}, 2, 2, 0
    crops = []
    for name, (px, move) in made.items():
        px = np.clip(px, 0, 255).astype("uint8")
        ys, xs = np.nonzero(px[..., 3] > 2)
        box = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
        crops.append((name, Image.fromarray(px[box[1]:box[3], box[0]:box[2]]), (box[0] + move[0], box[1] + move[1])))
    crops.sort(key=lambda c: -c[1].height)
    for name, crop, at in crops:
        if x + crop.width + 2 > WIDE:
            x, y, row = 2, y + row + 4, 0
        data[name] = {"rect": [x, y, crop.width, crop.height], "at": [int(at[0]), int(at[1])]}
        x, row = x + crop.width + 4, max(row, crop.height)
    sheet = Image.new("RGBA", (WIDE, y + row + 2))
    for name, crop, _ in crops:
        sheet.paste(crop, tuple(data[name]["rect"][:2]))
    sheet.save(ROOT / "art/minigames/counter/hand_parts.png", optimize=True)
    text = "{\n" + ",\n".join('\t"%s": %s' % (k, json.dumps(v)) for k, v in sorted(data.items())) + "\n}\n"
    (ROOT / "data/minigames/counter_hand.json").write_text(text, encoding="utf-8", newline="\n")
    print(sheet.size, len(data))
    if len(sys.argv) > 1:
        look = Image.new("RGBA", sheet.size, (190, 120, 60, 255))
        look.alpha_composite(sheet)
        look.convert("RGB").save(Path(sys.argv[1]) / "parts.png")


main()
