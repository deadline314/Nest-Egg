"""錨椅（NE-566）：椅子換成側面，人坐在上面才對；玻璃罩與底環沿用原本那張圖，拆成她後面的底色、她前面的反光。

    D:/ComfyUI/.venv/Scripts/python.exe art_src/items/anchor_chair_side/build.py

輸入：chair_s25801.png（側面的空椅子）、dome_source.png（原本正面椅子的那張圖）。
輸出：art/environment/scene_props/broadcast_roof/ 的 broadcast_roof__glass_dome_chair.png（底環與椅子，含 _n、_glow）、
broadcast_roof__glass_dome_back.png（罩子的底色）與 broadcast_roof__glass_dome_front.png（罩子的反光與雨滴）、
broadcast_roof__glass_dome_lip.png（底環的前緣在她的鞋前面，椅子的扶手在她的腰前面）。四張同一個畫布。
玻璃是透明的，罩頂掛一盞暖黃的燈照著她，和「棘和他母親」那支短片同一個樣子（ST-99）；燈座畫在椅子那張，亮著的燈泡和燈罩裡面在 _glow。
"""
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "tools/assets"))
import qwen_matte as qm  # noqa: E402

OUT = ROOT / "art/environment/scene_props/broadcast_roof"
DENSITY = 12.0          # 貼圖像素／世界像素
GROW = 1.12             # 比原本的罩子大多少：坐著的大人放得進去
SOURCE_DENSITY = 8.0
RING = 353              # 底環從這一列開始（dome_source.png）
GLASS = [(0, (52, 85, 121)), (190, (53, 85, 121)), (262, (56, 90, 125)), (300, (60, 108, 143)), (330, (68, 143, 179)), (352, (74, 166, 206))]   # 罩子的底色只隨高度變：[列, 顏色]，取自沒有東西的地方
OLD_CHAIR = [(76, 82), (190, 82), (184, 131), (204, 131), (204, 200), (238, 202), (238, 232), (228, 240), (228, 352), (33, 352), (33, 240), (29, 232), (29, 202), (60, 200), (60, 131), (78, 131)]
OLD_BOX = (88, 204)     # 原本的控制箱與電線蓋住的欄：底環由兩旁補過來
BOW = 1.4               # 底環中間比補的起點低多少
CHAIR_SCALE = 24.0      # chair_s25801.png 每個世界像素多少像素：椅面離腳踏 15，剛好是她的小腿
CHAIR_BOX = (59, 24, 802, 968)
CHAIR_FOOT = 367        # 椅腳踩在底環上的那一列（dome_source.png）
CHAIR_RIGHT = 5         # 椅子往靠背那邊移幾個貼圖像素：她的鞋尖才不會頂到玻璃
RIM = (134, 361, 132, 10.5)     # 底環上面那一片的橢圓（中心、半徑）：下半圈以外是前緣，畫在她的鞋前面
LABELS = [(362, 850, 388, 888), (398, 850, 424, 888)]   # 控制箱開關旁像字的刻痕
SWITCHES = [(368, 857, 382, 876), (404, 857, 418, 872)]
PANEL = (240, 549, 260, 598)    # 控制箱上三顆燈的小面板（成品像素）：母親每被讀一次滅一顆（NE-567），亮的部分由遊戲畫
OLD_SWITCHES = (234, 556, 264, 574)
LAMPS = [(250, 558), (250, 573.5), (250, 589)]

PANE = (196, 206, 212)  # 透明玻璃的顏色
WARM = [(0, (236, 178, 78), 0.86), (150, (190, 132, 48), 0.80), (330, (112, 82, 36), 0.72), (560, (52, 46, 32), 0.62)]     # 燈亮著時玻璃裡的光：[離燈泡多遠（成品像素）, 顏色, 多不透明]；停電時由遊戲把它調淡
SHINE = 0.42            # 反光留多少
TALLER = 144            # 罩子比原圖高多少（成品像素）：燈掛在她頭頂上方，不擋臉
STRETCH = (270, 550)    # 拉長的是罩子中間直的那一段（還沒拉高時的列），圓頂和底環不變形
ARMREST = [(243, 493), (292.5, 493), (291, 458), (318, 445), (516, 445), (544, 460), (544, 494), (570, 525), (569, 606), (528, 606), (526, 538), (500, 526), (275, 526), (272, 513.5), (243, 513.5)]     # chair_s25801.png 上的扶手與撐著它的管子
ARM_FOOT = (598, 634)   # 管腳從哪一列接到哪一列（chair_s25801.png）
STEEL = 1.55            # 細管子提亮多少：擺設共用的描邊會把這麼細的東西整條壓暗
BULB = (196, 100)       # 罩頂那盞燈的燈泡（成品像素）；data 的 light_offset 對著它
SHADE = [(190, 58), (202, 58), (205, 68), (222, 74), (238, 84), (246, 97), (146, 97), (154, 84), (170, 74), (187, 68)]
NECK = [(196, 60), (197, 47), (206, 37), (226, 33), (252, 37), (286, 52), (320, 78), (350, 122), (371, 180), (384, 250), (391, 330), (394, 424)]


def resize(rgba: np.ndarray, size: tuple[int, int]) -> np.ndarray:
    """縮放時不讓透明邊帶出黑邊。"""
    data = rgba.astype(np.float32)
    data[..., :3] *= data[..., 3:] / 255
    grow = size[0] > rgba.shape[1]
    data = np.clip(cv2.resize(data, size, interpolation=cv2.INTER_CUBIC if grow else cv2.INTER_AREA), 0, 255)
    data[..., :3] = np.clip(data[..., :3] / np.maximum(data[..., 3:] / 255, 1e-3), 0, 255)
    return data


def taller(layer: np.ndarray) -> np.ndarray:
    """罩子拉高 TALLER：只拉長中間直的那一段。"""
    top, foot = STRETCH
    rows = np.interp(np.arange(layer.shape[0] + TALLER), [0, top, foot + TALLER, layer.shape[0] + TALLER], [0, top, foot, layer.shape[0]])
    cols = np.arange(layer.shape[1])
    return cv2.remap(layer, *(m.astype(np.float32) for m in np.meshgrid(cols, rows)), cv2.INTER_LINEAR)


def over(top: np.ndarray, under: np.ndarray) -> np.ndarray:
    a, b = top[..., 3:] / 255, under[..., 3:] / 255
    alpha = a + b * (1 - a)
    return np.dstack([(top[..., :3] * a + under[..., :3] * b * (1 - a)) / np.maximum(alpha, 1e-3), alpha * 255])


def split_dome(source: np.ndarray) -> tuple[np.ndarray, ...]:
    rgb, alpha = source[..., :3].astype(np.float32), source[..., 3].astype(np.float32)
    rows = np.arange(source.shape[0])
    tint = np.stack([np.interp(rows, [row for row, _ in GLASS], [color[c] for _, color in GLASS]) for c in range(3)], 1)[:, None, :]
    share = np.clip((rgb - tint) / (255 - tint), 0, 1).max(-1)
    share[share < 0.05] = 0
    old = cv2.GaussianBlur(cv2.fillPoly(np.zeros(alpha.shape, np.uint8), [np.array(OLD_CHAIR)], 255), (0, 0), 2.0) / 255.0
    share *= (1 - old) * (alpha / 255)
    # 底環：前緣整圈留著，中間原本是控制箱的那一段由兩旁往中間補，順著弧線往下彎
    ring = source.astype(np.float32).copy()
    left, right = OLD_BOX
    for x in range(left, right + 1):
        t = (x - left) / (right - left)
        drop = BOW * (1 - (2 * t - 1) ** 2)
        for side, weight in ((left - 1, 1 - t), (right + 1, t)):
            column = np.stack([np.interp(rows - drop, rows, source[:, side, c].astype(np.float32)) for c in range(4)], 1)
            ring[:, x] = column * weight if side < left else ring[:, x] + column * weight
    inside = cv2.ellipse(np.zeros(alpha.shape, np.uint8), (134, 361), (124, 9), 0, 180, 360, 255, -1)     # 底環的上面，罩子裡面看得到的那一片
    ring[..., 3] = np.where((rows[:, None] >= RING + 8) | (inside > 0), ring[..., 3], 0)
    share[ring[..., 3] > 0] = 0
    share[RING - 10:, 40:228] = 0       # 罩子後緣落在底環上的那條亮線：在她後面，不畫到她的鞋上
    shape = alpha.copy()
    shape[RING + 8:] = 0
    back = np.dstack([np.broadcast_to(tint, rgb.shape), shape])
    lifted = np.where(share[..., None] > 0, (rgb - tint * (1 - share[..., None])) / np.maximum(share[..., None], 1e-3), 255)
    front = np.dstack([np.clip(lifted, 0, 255), share * 255])
    cx, cy, rx, ry = RIM
    arc = cy + ry * np.sqrt(np.clip(1 - ((np.arange(source.shape[1]) - cx) / rx) ** 2, 0, 1))
    lip = ring.copy()
    lip[..., 3] *= np.clip(rows[:, None] - arc[None, :], 0, 1)
    return back, front, ring, lip


def lamp_glow(back: np.ndarray) -> np.ndarray:
    """燈光照在玻璃裡面：靠近燈泡最亮，往下、往邊緣暗下去。刷痕讓它不是一片平滑的漸層。"""
    ys, xs = np.mgrid[:back.shape[0], :back.shape[1]].astype(np.float32)
    streaks = np.random.default_rng(99).normal(0, 1, back.shape[:2]).astype(np.float32)
    streaks = cv2.GaussianBlur(streaks, (0, 0), sigmaX=5, sigmaY=26)
    far = np.hypot(xs - BULB[0], ys - BULB[1]) + streaks / streaks.std() * 16
    steps = [step for step, _, _ in WARM]
    colour = [np.interp(far, steps, [c[i] for _, c, _ in WARM]) for i in range(3)]
    return np.dstack([*colour, back[..., 3] * np.interp(far, steps, [a for _, _, a in WARM])])


def clear_glass(back: np.ndarray, front: np.ndarray, rims: list[np.ndarray]) -> None:
    """原圖的玻璃是藍的、底環有一圈青光：改成透明玻璃，底環只剩淡淡的反光。"""
    back[:] = lamp_glow(back)
    grey = front[..., :3].mean(-1, keepdims=True)
    front[..., :3] = np.clip(grey + (np.array(PANE) - np.mean(PANE)) * 0.8, 0, 255)
    front[..., 3] *= SHINE
    for rim in rims:
        cyan = np.clip((rim[..., 1] - rim[..., 0] - 14) / 40, 0, 1)[..., None]
        value = rim[..., :3].mean(-1, keepdims=True)
        rim[..., :3] = rim[..., :3] * (1 - cyan) + value * np.array((0.50, 0.49, 0.47)) * cyan


def top_lamp(size: tuple[int, int]) -> tuple[np.ndarray, np.ndarray]:
    """罩頂的燈：一條彎管從椅背後面繞上來，掛一個淺淺的鐵燈罩。回傳燈座，和會發光的部分（燈泡、燈罩裡面的一圈）。"""
    ss = 6
    spot = lambda points: [(x * ss, y * ss) for x, y in points]
    body, lit = (Image.new("RGBA", (size[0] * ss, size[1] * ss), (0, 0, 0, 0)) for _ in range(2))
    d, g = ImageDraw.Draw(body), ImageDraw.Draw(lit)
    t = np.linspace(0, len(NECK) - 1, 200)
    pipe = [(float(np.interp(k, range(len(NECK)), [p[0] for p in NECK])), float(np.interp(k, range(len(NECK)), [p[1] for p in NECK]))) for k in t]
    kernel = np.ones(15) / 15
    smooth = [np.convolve(np.pad([p[c] for p in pipe], 7, mode="edge"), kernel, "valid") for c in (0, 1)]
    pipe = list(zip(*smooth))
    for width, colour, shift in ((7.0, (22, 24, 26), 0.0), (4.4, (86, 88, 86), 0.0), (1.3, (150, 150, 142), -0.9)):
        for x, y in pipe:
            x, y = (x + shift) * ss, (y + shift) * ss
            d.ellipse([x - width / 2 * ss, y - width / 2 * ss, x + width / 2 * ss, y + width / 2 * ss], fill=(*colour, 255))
    d.ellipse([146 * ss, 91 * ss, 246 * ss, 104 * ss], fill=(22, 24, 26, 255))
    d.polygon(spot(SHADE), fill=(60, 58, 52, 255))
    d.line([*spot(SHADE), spot(SHADE)[0]], fill=(22, 24, 26, 255), width=round(2.4 * ss), joint="curve")
    d.line(spot([(158, 87), (172, 78), (188, 72)]), fill=(128, 122, 104, 255), width=round(1.6 * ss), joint="curve")
    d.line(spot([(191, 64), (201, 64)]), fill=(120, 116, 102, 255), width=round(1.4 * ss))
    for x0, x1, y0, y1, colour in ((150, 242, 93.5, 102, (206, 134, 52)), (166, 226, 95, 101.5, (240, 178, 84))):
        d.ellipse([x0 * ss, y0 * ss, x1 * ss, y1 * ss], fill=(*colour, 255))
        g.ellipse([x0 * ss, y0 * ss, x1 * ss, y1 * ss], fill=(*colour, 210))
    for draw in (d, g):
        draw.ellipse([(BULB[0] - 9) * ss, (BULB[1] - 6) * ss, (BULB[0] + 9) * ss, (BULB[1] + 10) * ss], fill=(255, 236, 188, 255))
    return tuple(np.array(art.resize(size, Image.LANCZOS)).astype(np.float32) for art in (body, lit))


def side_chair() -> tuple[np.ndarray, np.ndarray]:
    """整張椅子，和只有扶手的那一層。"""
    chair = np.array(Image.open(HERE / "chair_s25801.png").convert("RGBA"))
    for box, switch in zip(LABELS, SWITCHES):
        x0, y0, x1, y1 = box
        keep = chair[switch[1]:switch[3], switch[0]:switch[2]].copy()
        chair[y0:y1, x0:x1, :3] = np.median(chair[y0:y1, x1 + 2:x1 + 6, :3].reshape(-1, 3), axis=0)
        chair[switch[1]:switch[3], switch[0]:switch[2]] = keep
    mask = Image.new("L", (chair.shape[1] * 4, chair.shape[0] * 4))
    ImageDraw.Draw(mask).polygon([(x * 4, y * 4) for x, y in ARMREST], fill=255)
    arm = chair.copy()
    arm[..., 3] = (chair[..., 3].astype(np.float32) * np.array(mask.resize(chair.shape[1::-1], Image.BOX)) / 255).astype(np.uint8)
    foot = slice(*ARM_FOOT)     # 管腳往下接到椅墊側面，不停在她的大腿上
    arm[foot, 520:575] = arm[ARM_FOOT[0] - 1, 520:575]
    arm[ARM_FOOT[1] - 4:ARM_FOOT[1], 520:575, :3] = 24
    colour = arm[..., :3].astype(np.float32)
    steel = np.clip((22 - (colour.max(-1) - colour.min(-1))) / 8, 0, 1) * np.clip((colour.mean(-1) - 60) / 40, 0, 1)
    arm[..., :3] = np.clip(colour * (1 + (STEEL - 1) * steel[..., None]), 0, 255).astype(np.uint8)
    x0, y0, x1, y1 = CHAIR_BOX
    return tuple(art[y0:y1, x0:x1][:, ::-1] for art in (chair, arm))      # 朝屋頂那一邊（左）


def lamp_panel(page: np.ndarray) -> None:
    """面板凹在箱子裡：深色的底、上緣有影子、下緣有一條亮邊；三顆沒亮的燈各一圈金屬框。"""
    x0, y0, x1, y1 = OLD_SWITCHES
    page[y0:y1, x0:x1, :3] = np.median(page[y1 + 2:y1 + 6, x0:x1, :3].reshape(-1, 3), axis=0)
    ss = 8
    x0, y0, x1, y1 = PANEL
    art = Image.new("RGBA", ((x1 - x0 + 4) * ss, (y1 - y0 + 4) * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(art)
    spot = lambda x, y: ((x - x0 + 2) * ss, (y - y0 + 2) * ss)
    d.rounded_rectangle([*spot(x0, y0), *spot(x1, y1)], 3 * ss, fill=(66, 71, 73, 255), outline=(28, 30, 32, 255), width=round(1.5 * ss))
    d.rounded_rectangle([*spot(x0 + 3, y0 + 3), *spot(x1 - 3, y1 - 3)], 2 * ss, fill=(40, 45, 49, 255))
    d.line([*spot(x0 + 3, y1 + 0.2), *spot(x1 - 3, y1 + 0.2)], fill=(168, 173, 173, 255), width=ss)
    for x, y in LAMPS:
        for r, colour in ((6.2, (22, 25, 27)), (5.2, (112, 118, 119)), (4.2, (24, 35, 38)), (3.6, (44, 66, 70))):
            d.ellipse([*spot(x - r, y - r), *spot(x + r, y + r)], fill=(*colour, 255))
        d.ellipse([*spot(x - 2.2, y - 2.4), *spot(x - 0.6, y - 1.0)], fill=(120, 148, 150, 255))
    art = np.array(art.resize((art.width // ss, art.height // ss), Image.LANCZOS)).astype(np.float32)
    box = page[y0 - 2:y1 + 2, x0 - 2:x1 + 2]
    box[:] = over(art, box)


def main() -> None:
    source = np.array(Image.open(HERE / "dome_source.png").convert("RGBA"))
    scale = DENSITY * GROW / SOURCE_DENSITY
    size = (round(source.shape[1] * scale), round(source.shape[0] * scale))
    back, front, ring, lip = (taller(resize(layer, size)) for layer in split_dome(source))
    cols = np.flatnonzero((back[..., 3] > 20).sum(axis=0) > 60)    # 罩子外面的碎點不要
    front[:, :cols[0] - 1] = front[:, cols[-1] + 2:] = 0
    clear_glass(back, front, [ring, lip])
    foot = round(CHAIR_FOOT * scale)
    pages = []
    for art in side_chair():
        art = resize(art, (round(art.shape[1] * DENSITY / CHAIR_SCALE), round(art.shape[0] * DENSITY / CHAIR_SCALE)))
        art[..., 3] = np.where(art[..., 3] < 24, 0, art[..., 3])
        page = np.zeros((size[1], size[0], 4), np.float32)
        x, y = round((size[0] - art.shape[1]) / 2) + CHAIR_RIGHT, foot - art.shape[0]
        page[y:y + art.shape[0], x:x + art.shape[1]] = art
        pages.append(page)
    lamp_panel(pages[0])
    page, arm = (np.pad(layer, ((TALLER, 0), (0, 0), (0, 0))) for layer in pages)
    size = (size[0], size[1] + TALLER)
    foot += TALLER
    lamp, bulb = top_lamp(size)
    lip = over(arm, lip)
    body = np.clip(over(over(page, lamp), ring), 0, 255) / 255
    name = OUT / "broadcast_roof__glass_dome_chair"
    qm.to_image(body.astype(np.float32)).save(f"{name}.png", optimize=True)
    qm.to_image(qm.normal_map(body.astype(np.float32), bevel_px=4.0)).save(f"{name}_n.png", optimize=True)
    bulb[..., 3] *= 1 - page[..., 3] / 255     # 椅子不發光
    lit = np.clip(bulb, 0, 255) / 255
    qm.to_image(lit.astype(np.float32)).save(f"{name}_glow.png", optimize=True)
    for layer, file in ((back, "back"), (front, "front"), (lip, "lip")):
        Image.fromarray(np.clip(np.round(layer), 0, 255).astype(np.uint8)).save(OUT / f"broadcast_roof__glass_dome_{file}.png", optimize=True)
    seat = foot - (CHAIR_BOX[3] - 605) * DENSITY / CHAIR_SCALE
    print(f"{size[0]}x{size[1]} px, {size[0] / DENSITY:.1f}x{size[1] / DENSITY:.1f} world; seat {(size[1] - seat) / DENSITY:.1f}, foot rest {(size[1] - foot) / DENSITY:.1f} above the deck")


if __name__ == "__main__":
    main()
