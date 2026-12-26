"""把專用的坐姿圖切件，對到站姿的骨頭上（NE-566）。坐姿不用站姿零件硬折：臀和大腿是一整塊，領口、手、鞋都是坐著畫的。

- seated_s25811.png 是坐姿定稿；no_arm_s25812.png 是同一張拿掉近側手臂，給手臂底下的毛衣和褲子。
- sit_bones.json 是她在遊戲裡坐著時每根骨頭的位置（tools/comfyui/rig_reference.tscn --pose=sit 的 bones）。
  每件照「坐著時要出現在哪裡」反推回站姿的方向，所以遊戲裡坐著重組起來就是原圖。改過關節或坐姿角度要重新輸出再跑一次。
- 整張只用一個倍率、不拉伸；對齊點是耳環到頸關節的距離，頭和眨眼沿用站姿的頭。

重跑：python art_src/characters/thorn_mother/02_seated/register.py [--preview 圖]，輸出 poses/sit/<零件>.png，再從 textures 重建。
"""
import argparse
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

HERE = Path(__file__).resolve().parent
WORK = HERE.parent
ROOT = WORK.parents[2]
sys.path.insert(0, str(ROOT / "tools/comfyui"))
from cut_layers import frame  # noqa: E402
sys.path.insert(0, str(WORK / "overrides"))
from build import dim_patch  # noqa: E402

SCALE = 0.84                    # 坐姿圖一像素是站姿圖幾像素：軀幹厚度與頭都對得上
NECK = (292, 249)               # 站姿的頸關節落在坐姿圖的哪裡（用耳環量）
FOOT_UP = 41                    # 畫的小腿比骨架長：鞋襪往褲管裡收這麼多，鞋底剛好踩在錨椅的踏板上
ELBOW, WRIST, KNEE = (284, 562), (455, 627), (590, 753)     # 腕切在骨架的手腕上：手那一件要含自己的轉軸

ARM = [(255, 291), (275, 295.5), (291, 304.5), (303, 318), (313, 331), (321, 344), (327, 358), (329.5, 385), (331.5, 402), (335, 420), (339, 445),
       (345, 467), (351, 479), (356, 491), (356.5, 500), (355.5, 507), (358, 511), (363, 512), (368.5, 519), (370.5, 531), (380, 535), (386.5, 542),
       (389.5, 555), (401, 563), (412, 569), (420, 573), (422, 579.5), (441, 589.5), (462, 599.5), (485, 609), (488, 614), (503, 619), (519, 626),
       (536, 630), (561, 636), (593, 641), (604, 651), (629, 660), (637, 669), (649, 682), (657, 697), (664, 710), (664, 715), (652, 719), (648, 722),
       (639, 721), (629, 714), (619, 706), (606, 694), (599, 687), (607, 697), (618, 708), (618, 713), (611, 717.5), (602, 715), (589, 704), (579, 697),
       (563, 688), (540, 684), (520, 680), (504, 675), (489, 668), (470, 661), (465, 663), (454, 661), (440, 657), (436, 654), (420, 649), (395, 644),
       (386, 644), (381, 647), (374, 646.5), (359, 640), (340, 634), (330, 632), (319, 630), (304, 617), (298, 613), (285, 612), (271, 606), (265, 595),
       (254, 586), (244, 571), (241, 560), (240, 547), (230, 534), (228, 522), (228, 505), (224, 490), (216, 465), (208, 438), (197, 428), (186, 413),
       (177, 394), (171, 372), (169, 360), (189, 350), (196, 343), (208, 326), (225, 303.5), (240, 293)]
# 毛衣：領口上緣一路到下襬外側的墨線；輪廓外面交給原圖的透明度
SWEATER = [(100, 260), (205, 236), (219, 205), (222, 203.5), (241, 204), (263, 214.5), (286, 228.5), (302, 243), (311, 253.5), (316, 256), (327, 268),
           (345, 275), (430, 300), (423.5, 640), (410, 642), (395, 643), (385, 646), (365, 657), (340, 669), (318, 681), (300, 688), (280, 696),
           (260, 702), (230, 707), (205, 714), (185, 717.5), (160, 720.5), (146, 721), (130, 716), (100, 680)]
NAPE = [(243, 194), (344, 194), (345, 212), (332, 234), (320, 264), (296, 264), (250, 226), (241, 208)]     # 頭轉動時領口裡露出來的脖子
UNDER_HEAD = [(256, 168), (304, 168), (314, 208), (254, 202)]     # 脖子往頭底下多長一截：坐著時頭和領口差半度，不會露出縫
TROUSERS = [(140, 716), *reversed(SWEATER[13:-3]), (440, 638), (560, 640), (700, 700), (690, 1000), (676, 1009), (668, 1015), (655, 1022), (640, 1026),
            (615, 1032), (600, 1035), (575, 1036.5), (552, 1034.5), (537, 1030), (528, 1025), (525, 1018), (525, 1003), (524, 980), (523, 950), (520, 925),
            (518.5, 902), (520, 880), (523, 862), (522.5, 849), (518, 838), (516, 819), (480, 830), (140, 830)]
FOOT = [(545, 1018), (616, 1018), (617, 1032), (619, 1037), (621, 1045), (618, 1058), (617, 1084), (618, 1092), (621, 1100), (624, 1109), (629, 1110),
        (637, 1116), (644, 1121), (656, 1123), (681, 1138), (690, 1144), (760, 1150), (760, 1210), (505, 1210), (505, 1160), (519, 1162), (527, 1157),
        (527, 1148), (531, 1142), (532, 1135), (536, 1125), (538, 1112), (540, 1100), (543, 1090), (543, 1068), (540, 1056), (538.5, 1045), (540, 1037),
        (543, 1032)]

PATCH_ROW = 1085                # 襪跟的補丁從這一列開始


def region(outline: list, size: tuple[int, int]) -> np.ndarray:
    big = Image.new("L", (size[0] * 4, size[1] * 4))
    ImageDraw.Draw(big).polygon([(x * 4, y * 4) for x, y in outline], fill=255)
    return np.array(big.resize(size, Image.BOX), np.float32) / 255


def disc(size: tuple[int, int], center: tuple, radius: float) -> np.ndarray:
    yy, xx = np.mgrid[0:size[1], 0:size[0]]
    return np.hypot(xx - center[0], yy - center[1]) <= radius


def before(size: tuple[int, int], joint: tuple, back: tuple, ahead: tuple) -> np.ndarray:
    """關節角平分線靠近 back 那一側。"""
    a, b, c = (np.array(p, float) for p in (back, joint, ahead))
    normal = (c - b) / np.linalg.norm(c - b) - (a - b) / np.linalg.norm(a - b)
    yy, xx = np.mgrid[0:size[1], 0:size[0]]
    return (xx - b[0]) * normal[0] + (yy - b[1]) * normal[1] <= 0


def layer(picture: np.ndarray, keep: np.ndarray, spread: np.ndarray | None = None) -> np.ndarray:
    """spread：往別件底下再長出去的範圍，顏色取最近的自己。"""
    out = picture.copy()
    out[..., 3] = picture[..., 3] * keep
    if spread is not None:
        cloth = ndimage.binary_erosion(out[..., 3] > 250, iterations=5) & (picture[..., :3].mean(axis=2) > 80)     # 不取墨線
        near = ndimage.distance_transform_edt(~cloth, return_distances=False, return_indices=True)
        grow = spread & (out[..., 3] < 250)
        out[grow, :3] = out[..., :3][near[0][grow], near[1][grow]]
        out[grow, 3] = 255
    return out


def pieces() -> dict[str, np.ndarray]:
    drawn, bare = (np.array(Image.open(HERE / name).convert("RGBA"), np.float32) for name in ("seated_s25811.png", "no_arm_s25812.png"))
    for picture in (drawn, bare):
        picture[..., 3][picture[..., 3] < 40] = 0
    size = (drawn.shape[1], drawn.shape[0])
    arm, sweater, trousers, foot = (region(outline, size) for outline in (ARM, SWEATER, TROUSERS, FOOT))
    shoulder, hip, ankle = (258, 345), (268, 728), (580, 1121)
    upper, fore = before(size, ELBOW, shoulder, WRIST), before(size, WRIST, ELBOW, (640, 700))
    thigh = before(size, KNEE, hip, ankle)
    torso = layer(bare, sweater)
    nape = layer(drawn, region(NAPE, size), region(UNDER_HEAD, size) > 0.5)
    cover = torso[..., 3:] / 255
    torso = np.dstack([torso[..., :3] * cover + nape[..., :3] * (1 - cover), torso[..., 3] + nape[..., 3] * (1 - cover[..., 0])])
    legs = layer(bare, trousers, (ndimage.distance_transform_edt(trousers < 0.5) < 14) & (sweater > 0.01) & (bare[..., 3] > 250)
                 & (np.mgrid[0:size[1], 0:size[0]][1] > 172))
    part = lambda picture, keep: np.dstack([picture[..., :3], picture[..., 3] * keep])  # noqa: E731
    limb = layer(drawn, arm)
    return {
        "torso": torso,
        "arm_upper": part(limb, upper | disc(size, ELBOW, 44)),
        "arm_lower": part(limb, (~upper & fore) | disc(size, ELBOW, 44) | disc(size, WRIST, 8)),
        "hand": part(limb, ~fore),
        "hand_far": part(limb, ~before(size, (424, 616), ELBOW, WRIST)),     # 遠側多帶一截手腕，蓋住和站姿袖子的接頭
        "pelvis": part(legs, np.mgrid[0:size[1], 0:size[0]][1] < 330),
        "leg_upper": part(legs, thigh | disc(size, KNEE, 82)),
        "leg_upper_far": part(legs, (thigh | disc(size, KNEE, 82)) & (np.mgrid[0:size[1], 0:size[0]][1] > 280)),     # 遠側大腿從髖關節開始，臀不疊第二層
        "leg_lower": part(legs, ~thigh | disc(size, KNEE, 82)),
        "foot": np.roll(dim_socks(layer(drawn, foot)), -FOOT_UP, axis=0),
    }


def dim_socks(foot: np.ndarray) -> np.ndarray:
    """襪跟的補丁和站姿一樣暗；褲腳與腳踝的膚色不動。"""
    out = foot.copy()
    out[PATCH_ROW:] = dim_patch(np.clip(foot, 0, 255).astype(np.uint8))[PATCH_ROW:]
    return out


def far_forearm() -> Image.Image:
    """遠側的手臂幾乎是直的，沿用站姿的袖子；腕帶畫在坐姿的手上，這裡的換成膚色並往內收，只當手腕底下的墊底。"""
    arm = np.array(Image.open(WORK / "07_refined/arm_lower.png").convert("RGBA"))
    rgb, low = arm[..., :3].astype(int), np.mgrid[0:arm.shape[0], 0:arm.shape[1]][0]
    band = (arm[..., 3] > 0) & (rgb.min(axis=2) > 150) & (rgb[..., 0] - rgb[..., 2] < 45)
    top = np.nonzero(band.sum(axis=1) > 12)[0][0] - 3
    inner = ndimage.binary_erosion(arm[..., 3] > 250, iterations=10)
    skin = np.median(rgb[top - 8:top][inner[top - 8:top]], axis=0)
    arm[(low >= top) & ~inner] = 0
    arm[(low >= top) & inner, :3] = skin
    return Image.fromarray(arm)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args()
    spec = json.loads((ROOT / "tools/comfyui/specs/thorn_mother_side.json").read_text(encoding="utf8"))
    joints = {name: np.array(at, float) for name, at in spec["joints"].items()}
    density = spec["illustration_px_per_wp"]
    posed = json.loads((HERE / "sit_bones.json").read_text(encoding="utf8"))
    unit = posed["zoom"] * posed["body_scale"]
    bones = {bone["name"]: np.array(bone["xform"]) / unit for bone in posed["bones"]}
    head = bones["head"][4:]
    base = Image.open(WORK / "base_rgba.png").size
    base = (base[0], base[1] + 80)     # 坐著時鞋子比站姿低一點，往下多留一截
    out = WORK / "poses/sit"
    out.mkdir(parents=True, exist_ok=True)
    whole = {}
    for name, picture in pieces().items():
        part = spec["parts"][name.removesuffix("_far")]
        use = next(use for use in part["uses"] if "back" not in use["name"])
        ex, ey = (np.array(axis, float) for axis in frame(part["mode"], joints[part["from"]], joints[part["to"]]))
        pivot = joints[part.get("pivot", part["from"])]
        bone = bones[use["bone"]]
        turn, origin = np.column_stack([bone[0:2], bone[2:4]]), bone[4:]
        # 站姿畫布上的一點 q → 骨頭座標 → 坐著時的位置 → 坐姿圖上的一點
        to_local = np.stack([ex, ey]) / density
        linear = turn @ to_local * density / SCALE
        shift = (origin - head) * density / SCALE + np.array(NECK) - linear @ pivot
        matrix = np.column_stack([linear, shift])
        alpha = picture[..., 3:] / 255
        premultiplied = np.dstack([picture[..., :3] * alpha, picture[..., 3]]).astype(np.float32)
        warped = cv2.warpAffine(premultiplied, matrix, base, flags=cv2.INTER_CUBIC | cv2.WARP_INVERSE_MAP)
        cover = np.clip(warped[..., 3:], 0, 255)
        colour = np.clip(warped[..., :3] / np.maximum(warped[..., 3:] / 255, 1e-3), 0, 255)     # 除以沒截過的覆蓋率，切邊才不會變亮
        result = np.dstack([colour, cover]).round().astype(np.uint8)
        result[result[..., 3] < 4] = 0
        edge = np.concatenate([result[0, :, 3], result[-1, :, 3], result[:, 0, 3], result[:, -1, 3]])
        if edge.max() > 20:
            raise SystemExit(f"[register] {name}: 轉回站姿方向後超出畫布")
        Image.fromarray(result).save(out / f"{name}.png", optimize=True)
        whole[name] = picture
        print(f"  poses/sit/{name}.png {Image.fromarray(result).getbbox()}")
    far_forearm().save(out / "arm_lower_far.png", optimize=True)
    if args.preview:
        preview(whole, args.preview)


def preview(whole: dict[str, np.ndarray], path: Path) -> None:
    """左：分開的零件；右：原位疊回去（和坐姿定稿比）。"""
    sheet = Image.new("RGBA", (832 * 2, 1216), (230, 60, 200, 255))
    for name in ("pelvis", "foot", "leg_lower", "leg_upper", "torso", "arm_upper", "arm_lower", "hand"):
        sheet.alpha_composite(Image.fromarray(np.clip(whole[name], 0, 255).astype(np.uint8)))
    apart = {"torso": (-60, -60), "arm_upper": (330, -150), "arm_lower": (240, -110), "hand": (150, -40), "pelvis": (-40, 90), "leg_upper": (60, 60), "leg_lower": (90, 110), "foot": (20, 0)}
    for name, (dx, dy) in apart.items():
        image = Image.fromarray(np.clip(whole[name], 0, 255).astype(np.uint8))
        sheet.alpha_composite(image.crop((max(0, -dx), max(0, -dy), 832, 1216)), (832 + max(0, dx), max(0, dy))) if dx <= 0 else \
            sheet.alpha_composite(image.crop((0, max(0, -dy), 832 - dx, 1216)), (832 + dx, max(0, dy)))
    sheet.convert("RGB").save(path)


if __name__ == "__main__":
    main()
