"""坐在地上時露出來的兩隻腳（NE-530）：小腿、腳踝、腳背、拖鞋畫成一張完整的腳，不再由三塊拼起來。

座標都是 seated.png 的像素（1 像素 = 0.05 世界像素），地面在 GROUND。
    python art_src/characters/old_k_robe/seated_feet.py guide <資料夾>   草圖與遮罩：靴子和褲管拿掉，換成光腳和拖鞋
    python art_src/characters/old_k_robe/seated_feet.py paint <資料夾> <種子>   照草圖重畫遮罩裡面
    python art_src/characters/old_k_robe/seated_feet.py cut <畫好的圖>        去背、膚色對齊他的臉和手，存成 seated_feet.png（build.py 用）
"""
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE.parents[2] / "tools/comfyui"), str(HERE)]
from bare_leg import DEEP, LEATHER, LEATHER_LIGHT, LEATHER_SHADE, SHADE, SKIN, SOLE, Sheet, curve  # noqa: E402

GROUND = 972
ROBE = [(60, 560), (440, 560), (511, 638), (529, 689), (541, 740), (541, 800), (534, 862), (532, 990), (60, 990)]   # 睡袍的前緣，腳從後面伸出來
WINDOW = (440, 640, 820, 1000)
UNDER = 10
FAR_HEEL = (940, 976, 536)
SHIN_SLOPE = 1.25                     # 小腿斜斜往下：往前 1 像素、往下 1.25
TO_FACE = (1.025, 1.085, 1.075)      # 畫出來的皮膚比他的臉和手偏橘
ANKLE_SKIN, ANKLE_SHADE = (215, 167, 122), (188, 140, 97)
PROMPT = ("Edit image 1 inside the masked area only. An old man sits on the floor in a pale yellow bathrobe; his two bare lower legs come out from under the hem. "
          "Finish the rough sketch exactly along its outline: the near leg is one continuous anatomical drawing - lean shin, calf narrowing to a bony ankle with the ankle bone and the tendon above the heel, "
          "rounded heel, the top of the foot sliding into an old worn brown leather slipper that covers the toes; the heel rests on the thin dark slipper sole and the sole lies flat on the floor. "
          "Behind it, darker, the top of the far foot in the same kind of slipper, partly hidden by the robe and the near leg. Tanned skin with hard-edged two-tone shading, "
          "clean dark brown ink outline of uneven thickness, same flat anime cel-shaded style as the robe and the face. No boots, no trousers, no socks, no extra feet, no lettering. Transparent background.")


def dim(colour, k=0.66):
    return tuple(round(c * k) for c in colour)


def slipper(s: Sheet, x: float, tint) -> None:
    """x 是腳跟後緣；鞋底平貼地面，鞋面蓋住腳趾。"""
    g = GROUND
    sole = curve([(x - 8, g - 20), (x - 9, g - 9), (x - 2, g - 1), (x + 80, g), (x + 152, g - 1), (x + 166, g - 9), (x + 163, g - 18), (x + 80, g - 17), (x - 8, g - 20)])
    s.fill(sole, tint(SOLE)), s.line(sole, 2.8, taper=False)
    upper = curve([(x + 80, g - 16), (x + 82, g - 38), (x + 90, g - 58), (x + 102, g - 65), (x + 124, g - 58), (x + 147, g - 44), (x + 161, g - 28), (x + 164, g - 16), (x + 120, g - 14), (x + 80, g - 16)])
    s.fill(upper, tint(LEATHER))
    s.fill(curve([(x + 76, g - 10), (x + 84, g - 34), (x + 120, g - 28), (x + 170, g - 22), (x + 170, g - 8)]), tint(LEATHER_SHADE), upper)
    s.fill(curve([(x + 106, g - 60), (x + 128, g - 51), (x + 147, g - 38), (x + 130, g - 43), (x + 108, g - 52)]), tint(LEATHER_LIGHT), upper, blur=1.5)
    s.line(upper, 3.2, taper=False)


def far_foot(s: Sheet) -> None:
    g, x = GROUND, 452
    skin = curve([(500, 850), (528, 872), (548, 900), (566, 918), (580, 945), (560, g - 14), (470, g - 14), (460, 900)])
    s.fill(skin, dim(SKIN)), s.fill(curve([(480, 880), (524, 912), (560, 940), (560, g), (470, g)]), dim(SHADE), skin), s.line(skin)
    slipper(s, x, dim)


def near_leg(s: Sheet) -> None:
    g, x = GROUND, 606
    front = [(486, 640), (541, 692), (592, 762), (631, 820), (660, 862), (676, 884), (700, 905), (726, 926)]
    under = [(700, g - 16), (640, g - 16), (612, g - 22), (604, g - 38), (608, g - 60), (616, g - 82), (606, g - 102), (578, g - 128), (534, 800), (486, 752), (450, 700)]
    skin = curve([*front, *under])
    s.fill(skin, SKIN)
    s.fill(curve([(440, 690), (500, 742), (556, 802), (604, 852), (632, 890), (640, 922), (664, 942), (720, 948), (720, g), (590, g), (590, 890), (520, 810), (440, 730)]), SHADE, skin)
    s.line(curve(front)), s.line(curve(under))
    s.line(curve([(638, 880), (650, 874), (660, 884), (655, 897), (643, 898)]), 2.2, DEEP)      # 踝骨
    s.line(curve([(590, 836), (612, 862), (626, 884)]), 2.0, DEEP)                              # 腳筋
    s.line(curve([(560, 742), (590, 784), (616, 822)]), 1.8, SHADE)                             # 脛骨
    slipper(s, x, lambda c: c)


def guide(out: Path) -> tuple[Path, Path]:
    seated = Image.open(HERE / "seated.png").convert("RGBA")
    robe = Image.new("L", seated.size)
    ImageDraw.Draw(robe).polygon(ROBE, fill=255)
    clean = np.array(seated)
    clean[640:, 440:][np.array(robe)[640:, 440:] == 0] = 0
    s = Sheet(seated.size)
    far_foot(s), near_leg(s)
    legs = s.done()
    legs.putalpha(Image.fromarray(np.where(np.array(robe) > 0, 0, np.array(legs)[..., 3]).astype("uint8")))
    picture = Image.fromarray(clean)
    picture.alpha_composite(legs)
    mask = legs.getchannel("A").point(lambda a: 255 if a > 8 else 0).filter(ImageFilter.MaxFilter(25))
    mask = Image.fromarray(np.where(np.array(robe) > 0, 0, np.array(mask)).astype("uint8"))
    out.mkdir(parents=True, exist_ok=True)
    picture.save(out / "guide.png"), mask.save(out / "mask.png")
    return out / "guide.png", out / "mask.png"


def ankle(size) -> Image.Image:
    """畫出來的踝骨太大、像一隻耳朵：抹平，換成一半大、細線的一小塊凸起。"""
    s = Sheet(size)
    s.fill(curve([(617, 879), (635, 875), (652, 879), (655, 897), (645, 917), (631, 923), (610, 918), (613, 902), (617, 879)]), ANKLE_SKIN, blur=0.4)
    s.fill(curve([(624, 895), (628, 901), (634, 901), (637, 896), (638, 902), (631, 906), (624, 902), (624, 895)]), ANKLE_SHADE, blur=0.6)
    s.line(curve([(624, 896), (628, 901), (633, 901), (636.5, 897), (637, 892)]), 1.2, DEEP)
    return s.done()


def cut(painted: Path) -> None:
    """只留兩隻腳；往睡袍底下多留 UNDER 像素，接縫藏在布後面。"""
    p = np.array(Image.open(painted).convert("RGBA")).astype("float32")
    x0, y0, x1, y1 = WINDOW
    alpha = np.zeros(p.shape[:2], "float32")
    alpha[y0:y1, x0:x1] = np.clip((p[y0:y1, x0:x1, 3] - 40) / 200, 0, 1)      # 背景有一層很淡的霧
    robe = np.zeros(alpha.shape, "uint8")
    cv2.fillPoly(robe, [np.array(ROBE, "int32")], 1)
    alpha[cv2.erode(robe, np.ones((3, 3), "uint8"), iterations=UNDER) > 0] = 0
    count, label, stats, _ = cv2.connectedComponentsWithStats((alpha > 0.1).astype("uint8"), connectivity=4)
    alpha[~np.isin(label, [i for i in range(1, count) if stats[i, 4] > 400])] = 0
    skin = np.clip((p[..., 0] - 118) / 30, 0, 1)[..., None]      # 皮膚比皮革亮
    rgb = p[..., :3] * (1 - skin) + np.clip(p[..., :3] * np.array(TO_FACE, "float32"), 0, 255) * skin
    out = np.dstack([rgb, alpha * 255])
    # 往布底下延伸的那一條要是皮膚，不是原圖的袍邊：順著小腿的方向從旁邊接過去
    hem = cv2.dilate(robe, np.ones((3, 3), "uint8"), iterations=4) > 0
    source = out.copy()
    for y, x in np.argwhere(hem[y0:FAR_HEEL[0], x0:x1]) + (y0, x0):
        away = next((k for k in range(1, 40) if not hem[min(round(y + k * SHIN_SLOPE), y1 - 1), x + k]), 0)
        out[y, x] = source[min(round(y + away * SHIN_SLOPE), y1 - 1), x + away] if 0 < away <= 2 * UNDER else 0
    top, bottom, edge = FAR_HEEL      # 後面那隻鞋跟從睡袍下緣底下露出來一點：往後接一段圓的，不要直直切斷
    for x in range(edge - 34, edge + 1):
        cut_in = round(9 * (1 - np.sqrt(max(0.0, 1 - max(0, edge - 25 - x) ** 2 / 81))))
        out[top + cut_in:bottom - cut_in // 2, x] = out[top + cut_in:bottom - cut_in // 2, edge + 4]
    done = Image.fromarray(np.round(out).astype("uint8"))
    done.alpha_composite(ankle(done.size))
    done.save(HERE / "seated_feet.png", optimize=True)


if __name__ == "__main__":
    if sys.argv[1] == "cut":
        cut(Path(sys.argv[2])), sys.exit()
    folder = Path(sys.argv[2])
    sketch, mask = guide(folder)
    if sys.argv[1] == "paint":
        import comfy_api
        seed = int(sys.argv[3])
        made = comfy_api.qwen(PROMPT, seed=seed, prefix=f"old_k_feet_{seed}", images=[str(sketch)], resolution=0, mask=str(mask))
        print(made)
