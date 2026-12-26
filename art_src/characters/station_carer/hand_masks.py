"""手描的遮罩：近側手臂、遠側小腿與鞋（NE-567）。袖子和身片同一塊布、兩條褲管同色又重疊，點選分割抓不到。
沿著立繪的墨線描，寫成 make_parts.py 認得的點選遮罩與鍵值；同時把身片上袖子原本的位置改成一塊平的布（底層圖還留著袖子的線）。
重跑：python art_src/characters/station_carer/hand_masks.py（field_spec.py --force 之後也要再跑）。
"""
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / "tools/comfyui"))
from make_parts import near_leg_key  # noqa: E402

SPEC = HERE.parents[2] / "tools/comfyui/specs/station_carer_side.json"
MASKS = {
    "arm": [(274, 412), (279, 369), (284, 331), (281, 300), (285, 288), (292, 269), (304, 256), (321, 238), (340, 230), (369, 229), (392, 242), (404, 268), (408, 300), (413, 327),
            (418, 362), (420, 400), (420, 423), (402, 429), (403, 442), (398, 453), (401, 465), (396, 479), (398, 504), (398, 546), (401, 579), (408, 613), (422, 646), (425, 681),
            (422, 705), (415, 704), (408, 716), (383, 718), (375, 712), (365, 714), (358, 704), (351, 705), (342, 698), (340, 658), (344, 625), (342, 610), (323, 558), (301, 500),
            (299, 485), (292, 480), (293, 474), (288, 467), (292, 456), (283, 448), (288, 423)],
    "leg_far": [(477, 760), (467, 815), (461, 845), (451, 873), (445, 905), (438, 935), (433, 980), (427, 1020), (437, 1048), (433, 1063), (426, 1075), (434, 1090), (431, 1103),
                (433, 1108), (445, 1118), (460, 1127), (476, 1129), (490, 1132), (500, 1135), (522, 1134), (541, 1125), (545, 1110), (540, 1096), (527, 1086), (500, 1082), (483, 1078),
                (470, 1068), (468, 1060), (473, 1052), (464, 1040), (473, 1020), (464, 997), (472, 940), (482, 895), (492, 850), (504, 780), (507, 760)],
}
PLAIN_SIDE = [[271, 420], [274, 340], [273, 290], [284, 262], [304, 244], [338, 222], [372, 221], [400, 236], [414, 262], [420, 300], [428, 400], [430, 430], [404, 446], [360, 452], [310, 446]]


def main() -> None:
    spec = json.loads(SPEC.read_text(encoding="utf8"))
    size = Image.open(HERE / "base_rgba.png").size
    for name, outline in MASKS.items():
        big = Image.new("L", (size[0] * 4, size[1] * 4))
        ImageDraw.Draw(big).polygon([(x * 4, y * 4) for x, y in outline], fill=255)
        big.resize(size, Image.BOX).point(lambda value: 255 if value > 127 else 0).filter(ImageFilter.MaxFilter(3)).save(HERE / f"sam/points_{name}.png")
        key = near_leg_key({**spec["groups"][name]["points"], "threshold": 0.3}, HERE / "base_grey.png")
        (HERE / f"sam/points_{name}.json").write_text(json.dumps({"key": key}), encoding="utf8")
        print(f"sam/points_{name}.png")
    spec["refine"]["inpaint"] = [{"part": "torso", "poly": PLAIN_SIDE, "flat": True}]
    spec["groups"]["body"]["rest_gap"] = 1   # 描得準，不留空隙；預設的 6 像素會讓手臂帶著一圈褲子的顏色
    SPEC.write_text(json.dumps(spec, ensure_ascii=False, indent=2) + "\n", encoding="utf8", newline="\n")


if __name__ == "__main__":
    main()
