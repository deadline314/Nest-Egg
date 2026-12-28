"""老 K 的乾衣（NE-570）：把睡袍的身體與袖子切成零件，頭、手直接用老 K 原本的貼圖，小腿和拖鞋在 bare_leg.py。

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/old_k_robe/build.py

輸入：body.png（老 K 去掉手臂的立繪改穿睡袍）、sleeve.png（只有袖子），都和 old_k 的立繪同一張畫布、同一組關節。
seated.png 是坐在地上（slump）的樣子，只取腰帶以下的布：站姿的下襬是一片直筒，彎起來會變成一顆蛋（ST-72）。
輸出：art/characters/old_k_robe/parts/*.png 與 character.json。來源與提示詞在 source.json。
法線先用 paint_normals 產生，再用 --normals 跑一次這支：切口不是布的邊緣，不能照著反光。
"""
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(ROOT / "tools/comfyui"), str(HERE)]
import bare_leg  # noqa: E402
from cut_layers import NOTE, part_transform, render_part  # noqa: E402

OUT = ROOT / "art/characters/old_k_robe"
SHARED = "../old_k/"            # 沒換的零件用老 K 原本的檔案
NECK_WINDOW = (250, 60, 570, 380)  # neck.png 在立繪上的位置：重畫的脖子與領口（NE-661，neck.py）
HEM = 896                       # 睡袍下襬
ELBOW, CUFF_STRETCH = 425, 1.17  # 袖口拉長一點，蓋住手腕的切口
OVERLAP = 12
ELBOW_BLEND = 70                # 手肘上下各這麼長的一段，由上臂的方向慢慢轉到前臂的方向
CUT_BAND = 16                   # 切口旁這麼寬的法線改用旁邊同一片布的
BACK_ARM_TINT = 0.62            # 遠側手臂較暗
HAND_Z = 7                      # 手在袖口裡面：排在袖子後面
SLEEVE_Z = 8                    # 兩段袖子同一層；老 K 本體的前臂排在上臂前面，袖子照搬會在手肘露出一條反光的切口
# 坐在地上的下襬。座標都是 seated.png 的像素，密度和其他零件一樣（1 像素 = 0.05 世界像素）。
LAP_TOP = [(101, 801), (148, 784), (210, 762), (256, 745), (268, 740)]   # 貼著腰帶下緣那條深色線
LAP = LAP_TOP + [(269, 718), (273, 702), (281, 677), (287, 658), (296, 638), (315, 604), (350, 571), (388, 564), (421, 581), (440, 606), (480, 604),
                 (511, 638), (529, 689), (541, 740), (550, 742), (550, 975), (100, 975)]
LAP_SEAM = [(108, 790), (148, 774), (210, 752), (250, 736), (266, 744), (276, 741), (292, 733), (296, 748), (286, 764), (262, 776), (180, 802), (108, 817)]   # 腰帶和下襬之間的編輯殘渣，用布的底色補
LAP_CLOTH = (155, 795, 185, 812)     # 沒有折線的一小塊布，取底色
LAP_LINE = (74, 48, 18)             # 腰帶下緣和大腿折線的墨線
LAP_FAR = [(255, 744), (268, 740), (300, 716), (340, 680), (380, 648), (412, 620), (446, 606), (446, 540), (240, 540)]   # 後面那個膝蓋
LAP_FAR_TINT = 0.86
LAP_EDGE = [(540, 738), (543.5, 768), (543, 798), (537, 828), (533.5, 856), (536, 884), (541, 910), (540.5, 934), (534, 957)]   # 前緣垂下來的布邊：有一點起伏，不是直切
LAP_FOLD, LAP_CREASE = [(525, 862), (529, 898), (524, 930)], (128, 96, 44)
LAP_PIVOT, LAP_ANGLE = (240.00, 840.27), 2.0600                      # 坐好時近側大腿骨的位置與角度（反過來轉正）
LAP_SWITCH = 0.85                                                    # 快坐到地上才換，還在往下滑時用原本的下襬


def stretch_cuff(sleeve: Image.Image) -> Image.Image:
    low = sleeve.crop((0, ELBOW, sleeve.width, sleeve.height))
    tall = low.resize((low.width, round(low.height * CUFF_STRETCH)), Image.LANCZOS).crop((0, 0, low.width, low.height))
    out = sleeve.copy()
    out.paste(tall, (0, ELBOW))
    return out


def straight_sleeve(sleeve: Image.Image, joints: dict) -> tuple[Image.Image, dict]:
    """把整條袖子沿手肘轉直再切：兩段在重疊的地方就是同一片布，彎起來外緣也對得上。"""
    elbow = np.array(joints["elbow"], float)
    upper, lower = elbow - np.array(joints["shoulder"], float), np.array(joints["palm"], float) - elbow
    axis = upper / np.hypot(*upper)
    turn = np.arctan2(lower[1], lower[0]) - np.arctan2(upper[1], upper[0])
    y, x = np.mgrid[0:sleeve.height, 0:sleeve.width].astype("float64")
    dx, dy = x - elbow[0], y - elbow[1]
    t = np.clip((dx * axis[0] + dy * axis[1] + ELBOW_BLEND) / (2 * ELBOW_BLEND), 0, 1)
    angle = turn * t * t * (3 - 2 * t)
    data = np.array(sleeve).astype("float32")
    data[..., :3] *= data[..., 3:] / 255
    out = cv2.remap(data, (elbow[0] + np.cos(angle) * dx - np.sin(angle) * dy).astype("float32"),
                    (elbow[1] + np.sin(angle) * dx + np.cos(angle) * dy).astype("float32"), cv2.INTER_CUBIC)
    out[..., :3] /= np.maximum(out[..., 3:] / 255, 1e-3)
    palm = elbow + axis * np.hypot(*lower)
    return Image.fromarray(np.clip(np.round(out), 0, 255).astype("uint8")), dict(joints, palm=palm.tolist())


def keep(image: Image.Image, mask: np.ndarray) -> Image.Image:
    data = np.array(image)
    data[..., 3] = np.where(mask, data[..., 3], 0)
    return Image.fromarray(data)


def without_dark_patches(image: Image.Image, size: int) -> Image.Image:
    """去掉整塊的黑（鬍子與長褲留在邊上的殘跡）和散在旁邊的碎片；比 size 像素細的線條留著。"""
    data = np.array(image)
    dark = ((data[..., :3].max(axis=2) < 70) & (data[..., 3] > 0)).astype("uint8")
    patch = cv2.dilate(cv2.morphologyEx(dark, cv2.MORPH_OPEN, np.ones((size, size), "uint8")), np.ones((7, 7), "uint8"))
    data[..., 3] = np.where((patch > 0) & (data[..., :3].max(axis=2) < 110), 0, data[..., 3])
    _, labels, stats, _ = cv2.connectedComponentsWithStats((data[..., 3] > 0).astype("uint8"))
    data[..., 3] = np.where(labels == 1 + int(stats[1:, cv2.CC_STAT_AREA].argmax()), data[..., 3], 0)
    return Image.fromarray(data)


def with_neck(body: Image.Image) -> Image.Image:
    """換上重畫的脖子與領口；脖子一路畫到頭髮底下，抬頭低頭都露得出完整的後頸。"""
    out = body.copy()
    out.paste(Image.open(HERE / "neck.png").convert("RGBA"), NECK_WINDOW[:2])
    return keep(out, np.mgrid[0:body.height, 0:body.width][0] >= NECK_WINDOW[1])


def hang_edge(picture: np.ndarray) -> np.ndarray:
    """原圖的前緣是貼著靴子切出來的直線：換成垂下來的布邊，外面切掉、裡面補布色，再描一次邊。"""
    edge = bare_leg.curve(LAP_EDGE)
    keep = cv2.fillPoly(np.zeros((*picture.shape[:2],), "uint8"), [np.round(np.vstack([edge, [(400, edge[-1][1]), (400, edge[0][1])]]) * 16).astype("int32")], 255, cv2.LINE_AA, 4)
    top, bottom = round(edge[0][1]), round(edge[-1][1])
    rows = np.arange(top, bottom + 1)
    inside = np.interp(rows, edge[:, 1], edge[:, 0]).astype(int) - 12
    cloth = cv2.GaussianBlur(picture[rows, inside - 2, :3].astype("float32")[None], (0, 0), 9)[0]      # 沿著邊的布色，抹順才不會一格一格
    for y, x, colour in zip(rows, inside, cloth):
        blend = np.clip((np.arange(x - 6, picture.shape[1]) - (x - 6)) / 6, 0, 1)[:, None]
        picture[y, x - 6:, :3] = np.round(picture[y, x - 6:, :3] * (1 - blend) + colour * blend)
        picture[y, x:, 3] = keep[y, x:]
    sheet = bare_leg.Sheet(picture.shape[1::-1])
    sheet.line(edge, 4.2, LAP_LINE, taper=False), sheet.line(bare_leg.curve(LAP_FOLD), 1.5, LAP_CREASE)
    out = Image.fromarray(picture)
    out.alpha_composite(sheet.done())
    return np.array(out)


def seated_lap() -> tuple[Image.Image, list[float]]:
    """腰帶以下、垂在兩個膝蓋上的布和底下露出來的兩隻腳；切掉褲子、靴子和上身。"""
    picture = np.array(Image.open(HERE / "seated.png").convert("RGBA"))
    size = picture.shape[:2]

    def area(points: list[tuple[int, int]]) -> np.ndarray:
        return cv2.fillPoly(np.zeros(size, "uint8"), [np.array(points)], 255, cv2.LINE_AA)

    seam = cv2.GaussianBlur(area(LAP_SEAM), (0, 0), 1.0)[..., None] / 255.0
    cloth = np.median(picture[LAP_CLOTH[1]:LAP_CLOTH[3], LAP_CLOTH[0]:LAP_CLOTH[2], :3].reshape(-1, 3), axis=0)      # 平塗的布，補一個顏色就好
    picture[..., :3] = np.round(picture[..., :3] * (1 - seam) + cloth * seam)
    ink = cv2.polylines(np.zeros(size, "uint8"), [np.array([(271, 714), (269, 739), (276, 735), (292, 723)])], False, 255, 2, cv2.LINE_AA)[..., None] / 255.0
    picture[..., :3] = np.round(picture[..., :3] * (1 - ink) + np.array(LAP_LINE) * ink)
    far = cv2.GaussianBlur(area(LAP_FAR), (0, 0), 1.2)[..., None] / 255.0
    picture[..., :3] = np.round(picture[..., :3] * (1 - far * (1 - LAP_FAR_TINT)))
    picture[..., 3] = np.minimum(picture[..., 3], area(LAP))
    picture = hang_edge(picture)
    picture[picture[..., 3] < 24] = 0
    both = Image.open(HERE / "seated_feet.png").convert("RGBA")      # 露出來的兩隻腳是一整張，畫在布的後面
    both.alpha_composite(Image.fromarray(picture))
    picture = np.array(both)
    y, x = np.nonzero(picture[..., 3])
    left, top, right, bottom = x.min() - 2, y.min() - 2, x.max() + 3, y.max() + 3
    return Image.fromarray(picture[top:bottom, left:right]), [round(LAP_PIVOT[0] - float(left), 2), round(LAP_PIVOT[1] - float(top), 2)]


def calm_cut(name: str, cut: np.ndarray) -> None:
    """切口旁的法線照同一片布裡面的補過來；cut 是切口的位置（和零件同樣大小的遮罩）。"""
    path = OUT / "parts" / f"{name}_n.png"
    normal = np.array(Image.open(path).convert("RGBA"))
    solid = np.array(Image.open(OUT / "parts" / f"{name}.png").convert("RGBA"))[..., 3] > 0
    band = cv2.dilate(cut.astype("uint8"), np.ones((CUT_BAND * 2 + 1,) * 2, "uint8")) > 0
    filled = cv2.inpaint(normal[..., :3].copy(), (band | ~solid).astype("uint8"), 5, cv2.INPAINT_TELEA)
    normal[..., :3] = np.where((band & solid)[..., None], filled, normal[..., :3])
    Image.fromarray(normal).save(path)


def calm_normals() -> None:
    for name, last in (("arm_upper", True), ("arm_lower", False), ("coat_tail", False)):
        solid = np.array(Image.open(OUT / "parts" / f"{name}.png").convert("RGBA"))[..., 3] > 128
        rows = np.nonzero(solid.any(axis=1))[0]
        cut = np.zeros_like(solid)
        cut[rows[-1] if last else rows[0]] = True
        calm_cut(name, cut)
    lap, pivot = seated_lap()
    corner = np.array(LAP_PIVOT) - pivot
    calm_cut("coat_tail_slump", cv2.polylines(np.zeros(lap.size[::-1], "uint8"), [np.round(np.array(LAP_TOP) - corner).astype("int32")], False, 1, 1) > 0)


def robe_thigh(path: Path) -> Image.Image:
    """大腿在袍子裡面，走路時偶爾從下襬後面露出一點：照原本褲子的明暗換成布的顏色。"""
    data = np.array(Image.open(path).convert("RGBA")).astype(float)
    light = data[..., :3].mean(2) / np.percentile(data[..., :3].mean(2)[data[..., 3] > 200], 90)
    data[..., :3] = np.clip(light, 0.12, 1.1)[..., None] * (170, 136, 74)
    return Image.fromarray(np.clip(data, 0, 255).astype("uint8"))


def main() -> None:
    spec = json.loads((ROOT / "tools/comfyui/specs/old_k_side.json").read_text(encoding="utf8"))
    old = json.loads((ROOT / "art/characters/old_k/character.json").read_text(encoding="utf8"))
    k = spec["tex_px_per_wp"] / spec["illustration_px_per_wp"]
    refined = ROOT / "art_src/characters/old_k/07_refined"
    body = Image.open(HERE / "body.png").convert("RGBA")
    sleeve, sleeve_joints = straight_sleeve(stretch_cuff(Image.open(HERE / "sleeve.png").convert("RGBA")), spec["joints"])
    y = np.mgrid[0:body.height, 0:body.width][0]
    pelvis = np.array(Image.open(refined / "pelvis.png").convert("RGBA"))[..., 3] > 40
    layers = {
        "torso": keep(with_neck(body), y < 492),
        "pelvis": keep(body, pelvis | ((y >= 472) & (y < 610))),
        "coat_tail": keep(body, (y >= 590) & (y < HEM)),
        "arm_upper": keep(sleeve, y < ELBOW + OVERLAP),
        "arm_lower": keep(sleeve, y >= ELBOW - OVERLAP),
    }
    for name, size in (("torso", 6), ("coat_tail", 3)):
        layers[name] = without_dark_patches(layers[name], size)
    (OUT / "parts").mkdir(parents=True, exist_ok=True)
    textures = {name: dict(entry, file=SHARED + entry["file"]) for name, entry in old["textures"].items()}
    for name, image in layers.items():
        part = {key: value for key, value in spec["parts"][name].items() if key != "y"}
        joints = {joint: np.array(point, float) * k for joint, point in (sleeve_joints if name.startswith("arm") else spec["joints"]).items()}
        transform = part_transform(image, part, joints, k)
        _, width, height, pivot = transform
        Image.fromarray(render_part(image, transform, k)).save(OUT / "parts" / f"{name}.png")
        textures[name] = {"file": f"parts/{name}.png", "size": [width, height],
                          "pivot": [round(float(pivot[0]), 2), round(float(pivot[1]), 2)], "note": NOTE}
        print(name, width, height, textures[name]["pivot"])
    for name, image, pivot in (("leg_lower", bare_leg.shin(), bare_leg.KNEE), ("foot", bare_leg.foot(), bare_leg.ANKLE)):
        image.save(OUT / f"parts/{name}.png")
        textures[name] = {"file": f"parts/{name}.png", "size": list(image.size), "pivot": list(pivot), "note": "art_src/characters/old_k_robe/bare_leg.py"}
    robe_thigh(ROOT / "art/characters/old_k" / old["textures"]["leg_upper"]["file"]).save(OUT / "parts/leg_upper.png")
    textures["leg_upper"] = dict(old["textures"]["leg_upper"], file="parts/leg_upper.png", note="老 K 的大腿換成袍子的布色")
    textures["leg_upper"].pop("joint_edges", None)      # 量的是褲子的膝蓋；光著的小腿比較細，兩截對不起來
    lap, pivot = seated_lap()
    lap.save(OUT / "parts/coat_tail_slump.png")
    textures["coat_tail_slump"] = {"file": "parts/coat_tail_slump.png", "size": list(lap.size), "pivot": pivot, "note": "seated.png 的下襬"}
    # 掛在下襬骨頭上的零件會照站姿的規則再彎一次，所以整塊布換在近側大腿那一格（剛體，反正被布蓋住），原本的下襬換成空的。
    Image.new("RGBA", (4, 4)).save(OUT / "parts/none.png")
    textures["none"] = {"file": "parts/none.png", "size": [4, 4], "pivot": [2, 2], "note": "全透明：這個姿勢不畫原本的下襬"}
    pose_parts = {"slump": {"switch": LAP_SWITCH, "parts": [
        {"slot": "coat_tail", "texture": "none", "bone": "coat_1"},
        {"slot": "leg_front_upper", "texture": "coat_tail_slump", "bone": "leg_front_upper", "z": 4, "tint": 1.0, "offset": [0, 0], "rotation": LAP_ANGLE},
        *({"slot": slot, "texture": "none", "bone": slot, "rigid": True} for slot in ("leg_front_lower", "foot_front", "leg_back_lower", "foot_back"))]}}
    parts = []
    for entry in old["parts"]:
        entry = dict(entry)
        if entry["texture"] in layers:
            entry.pop("tint", None)
            if entry["name"].startswith("arm_back"):
                entry["tint"] = BACK_ARM_TINT
        if entry["bone"].startswith(("leg_", "foot_")):     # 原本的倍率是給很暗的褲子和靴子用的
            entry["tint"] = BACK_ARM_TINT if "_back" in entry["bone"] else 1.0
        if entry["name"] == "hand_front":
            entry["z"] = HAND_Z
        if entry["name"] == "arm_front_lower":
            entry["z"] = SLEEVE_Z
        parts.append(entry)
    parts.sort(key=lambda entry: entry["z"])
    skin = dict(old, id="old_k_robe", display_name="老K（乾衣）", textures=textures, parts=parts, pose_parts=pose_parts,
                description="老 K 洗完澡換上的乾衣（NE-570）。骨架、頭和手是老 K 原本的，袍子底下是光著的小腿和舊拖鞋（NE-530）；由 art_src/characters/old_k_robe/build.py 產生。")
    (OUT / "character.json").write_text(json.dumps(skin, ensure_ascii=False, indent=2) + "\n", encoding="utf8", newline="\n")


if __name__ == "__main__":
    calm_normals() if "--normals" in sys.argv else main()
