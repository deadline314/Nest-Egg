"""櫃台上會動的手（NE-614）：把捏東西、握筆、橫拿鉛筆、翻頁的四張手拆成手掌、手指、拇指、筆，接在同一條手臂上。

用法：python art_src/minigames/counter/hand_parts.py <放 hand_pinch.png、hand_pen.png、hand_pencil.png、hand_flip.png 的資料夾>
輸出 art/minigames/counter/hand_parts.png：每一格的原點一樣，疊起來就是原本的手；轉動點與格子順序寫在 counter_hand.gd。
手臂、手腕、顏色都照原本那三張手（hand_open.png），換動作時不會跳。
"""
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[3] / "art/minigames/counter"
CELL = (300, 380)
TOP = 40                      # 格子上面多留的空間
WRIST = (178.0, 332.0 + TOP)  # 手腕環的中心在格子裡的位置
BIG = 4

# 原圖座標。socket 是關節後面不動的暗處，畫在最底下。
PINCH = dict(size=.54, turn=11.4, wrist=(426, 884), layers=[
    ("socket", [[(255, 572), (350, 566), (352, 600), (300, 625), (262, 632)], [(445, 540), (524, 540), (524, 562), (570, 562), (572, 592), (600, 592), (604, 660), (445, 606)]]),
    ("fingers_tip", [[(385, 330), (600, 330), (600, 500), (572, 500), (522, 497), (522, 468), (430, 470), (385, 440)]]),
    ("fingers", [[(430, 440), (522, 437), (526, 463), (575, 463), (578, 496), (600, 498), (600, 640), (565, 612), (520, 596), (445, 592)]]),
    ("thumb_tip", [[(250, 370), (395, 370), (395, 470), (352, 488), (280, 490)]]),
    ("thumb", [[(255, 462), (352, 460), (352, 592), (313, 616), (262, 632)]]),
    ("palm", [[(255, 636), (269, 627), (313, 610), (343, 590), (374, 614), (390, 624), (400, 621), (430, 598), (452, 575), (517, 580), (527, 588), (565, 597), (575, 620),
               (615, 650), (560, 860), (536, 912), (520, 884), (470, 860), (400, 850), (340, 852), (322, 860)]])])
PEN = dict(size=.535, turn=-34.8, wrist=(733, 692), layers=[
    ("palm", None),
    ("index", [[(300, 346), (374, 274), (446, 230), (476, 206), (520, 228), (610, 288), (622, 318), (590, 352), (548, 356), (532, 345), (478, 290), (470, 290), (420, 342), (386, 372), (345, 372)]]),
    ("pen", [[(196, 330), (275, 348), (300, 350), (826, 510), (832, 536), (815, 552), (270, 392), (196, 346)]]),
    ("thumb", [[(306, 392), (330, 384), (374, 398), (418, 442), (446, 462), (504, 508), (528, 524), (508, 548), (488, 600), (456, 588), (380, 540), (366, 512), (330, 458)]])])
# 橫拿鉛筆（第四章）：手掌和握筆那張同一個位置，所以大小、角度、手腕都一樣；筆伸出格子左邊，整支往右放 aside 這麼多。
PENCIL = dict(grey=True, aside=60, size=.535, turn=-34.8, wrist=(733, 692), layers=[
    ("palm", None),
    ("index", [[(250, 462), (300, 425), (345, 404), (446, 358), (460, 350), (562, 317), (590, 334), (602, 374), (592, 397), (562, 408), (465, 424), (432, 440), (368, 464), (312, 482), (264, 480)]]),
    ("pencil", [[(126, 508), (181, 479), (257, 470), (322, 466), (377, 448), (470, 432), (530, 424), (562, 430), (562, 492), (497, 499), (423, 505), (322, 512), (188, 538), (126, 517)]]),
    ("thumb", [[(303, 513), (322, 501), (400, 522), (419, 525), (478, 542), (499, 554), (493, 587), (474, 621), (405, 590), (400, 584), (317, 552)]])])

# 捏著書頁的一角（第六章）：食指在紙後面、拇指在紙前面，所以食指和拇指各自一格，中間夾得進一張紙。
FLIP = dict(plain=.93, size=.83, turn=-20, wrist=(717, 696), cut=[(0, 0), (1024, 0), (1024, 652), (786, 654), (760, 655), (739, 660), (716, 671), (698, 685), (676, 703), (640, 714), (0, 714)], layers=[
    ("palm", None),
    ("index", [[(550, 318), (622, 318), (672, 344), (690, 388), (716, 466), (690, 460), (662, 459), (630, 466), (622, 455), (628, 440), (621, 386), (600, 380), (585, 384), (555, 384)]]),
    ("thumb", [[(434, 402), (474, 402), (497, 440), (522, 460), (519, 472), (560, 521), (574, 538), (562, 562), (546, 584), (530, 590), (519, 576), (514, 560), (472, 502), (460, 488), (436, 440)]])])


def mask(size, shapes):
    big = Image.new("L", (size[0] * 2, size[1] * 2))
    for shape in shapes:
        ImageDraw.Draw(big).polygon([(x * 2, y * 2) for x, y in shape], fill=255)
    return np.array(big.resize(size, Image.LANCZOS)) / 255.0


def warm(px, like):
    """金屬的冷灰換成原本那隻手的暖灰，明暗的分布也照它；再加一點磨掉漆的小斑。"""
    def split(image):
        rgb = image[..., :3].astype("float32") / 255
        lab = cv2.cvtColor(rgb, cv2.COLOR_RGB2LAB)
        metal = (image[..., 3] > 200) & (rgb[..., 2] - rgb[..., 0] < .1) & (np.ptp(rgb, axis=2) < .3)
        return lab, metal
    lab, metal = split(px)
    aim, body = split(like)
    marks = np.linspace(0, 100, 41)
    light = np.interp(lab[..., 0], np.percentile(lab[..., 0][metal], marks), np.percentile(aim[..., 0][body], marks))
    bands = np.linspace(0, 100, 11)
    middle = (bands[:-1] + bands[1:]) / 2
    out = np.stack([light] + [np.interp(light, middle, [np.median(aim[..., c][body & (aim[..., 0] >= a) & (aim[..., 0] < b + .1)]) if (body & (aim[..., 0] >= a) & (aim[..., 0] < b + .1)).sum() > 20 else 4.0 for a, b in zip(bands[:-1], bands[1:])]) for c in (1, 2)], -1)
    rng = np.random.default_rng(614)
    noise = lambda x, y: cv2.GaussianBlur(rng.random(light.shape).astype("float32"), (0, 0), sigmaX=x, sigmaY=y)
    grime, patch, rub = noise(1.3, 2.2), noise(24, 24), noise(1.1, 14)
    metal_only = np.clip((light - 38) / 12, 0, 1)   # 筆和關節的暗處不磨
    worn = cv2.GaussianBlur(((grime > np.percentile(grime, 99.2)) & (patch > np.percentile(patch, 60))).astype("float32"), (0, 0), .9)
    out[..., 0] -= (worn * 26 + np.clip((rub - rub.mean()) / rub.std(), 0, 2.5) * 3.2) * metal_only
    out[..., 2] += worn * 5 * metal_only
    gold = (px[..., 0].astype(int) - px[..., 2] > 45)[..., None]   # 筆尖和筆環留著金色
    rgb = np.clip(cv2.cvtColor(out.astype("float32"), cv2.COLOR_LAB2RGB), 0, 1) * 255
    return np.dstack([np.where(gold, px[..., :3], rgb), px[..., 3]]).astype("uint8")


def behind(px, taken):
    """手指和筆挪開一點時看得到的後面：從旁邊的顏色往裡補一小圈，暗一階，也不超出原本的輪廓。"""
    left = px[..., 3] / 255.0 * (1 - taken)
    solid = (left > .5).astype("uint8")
    near = cv2.dilate(solid, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (61, 61)))
    inside = cv2.erode((px[..., 3] > 128).astype("uint8"), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (19, 19)))
    hole = ((near > 0) & (solid == 0) & (inside > 0)).astype("uint8")
    rgb = cv2.inpaint(px[..., :3].copy(), cv2.dilate(((taken > .02) & (px[..., 3] > 0)).astype("uint8"), np.ones((5, 5))), 5, cv2.INPAINT_TELEA)
    rgb = np.where((taken > .5)[..., None], rgb * .42, rgb)
    alpha = np.maximum(left, hole)
    count, labels, stats, _ = cv2.connectedComponentsWithStats((alpha > .1).astype("uint8"))
    alpha = np.where(labels == 1 + np.argmax(stats[1:, cv2.CC_STAT_AREA]), alpha, 0)
    return np.dstack([np.where(taken[..., None] > .02, rgb, px[..., :3]), alpha * 255]).astype("uint8")


def place(px, spec, aside=0):
    """轉成手臂直直往下，手腕對到同一點。"""
    angle = np.deg2rad(-spec["turn"])
    c, s = np.cos(angle) * spec["size"] * BIG, np.sin(angle) * spec["size"] * BIG
    x, y = spec["wrist"]
    turn = np.array([[c, -s, (WRIST[0] + aside) * BIG - c * x + s * y], [s, c, WRIST[1] * BIG - s * x - c * y]])
    pre = px.astype("float32")
    pre[..., :3] *= pre[..., 3:] / 255
    big = cv2.warpAffine(pre, turn, (CELL[0] * BIG, CELL[1] * BIG), flags=cv2.INTER_AREA)
    small = cv2.resize(big, CELL, interpolation=cv2.INTER_AREA)
    small[..., :3] /= np.maximum(small[..., 3:], 1) / 255
    return Image.fromarray(np.clip(small, 0, 255).astype("uint8"))


def pieces(source, spec, like):
    raw = np.array(Image.open(source).convert("RGBA"))
    grey = raw.copy()
    if spec.get("grey"):   # 畫成米白色的：先去色，才會跟另外兩張一樣是金屬
        grey[..., :3] = raw[..., :3].mean(-1, keepdims=True)
    px = warm(grey, like)
    if "plain" in spec:   # 顏色本來就對的，只壓暗一點
        px = raw.copy()
        px[..., :3] = (px[..., :3] * spec["plain"]).astype("uint8")
    size = (px.shape[1], px.shape[0])
    masks = {name: mask(size, shapes) for name, shapes in spec["layers"] if shapes}
    out = []
    for name, shapes in spec["layers"]:
        if shapes is None:   # 握筆的手掌：手指和筆以外的全部，手腕環以下不要
            taken = np.clip(sum(masks.values()), 0, 1)
            cut = mask(size, [spec["cut"]] if "cut" in spec else [[(0, 0), (1024, 0), (1024, 590), (822, 624), (775, 636), (716, 668), (664, 716), (640, 756), (560, 760), (0, 760)]])
            layer = behind(px, taken)
            layer[..., 3] = (layer[..., 3] * cut).astype("uint8")
        else:
            m = masks[name]
            if name in ("pen", "pencil"):   # 食指和拇指壓在筆上面的地方，筆不重複畫
                m = m * (1 - np.clip(masks["index"] + masks["thumb"], 0, 1))
            layer = (raw if name == "pencil" else px).copy()   # 鉛筆的綠漆和木頭留著
            layer[..., 3] = (layer[..., 3] * m).astype("uint8")
        out.append((name, place(layer, spec, spec["aside"] if name == "pencil" else 0)))
    return out


def arm(like):
    """手腕以下那一段：手掌的弧線以上不要。"""
    px = like.copy()
    keep = mask((px.shape[1], px.shape[0]), [[(112, 336), (120, 322), (134, 315), (180, 309), (226, 316), (240, 330), (290, 400), (290, 1096), (0, 1096), (0, 520), (92, 400), (92, 345)]])
    px[..., 3] = (px[..., 3] * keep).astype("uint8")
    return Image.fromarray(px)


def main():
    source = Path(sys.argv[1])
    like = np.array(Image.open(OUT / "hand_open.png").convert("RGBA"))
    cells = pieces(source / "hand_pinch.png", PINCH, like[:430]) + pieces(source / "hand_pen.png", PEN, like[:430]) + pieces(source / "hand_pencil.png", PENCIL, like[:430]) + pieces(source / "hand_flip.png", FLIP, like[:430])
    lower = arm(like)
    sheet = Image.new("RGBA", (CELL[0] * 6 + lower.width, max(lower.height, CELL[1] * 3)))
    for i, (name, cell) in enumerate(cells):
        sheet.paste(cell, (CELL[0] * (i % 6), CELL[1] * (i // 6)))
        print(i, name, cell.getbbox())
    sheet.paste(lower, (CELL[0] * 6, 0))
    sheet.save(OUT / "hand_parts.png", optimize=True)
    print(sheet.size)
    for spec, points in ((PINCH, dict(fingers=(510, 572), fingers_tip=(520, 470), thumb=(308, 598), thumb_tip=(318, 478), touch=(386, 372))),
                         (PEN, dict(index=(565, 330), thumb=(500, 550), pen=(620, 478), nib=(200, 336))),
                         (PENCIL, dict(index=(584, 362), thumb=(488, 582), pencil=(545, 463), lead=(146, 511))),
                         (FLIP, dict(index=(655, 456), thumb=(543, 560), touch=(520, 392)))):
        turn, size = np.deg2rad(-spec["turn"]), spec["size"]
        for name, (x, y) in points.items():
            x, y = (x - spec["wrist"][0]) * size, (y - spec["wrist"][1]) * size
            print(name, round(WRIST[0] + x * np.cos(turn) - y * np.sin(turn)), round(WRIST[1] + x * np.sin(turn) + y * np.cos(turn)))


main()
