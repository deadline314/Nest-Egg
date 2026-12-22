"""老 K 的乾衣（NE-570）：把睡袍的身體與袖子切成零件，頭、腿、靴子、手直接用老 K 原本的貼圖。

    D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/old_k_robe/build.py

輸入：body.png（老 K 去掉手臂的立繪改穿睡袍）、sleeve.png（只有袖子），都和 old_k 的立繪同一張畫布、同一組關節。
輸出：art/characters/old_k_robe/parts/*.png 與 character.json。法線另外用 paint_normals 產生；來源與提示詞在 source.json。
"""
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "tools/comfyui"))
from cut_layers import NOTE, part_transform, render_part  # noqa: E402

OUT = ROOT / "art/characters/old_k_robe"
SHARED = "../old_k/"            # 沒換的零件用老 K 原本的檔案
COLLAR = 133                    # 以上只剩頭髮的毛邊
CHIN, NECK_UNDERLAP = 200, 14
HEM = 896                       # 睡袍下襬
ELBOW, CUFF_STRETCH = 425, 1.17  # 袖口拉長一點，蓋住手腕的切口
OVERLAP = 12
BACK_ARM_TINT = 0.62            # 遠側手臂較暗
HAND_Z = 7                      # 手在袖口裡面：排在袖子（8）後面


def stretch_cuff(sleeve: Image.Image) -> Image.Image:
    low = sleeve.crop((0, ELBOW, sleeve.width, sleeve.height))
    tall = low.resize((low.width, round(low.height * CUFF_STRETCH)), Image.LANCZOS).crop((0, 0, low.width, low.height))
    out = sleeve.copy()
    out.paste(tall, (0, ELBOW))
    return out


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


def neck_under_head(torso: Image.Image, head: np.ndarray) -> Image.Image:
    """脖子往頭的底下多長一截（照相鄰的膚色補），低頭時頭和衣領之間不露縫。"""
    data = np.array(torso)
    solid = (data[..., 3] > 200).astype("uint8")
    rows = np.mgrid[0:data.shape[0], 0:data.shape[1]][0]
    grown = cv2.dilate(solid, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (NECK_UNDERLAP * 2 + 1,) * 2)) > 0
    fill = grown & (solid == 0) & cv2.dilate(head.astype("uint8"), np.ones((5, 5))).astype(bool) & (rows > COLLAR) & (rows < CHIN)
    data[..., :3] = np.where(fill[..., None], cv2.inpaint(data[..., :3].copy(), (solid == 0).astype("uint8") * 255, 3, cv2.INPAINT_TELEA), data[..., :3])
    data[fill, 3] = 255
    return Image.fromarray(data)


def main() -> None:
    spec = json.loads((ROOT / "tools/comfyui/specs/old_k_side.json").read_text(encoding="utf8"))
    old = json.loads((ROOT / "art/characters/old_k/character.json").read_text(encoding="utf8"))
    k = spec["tex_px_per_wp"] / spec["illustration_px_per_wp"]
    joints = {name: np.array(point, float) * k for name, point in spec["joints"].items()}
    refined = ROOT / "art_src/characters/old_k/07_refined"
    body = Image.open(HERE / "body.png").convert("RGBA")
    sleeve = stretch_cuff(Image.open(HERE / "sleeve.png").convert("RGBA"))
    y = np.mgrid[0:body.height, 0:body.width][0]
    head = np.array(Image.open(refined / "head.png").convert("RGBA"))[..., 3] > 40
    pelvis = np.array(Image.open(refined / "pelvis.png").convert("RGBA"))[..., 3] > 40
    layers = {
        "torso": neck_under_head(keep(body, (y >= COLLAR) & (y < 492) & ~head), head),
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
        transform = part_transform(image, part, joints, k)
        _, width, height, pivot = transform
        Image.fromarray(render_part(image, transform, k)).save(OUT / "parts" / f"{name}.png")
        textures[name] = {"file": f"parts/{name}.png", "size": [width, height],
                          "pivot": [round(float(pivot[0]), 2), round(float(pivot[1]), 2)], "note": NOTE}
        print(name, width, height, textures[name]["pivot"])
    parts = []
    for entry in old["parts"]:
        entry = dict(entry)
        if entry["texture"] in layers:
            entry.pop("tint", None)
            if entry["name"].startswith("arm_back"):
                entry["tint"] = BACK_ARM_TINT
        if entry["name"] == "hand_front":
            entry["z"] = HAND_Z
        parts.append(entry)
    parts.sort(key=lambda entry: entry["z"])
    skin = dict(old, id="old_k_robe", display_name="老K（乾衣）", textures=textures, parts=parts,
                description="老 K 洗完澡換上的乾衣（NE-570）。骨架、頭、腿、靴子和手都是老 K 原本的；由 art_src/characters/old_k_robe/build.py 產生。")
    (OUT / "character.json").write_text(json.dumps(skin, ensure_ascii=False, indent=2) + "\n", encoding="utf8", newline="\n")


if __name__ == "__main__":
    main()
