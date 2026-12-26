"""手描的遮罩：近側手臂與遠側小腿。袖子和身片是同一塊針織、兩條褲管同色，點選分割抓不到（袖子上端被當成身片）。
沿著立繪的墨線描，外側的線歸手臂；寫成 make_parts.py 認得的點選遮罩與鍵值，重跑時不會再叫分割模型。
重跑：python art_src/characters/thorn_mother/hand_masks.py（field_spec.py --force 改過規格之後也要再跑一次）。
"""
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / "tools/comfyui"))
from make_parts import near_leg_key  # noqa: E402

SPEC = HERE.parents[2] / "tools/comfyui/specs/thorn_mother_side.json"
MASKS = {   # 名稱 → (放大四倍描的時候左上角在哪裡, 描點)
    "arm": ((280, 230), [
        (240, 117), (300, 121), (370, 147), (430, 194), (480, 260), (512, 330), (524, 390), (516, 440), (520, 512), (514, 590), (494, 690), (502, 760),
        (520, 850), (484, 928), (519, 1012), (493, 1076), (521, 1140), (501, 1210), (515, 1250), (519, 1360), (492, 1387), (508, 1530), (524, 1530),
        (539, 1606), (533, 1613), (548, 1670), (593, 1760), (623, 1840), (621, 1890), (635, 1930), (615, 2025), (597, 2036), (578, 2088), (547, 2126),
        (518, 2114), (511, 2097), (480, 2109), (448, 2083), (443, 2064), (414, 2069), (388, 2038), (347, 2018), (336, 1945), (323, 1910), (327, 1800),
        (341, 1720), (336, 1658), (319, 1660), (301, 1595), (331, 1573), (311, 1490), (272, 1409), (230, 1424), (182, 1275), (121, 1206), (114, 1148),
        (70, 1124), (46, 1060), (44, 985), (58, 930), (77, 892), (60, 840), (84, 770), (76, 600), (96, 520), (88, 430), (86, 300), (106, 218), (160, 155)]),
    "leg_far": ((300, 600), [
        (622, 1050), (612, 1100), (577, 1200), (573, 1280), (569, 1360), (563, 1440), (562, 1590), (550, 1662), (550, 1745), (449, 1782), (457, 1840),
        (452, 1920), (442, 1968), (450, 1990), (470, 2040), (520, 2096), (575, 2106), (607, 2131), (652, 2161), (722, 2206), (792, 2251), (806, 2270),
        (870, 2272), (960, 2268), (1045, 2245), (1052, 2175), (1000, 2130), (880, 2080), (800, 2035), (750, 2008), (662, 1962), (660, 1900), (645, 1870),
        (650, 1780), (665, 1722), (650, 1706), (755, 1682), (755, 1560), (770, 1400), (795, 1240), (815, 1120), (835, 1050)]),
}


def main() -> None:
    groups = json.loads(SPEC.read_text(encoding="utf8"))["groups"]
    size = Image.open(HERE / "base_rgba.png").size
    (HERE / "sam").mkdir(exist_ok=True)
    for name, ((x0, y0), outline) in MASKS.items():
        big = Image.new("L", (size[0] * 4, size[1] * 4))
        ImageDraw.Draw(big).polygon([(x0 * 4 + x, y0 * 4 + y) for x, y in outline], fill=255)
        big.resize(size, Image.BOX).point(lambda value: 255 if value > 127 else 0).save(HERE / f"sam/points_{name}.png")
        key = near_leg_key({**groups[name]["points"], "threshold": 0.3}, HERE / "base_grey.png")
        (HERE / f"sam/points_{name}.json").write_text(json.dumps({"key": key}), encoding="utf8")
        print(f"sam/points_{name}.png")


if __name__ == "__main__":
    main()
