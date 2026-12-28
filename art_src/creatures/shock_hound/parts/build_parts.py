"""電擊犬的零件：把整隻的立繪 full.png 切成會各自轉動的零件，寫到 art/creatures/shock_hound/，並把關節位置寫回 art/creatures/shock_hound.json。

- 胸、腰、骨盆是同一張 body.png，遊戲裡當網格彎（motion.spine 的 chest、waist、hip）。
- 腿四節（上、中、下、腳掌）只切近側那條；遠側用同一張圖調暗，見 shock_hound.json 的 tint。
- 尾巴五節；下巴、脖子、頭各一張；眼睛和尾巴夾子的電光另外存成 *_glow.png（遊戲裡不受光）。
- 立繪上被擋住的地方（近側肩膀下的胸、大腿後的骨盆）用同一隻狗的肋板與管線鏡射鋪滿，調暗，補外框線。

用法：python art_src/creatures/shock_hound/parts/build_parts.py [--check=<輸出圖>]
切完跑 `godot --headless --path . res://tools/art/paint_normals.tscn -- --only=creatures` 重畫法線（別的生物有變動就還原），
再跑 `godot --headless --path . res://tools/art/build_hit_shapes.tscn`（受擊外形）。
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
OUT = ROOT / "art/creatures/shock_hound"
WORLD = 1100 / 34  # 立繪幾個像素＝遊戲裡一個世界像素（鼻尖到臀 34，和舊的一樣長）
TEX = 8  # 貼圖幾個像素＝一個世界像素（texture_scale 0.125）
ORIGIN = (680, 962)  # 立繪上哪一點是生物的原點（四隻腳中間的地面）
REAR_DROP = 9  # 立繪有透視，後腳的底比前腳高這麼多；放到同一條地面上
FAR = (1.6, 0.0)  # 遠側的腿比近側往前多少（世界像素）
JSON = ROOT / "art/creatures/shock_hound.json"
BLACK = (16, 16, 19)

# 關節（立繪座標）
J = {
    "body": (690, 380), "neck": (1062, 300), "head": (1200, 143), "jaw": (1250, 200),
    "rear_thigh": (460, 395), "rear_shank": (446, 606), "rear_meta": (322, 781), "rear_paw": (330, 927),
    "front_upper": (1010, 389), "front_lower": (947, 597), "front_meta": (946, 832), "front_paw": (982, 941),
    "tail": (418, 350), "tail_2": (352, 404), "tail_3": (317, 495), "tail_4": (296, 588), "tail_5": (249, 691),
}
TAIL = [J["tail"], (375, 378), J["tail_2"], (333, 440), J["tail_3"], (305, 545), J["tail_4"], (277, 645), J["tail_5"], (205, 733), (130, 778)]

# 每個零件的範圍：多邊形與圓（立繪座標）。under＝轉開時會露出來的底，先畫在下面。
SHAPE = {
    "rear_thigh": {"poly": [[(425, 368), (410, 376), (394, 390), (385, 425), (390, 470), (402, 530), (413, 585), (430, 587), (431, 574), (445, 575), (470, 575), (477, 613), (500, 620), (508, 600),
                             (520, 540), (528, 470), (529, 425), (516, 405), (498, 400), (499, 385), (490, 365), (470, 356), (445, 356)]], "circle": [(460, 395, 40)]},
    "rear_shank": {"poly": [[(419, 585), (418, 606), (411, 618), (400, 620), (387, 635), (377, 655), (371, 675), (350, 704), (334, 726), (322, 741), (326, 750), (334, 758), (337, 768), (340, 798),
                             (356, 796), (357, 774), (368, 763), (388, 744), (408, 726), (430, 709), (458, 690), (462, 679), (474, 667), (482, 659), (499, 658), (507, 647), (507, 632), (478, 618),
                             (472, 620)]], "circle": [(446, 606, 28)], "under": [(322, 781, 15)], "dark": [[(462, 572), (482, 612), (502, 622), (500, 640), (466, 640)]]},
    "rear_meta": {"poly": [[(326, 742), (312, 742), (302, 752), (300, 772), (304, 781), (304, 798), (302, 814), (308, 824), (312, 860), (316, 900), (315, 914), (322, 918), (340, 916), (350, 912),
                            (348, 895), (344, 860), (347, 828), (347, 803), (341, 797), (334, 765), (326, 760)]], "circle": [(322, 781, 18)], "under": [(330, 927, 10)]},
    "rear_paw": {"poly": [[(330, 914), (344, 908), (356, 907), (376, 909), (382, 920), (388, 927), (396, 946), (390, 951), (368, 954), (345, 954), (328, 950), (328, 942)]], "circle": [(330, 927, 13)]},
    "front_upper": {"poly": [[(986, 380), (978, 400), (962, 422), (951, 450), (955, 480), (958, 503), (952, 508), (944, 545), (936, 572), (950, 574), (970, 580), (976, 588), (993, 590), (1010, 571),
                              (1032, 540), (1058, 501), (1069, 480), (1079, 440), (1078, 415), (1068, 392), (1053, 372), (1034, 362), (1010, 360), (992, 367)]], "circle": [(1010, 389, 27)], "under": [(947, 597, 17)]},
    "front_lower": {"poly": [[(930, 573), (916, 584), (911, 600), (916, 612), (926, 619), (919, 625), (919, 641), (924, 660), (926, 720), (930, 780), (931, 800), (926, 803), (925, 817), (934, 824), (958, 822),
                              (977, 822), (977, 800), (980, 740), (984, 700), (989, 670), (996, 640), (990, 612), (988, 592), (975, 588)]], "circle": [(947, 597, 28)], "under": [(946, 832, 15)]},
    "front_meta": {"poly": [[(930, 822), (927, 834), (933, 845), (941, 852), (943, 862), (938, 867), (940, 875), (948, 877), (955, 893), (962, 910), (963, 925), (968, 931), (985, 930), (1001, 921), (994, 909),
                             (988, 890), (981, 865), (974, 848), (977, 836), (976, 822), (960, 818)]], "circle": [(946, 832, 19)], "under": [(982, 941, 10)]},
    "front_paw": {"poly": [[(982, 929), (996, 921), (1010, 915), (1029, 919), (1041, 938), (1049, 952), (1045, 961), (1026, 964), (980, 961), (980, 953), (972, 946)]], "circle": [(982, 941, 13)]},
    "jaw": {"poly": [[(1248, 192), (1262, 192), (1290, 203), (1312, 212), (1335, 224), (1360, 236), (1354, 247), (1335, 250), (1308, 241), (1290, 232), (1252, 217)]], "dark": [[(1250, 190), (1285, 196), (1328, 212), (1334, 224), (1300, 214), (1256, 204)]]},
    "head": {"poly": [[(1082, 118), (1094, 88), (1120, 64), (1150, 49), (1176, 53), (1196, 68), (1250, 74), (1290, 94), (1309, 120), (1311, 132), (1360, 161), (1390, 181), (1401, 200), (1390, 216), (1368, 229), (1345, 226),
                       (1330, 219), (1308, 209), (1288, 201), (1266, 194), (1256, 199), (1255, 214), (1236, 214), (1216, 200), (1206, 184), (1207, 170), (1190, 168), (1176, 152), (1178, 130), (1188, 119), (1155, 119),
                       (1137, 101), (1122, 109), (1100, 108)]], "circle": [(1200, 143, 25)]},
    "neck": {"poly": [[(1137, 99), (1190, 118), (1196, 143), (1207, 172), (1217, 200), (1242, 216), (1200, 226), (1172, 272), (1162, 300), (1156, 340), (1130, 359), (1104, 373), (1094, 365), (1084, 340), (1064, 315),
                       (1040, 291), (1015, 270), (995, 262), (984, 258), (1000, 244), (1040, 207), (1050, 199), (1080, 163), (1120, 118)]], "under": [(1200, 143, 20)],
             "dark": [[(1000, 262), (1040, 290), (1066, 316), (1088, 345), (1098, 372), (1070, 372), (1030, 330)]]},
}
TORSO = [(408, 372), (412, 345), (440, 328), (470, 303), (500, 293), (530, 288), (870, 288), (960, 257), (985, 255), (1040, 289), (1066, 314), (1086, 340), (1100, 368), (1118, 366), (1132, 385), (1123, 430), (1120, 462),
         (1107, 492), (1090, 522), (1064, 545), (1035, 562), (1000, 571), (965, 566), (930, 558), (880, 568), (840, 559), (780, 521), (720, 479), (680, 453), (640, 436), (610, 433), (587, 438), (562, 456), (530, 470), (490, 474),
         (452, 464), (428, 442), (414, 410)]
# 線材露在外面的地方：脖子、腰。
WIRES = [SHAPE["neck"]["poly"][0], [(500, 290), (700, 290), (690, 345), (660, 370), (690, 420), (600, 430), (520, 440), (400, 470), (380, 380), (520, 330)]]
# 身體上要補的洞：(近側零件蓋住的地方與遠側的腿, 拿哪一塊鋪, 亮度)
HOLES = [
    ([(905, 505), (950, 500), (946, 400), (975, 372), (1000, 352), (1040, 354), (1066, 378), (1082, 420), (1078, 460), (1064, 545), (1000, 580), (920, 566)], (770, 385, 890, 500), 0.62),
    ([(380, 368), (424, 366), (448, 352), (500, 352), (524, 395), (540, 430), (590, 430), (600, 480), (380, 490)], (575, 325, 680, 398), 0.8),
]


def ink(rgb: np.ndarray) -> np.ndarray:
    """灰底去掉，線材之間的小洞也一起：狗身上沒有亮到像灰底的顏色（眼睛是青色，最暗的那一色很低）。"""
    return np.clip((205.0 - rgb.min(axis=2)) / 60.0, 0.0, 1.0)


def bundle_wires(rgb: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    """脖子和腰的線材縮到遊戲大小會糊成一團：細線併成幾束、整塊壓暗；旁邊的板子不動。外緣一圈換成外框線的黑，灰底才不會滲進來。"""
    size = (rgb.shape[1], rgb.shape[0])
    plate = Image.fromarray((rgb.max(axis=2) > 66).astype(np.uint8) * 255).filter(ImageFilter.MinFilter(11)).filter(ImageFilter.MaxFilter(17))
    where = mask_of(size, WIRES) * (1 - np.asarray(plate) / 255.0)
    where = np.asarray(Image.fromarray((where * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5)))[..., None] / 255.0
    merged = np.asarray(Image.fromarray(rgb.astype(np.uint8)).filter(ImageFilter.MedianFilter(9))).astype(np.float32) * 0.8
    out = rgb * (1 - where) + merged * where
    # 夜裡的場景把兩層平塗壓成一片黑：受光的那一層提亮，暗的那一層和線不動。
    lit = np.clip((out.max(axis=2) - 62) / 24, 0, 1)
    out = out * (1 + 0.5 * lit * lit * (3 - 2 * lit))[..., None]
    return np.where((alpha < 0.99)[..., None], np.array(BLACK, np.float32), out)


def mask_of(size, polys=(), circles=()) -> np.ndarray:
    big = Image.new("L", (size[0] * 2, size[1] * 2))
    draw = ImageDraw.Draw(big)
    for poly in polys:
        draw.polygon([(x * 2, y * 2) for x, y in poly], fill=255)
    for x, y, r in circles:
        draw.ellipse([(x - r) * 2, (y - r) * 2, (x + r) * 2, (y + r) * 2], fill=255)
    return np.asarray(big.resize(size, Image.BOX)) / 255.0


def over(top: np.ndarray, top_a: np.ndarray, under: np.ndarray, under_a: np.ndarray):
    a = top_a + under_a * (1 - top_a)
    rgb = (top * top_a[..., None] + under * (under_a * (1 - top_a))[..., None]) / np.maximum(a, 1e-4)[..., None]
    return rgb, a


def tile(rgb: np.ndarray, box) -> np.ndarray:
    patch = rgb[box[1]:box[3], box[0]:box[2]]
    patch = np.concatenate([patch, patch[:, ::-1]], axis=1)
    patch = np.concatenate([patch, patch[::-1]], axis=0)
    h, w = rgb.shape[:2]
    return patch[np.arange(h)[:, None] % patch.shape[0], np.arange(w)[None, :] % patch.shape[1]]


def body(rgb: np.ndarray, alpha: np.ndarray, size) -> tuple:
    inside = mask_of(size, [TORSO])
    out, a = rgb.copy(), alpha.copy()
    for poly, patch, light in HOLES:
        hole = np.asarray(Image.fromarray((mask_of(size, [poly]) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2))) / 255.0
        fill = tile(rgb, patch) * light
        out = out * (1 - hole[..., None]) + fill * hole[..., None]
        a = np.maximum(a, hole)
        # 補上的那一段下緣要有和別處一樣粗的外框線。
        thin = np.asarray(Image.fromarray((inside * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(9))) / 255.0
        line = (inside * (1 - thin) * hole)[..., None]
        out = out * (1 - line) + np.array(BLACK) * line
    return out, a * inside


def tail_piece(index: int, size) -> np.ndarray:
    """第 index 節：離這一段中線最近的像素，加上兩端關節的圓。"""
    ys, xs = np.mgrid[0:size[1], 0:size[0]]
    near = np.full((size[1], size[0]), np.inf)
    owner = np.zeros((size[1], size[0]), int)
    for k in range(len(TAIL) - 1):
        a, b = np.array(TAIL[k], float), np.array(TAIL[k + 1], float)
        t = np.clip(((xs - a[0]) * (b - a)[0] + (ys - a[1]) * (b - a)[1]) / ((b - a) @ (b - a)), 0, 1)
        d = np.hypot(xs - a[0] - t * (b - a)[0], ys - a[1] - t * (b - a)[1])
        owner = np.where(d < near, min(k // 2, 4), owner)
        near = np.minimum(near, d)
    mine = ((owner == index) & (near < (34 if index == 4 else 17))).astype(float)
    joints = [J["tail"], J["tail_2"], J["tail_3"], J["tail_4"], J["tail_5"]]
    ends = [joints[index]] + ([joints[index + 1]] if index < 4 else [])
    return np.maximum(mine, mask_of(size, (), [(x, y, 9) for x, y in ends]))


def save(name: str, rgb: np.ndarray, a: np.ndarray, pivot, info: dict) -> None:
    solid = np.argwhere(a > 0.05)
    (y0, x0), (y1, x1) = solid.min(axis=0) - 6, solid.max(axis=0) + 7
    k = TEX / WORLD
    w, h = int(np.ceil((x1 - x0) * k)), int(np.ceil((y1 - y0) * k))
    # 先乘透明度再縮，灰底的顏色才不會滲進邊緣。
    rgba = np.dstack([rgb * a[..., None], a * 255]).astype(np.float32)
    box = (float(x0), float(y0), float(x0 + w / k), float(y0 + h / k))
    small = np.dstack([np.asarray(Image.fromarray(rgba[..., c], "F").resize((w, h), Image.LANCZOS, box=box)) for c in range(4)])
    alpha = np.clip(small[..., 3], 0, 255)
    color = np.clip(small[..., :3] / np.maximum(alpha, 1.0)[..., None] * 255.0, 0, 255)
    color[alpha < 8] = BLACK
    alpha[alpha < 8] = 0
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.dstack([color, alpha]).astype(np.uint8), "RGBA").save(OUT / f"{name}.png")
    info[name] = {"pivot": [round((pivot[0] - x0) * k, 2), round((pivot[1] - y0) * k, 2)], "at": [round((pivot[0] - ORIGIN[0]) / WORLD, 3), round((pivot[1] + (REAR_DROP if name.startswith("rear") else 0) - ORIGIN[1]) / WORLD, 3)], "size": [w, h]}


def build() -> dict:
    image = Image.open(HERE / "full.png").convert("RGB")
    size = image.size
    rgb = np.asarray(image).astype(np.float32)
    alpha = ink(rgb)
    rgb = bundle_wires(rgb, alpha)
    info: dict = {}
    for name, shape in SHAPE.items():
        a = alpha * mask_of(size, shape.get("poly", ()), shape.get("circle", ()))
        dark = mask_of(size, shape.get("dark", ()), shape.get("under", ()))
        out, a = over(rgb, a, np.broadcast_to(np.array(BLACK, np.float32), rgb.shape), dark)
        if name == "head":
            glow = mask_of(size, (), [(1278, 131, 9)]) * np.clip((rgb[..., 1] - rgb[..., 0] - 20) / 60, 0, 1)
            save("head_glow", rgb, glow, J["head"], info)
        save(name, out, a, J[name], info)
    torso, torso_a = body(rgb, alpha, size)
    # 尾巴、脖子各自有一張，身體上只留到裙邊底下。
    save("body", torso, torso_a, J["body"], info)
    for i in range(5):
        name = "tail" if i == 0 else f"tail_{i + 1}"
        save(name, rgb, alpha * tail_piece(i, size), J[name], info)
    spark = np.zeros(rgb.shape, np.float32) + np.array((120, 235, 255), np.float32)
    tips = mask_of(size, [[(122, 762), (128, 769), (186, 742), (184, 736)], [(136, 787), (143, 793), (194, 757), (190, 751)]])
    save("tail_glow", spark, tips * alpha, J["tail_5"], info)
    return info


def write_joints(info: dict) -> None:
    """把關節位置寫回生物定義檔：只改 pivot 與 pos，動作不動。"""
    text = JSON.read_text(encoding="utf8")
    parts = {part["name"]: part for part in json.loads(text)["parts"]}

    def at(name: str) -> tuple:
        x, y = info[Path(parts[name]["file"]).stem]["at"]
        return (x + FAR[0], y + FAR[1]) if name.startswith("far_") else (x, y)

    lines = text.split("\n")
    for i, line in enumerate(lines):
        if not line.startswith('  {"name": '):
            continue
        part = json.loads(line.strip().rstrip(","))
        base = at(part["parent"]) if part.get("parent") else (0.0, 0.0)
        x, y = at(part["name"])
        part["pivot"], part["pos"] = info[Path(part["file"]).stem]["pivot"], [round(x - base[0], 3), round(y - base[1], 3)]
        lines[i] = "  " + json.dumps(part, ensure_ascii=False) + ("," if line.rstrip().endswith(",") else "")
    JSON.write_text("\n".join(lines), encoding="utf8", newline="\n")


def check(info: dict, path: str) -> None:
    """照原位疊回去和立繪比，再把每一片攤開。"""
    order = ["tail", "tail_2", "tail_3", "tail_4", "tail_5", "neck", "body", "jaw", "head", "rear_meta", "rear_shank", "rear_thigh", "rear_paw", "front_meta", "front_lower", "front_upper", "front_paw"]
    whole = Image.new("RGBA", (330, 250), (190, 190, 195, 255))
    for name in order:
        part = Image.open(OUT / f"{name}.png")
        at, pivot = info[name]["at"], info[name]["pivot"]
        whole.alpha_composite(part, (round(160 + at[0] * TEX - pivot[0]), round(238 + at[1] * TEX - pivot[1])))
    sheet = Image.new("RGBA", (1600, 1150), (150, 150, 155, 255))
    sheet.alpha_composite(whole.resize((990, 750), Image.LANCZOS), (0, 0))
    x, y, tall = 1000, 0, 0
    for name in ["body"] + [n for n in info if n != "body"]:
        part = Image.open(OUT / f"{name}.png")
        part = part.resize((part.width * 3, part.height * 3), Image.LANCZOS)
        if x + part.width > 1600:
            x, y, tall = (1000 if y + tall < 600 else 0), y + tall + 6, 0
            y = max(y, 756) if x == 0 else y
        sheet.alpha_composite(part, (x, min(y, 1150 - part.height)))
        x, tall = x + part.width + 6, max(tall, part.height)
    sheet.convert("RGB").save(path)


if __name__ == "__main__":
    parts = build()
    write_joints(parts)
    for arg in sys.argv[1:]:
        if arg.startswith("--check="):
            check(parts, arg.split("=", 1)[1])
