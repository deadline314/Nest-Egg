"""看門狗（四足機械犬）的零件與生物定義。CPU，不需要模型；輸入都先核對。

    D:/ComfyUI/.venv/Scripts/python.exe art_src/creatures/watchdog/parts/build_parts.py

輸入  ../design_21801/design_rgba.png          設計圖（四條腿都看得到的側面站姿）
      raw/watchdog_nolegs_s21871_0.png         同一張圖拿掉四條腿的底層（generate.py）
      sam/<名稱>.png                            SAM 3.1 遮罩：head、tail、gun_turret 用文字提示，front_leg、rear_leg 用點提示（SAM_POINTS）
輸出  art/creatures/watchdog/<零件>.png         原尺寸裁切，不縮放
      art/creatures/watchdog.json              PartCreature 的定義（零件、步態、各狀態）
做法  身體取底層圖，頭、尾、砲塔、腿取設計圖的原像素。腿依關節折線分段；每一段在自己的關節各多留一個圓盤，
      關節轉動時兩段互相蓋住。身體在頭、尾、砲塔的接點各留一小塊被蓋住的底，轉動時不露縫。
      遠側的兩條腿沿用近側的貼圖，壓暗、往前錯開，步態相位相反。
法線圖由 tools/art/paint_normals（--only=creatures）產生。改了關節或狀態就重跑這支腳本，再跑法線與匯入。
"""
import hashlib
import json
import math
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
OUT = ROOT / "art/creatures/watchdog"
DESIGN = HERE.parent / "design_21801" / "design_rgba.png"
NOLEGS = HERE / "raw" / "watchdog_nolegs_s21871_0.png"
INPUTS = {DESIGN: "94c7378b622ff62edbe79fc69f59a4691dc01e77dd49c62aada8e944e018a2f7", NOLEGS: "eedbca4126dc08349df6462c57762b7064734decb545c39012f9c38911fb283d"}
# 重新分割時用的點（設計圖像素）；遮罩已存在 sam/，平常不需要再跑模型。
SAM_POINTS = {"front_leg": {"pos": [[890, 470], [840, 690], [880, 850]], "neg": [[960, 690], [1040, 840], [700, 400], [1000, 300]]},
              "rear_leg": {"pos": [[490, 480], [370, 610], [280, 720], [290, 840]], "neg": [[420, 720], [450, 840], [650, 380], [370, 420]]}}
SCALE = 0.08          # 世界像素／貼圖像素：耳尖離地約 66，全長約 82
ORIGIN = (640, 880)   # 設計圖上對應敵人腳底中心的點（四隻腳掌之間、腳底的那一列）
ALPHA_FLOOR = 40
WHITE_KNEE = 150.0    # 亮度（RGB 最大值）超過這裡的部分減半
JOINT_DISC = 34       # 每段腿在關節多留的圓盤半徑（設計圖像素），比關節的圓軸大一點
BODY_PIVOT = (700, 400)
# 耳朵各一片（NE-606 第二段牠用聽的，耳朵要先轉）：基部壓在頭上，頭骨線以上的部分從頭上拿掉，轉開才不會露出兩隻。
EAR_POLY = [(1126, 112), (1125, 142), (1155, 143), (1167, 145), (1189, 118), (1186, 94), (1176, 50), (1156, 48), (1139, 88)]
FAR_EAR_POLY = [(1180, 92), (1184, 116), (1198, 120), (1213, 118), (1213, 66), (1200, 58)]
EAR_CUT = [(1090, 40), (1126, 113), (1160, 108), (1187, 110), (1213, 117), (1230, 40)]
EAR_PIVOT, FAR_EAR_PIVOT = (1153, 126), (1198, 112)
HEAD_PIVOT, TAIL_PIVOT, TURRET_PIVOT, MUZZLE = (1140, 228), (430, 353), (927, 205), (1048, 157)
FRONT = [("front_upper", (947, 402)), ("front_lower", (845, 571)), ("front_paw", (835, 797)), (None, (900, 880))]
REAR = [("rear_thigh", (494, 410)), ("rear_shank", (430, 579)), ("rear_meta", (319, 643)), ("rear_paw", (256, 790)), (None, (300, 880))]
FAR_SHIFT = {"front": (34, -4), "rear": (40, -4)}  # 遠側腿的根部比近側往前、往上一點
FAR_TINT = 0.55
# NE-486：頸、下顎、尾巴的兩段（設計圖像素）。頸是頭與肩甲之間那段深色的機械頸，根部接胸、頂端接頭；
# 下顎是嘴縫以下那片，鉸鏈在嘴角後面；尾巴在鰭與垂下的尾板之間的連接件分成兩段（尾板本身在動作層用網格彎）。
NECK_BASE = (1122, 318)
NECK_POLY = [(1110, 146), (1150, 182), (1200, 212), (1216, 250), (1244, 262), (1238, 286), (1198, 300), (1168, 336), (1136, 354), (1120, 336), (1112, 280), (1110, 190)]
JAW_PIVOT = (1246, 244)
JAW_POLY = [(1236, 240), (1262, 233), (1288, 242), (1312, 252), (1349, 249), (1357, 258), (1346, 269), (1300, 271), (1250, 266), (1233, 256)]
MOUTH_COLOR = (30, 32, 40)    # 下顎張開時露出的嘴裡（深色機械內腔）
TAIL_HINGE = (406, 382)
TAIL_FIN_POLY = [(355, 310), (460, 310), (460, 372), (424, 392), (398, 378), (355, 335)]


def load_mask(name: str, shape: tuple[int, int]) -> np.ndarray:
    return np.asarray(Image.open(HERE / "sam" / f"{name}.png").convert("L").resize((shape[1], shape[0]))) > 127


def grow(mask: np.ndarray, r: int) -> np.ndarray:
    return cv2.dilate(mask.astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))) > 0


def disc(shape: tuple[int, int], centre, radius: float) -> np.ndarray:
    yy, xx = np.mgrid[0:shape[0], 0:shape[1]]
    return np.hypot(xx - centre[0], yy - centre[1]) <= radius


def segment_distance(shape: tuple[int, int], a, b) -> np.ndarray:
    """每個像素到線段 a-b 的距離。"""
    yy, xx = np.mgrid[0:shape[0], 0:shape[1]]
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    t = np.clip(((xx - a[0]) * d[0] + (yy - a[1]) * d[1]) / max(float(d @ d), 1e-6), 0.0, 1.0)
    return np.hypot(xx - (a[0] + t * d[0]), yy - (a[1] + t * d[1]))


def save_part(name: str, rgba: np.ndarray, keep: np.ndarray, pivot) -> dict:
    """裁出零件、存檔，回傳貼圖上的支點。"""
    layer = rgba.copy()
    layer[:, :, 3][~keep] = 0
    ys, xs = np.nonzero(layer[:, :, 3] > 0)
    if len(ys) == 0:
        raise SystemExit(f"[watchdog] 零件 {name} 是空的：檢查遮罩與關節")
    x0, y0, x1, y1 = max(xs.min() - 2, 0), max(ys.min() - 2, 0), xs.max() + 3, ys.max() + 3
    Image.fromarray(layer[y0:y1, x0:x1]).save(OUT / f"{name}.png")
    return {"file": f"{name}.png", "pivot": [int(pivot[0] - x0), int(pivot[1] - y0)]}


def polygon(shape: tuple[int, int], points: list) -> np.ndarray:
    canvas = np.zeros(shape, np.uint8)
    cv2.fillPoly(canvas, [np.array(points, np.int32)], 1)
    return canvas > 0


def world(a, b) -> list:
    """設計圖上 a 相對 b 的位移，換成世界像素。"""
    return [round((a[0] - b[0]) * SCALE, 2), round((a[1] - b[1]) * SCALE, 2)]


def leg_parts(design: np.ndarray, mask: np.ndarray, chain: list) -> dict:
    """依關節折線把一條腿分段：像素歸給最近的那一段，再加上兩端關節的圓盤。"""
    shape = mask.shape
    joints = [point for _, point in chain]
    distance = np.stack([segment_distance(shape, joints[i], joints[i + 1]) for i in range(len(joints) - 1)])
    nearest = distance.argmin(0)
    out = {}
    for i, (name, joint) in enumerate(chain[:-1]):
        keep = mask & ((nearest == i) | disc(shape, joint, JOINT_DISC) | (disc(shape, joints[i + 1], JOINT_DISC) if i + 1 < len(chain) - 1 else False))
        out[name] = save_part(name, design, keep, joint)
    return out


def states() -> dict:
    """每個狀態的姿勢（角度是弧度，正的是順時針；腿往下垂，所以負的往前擺）。狀態名稱對應看門狗的行為狀態。
    NE-532 起有四足動作層（motion()）：plant 是腳要不要踩地（1＝用 IK 踩實，身體壓低、轉動時腿自己彎），
    stance 是腳相對站姿的前後位移；chest／hip 是脊椎的兩根虛擬骨頭（胸、臀），可以各自起伏與轉動。
    不再用身體的縮放（sx／sy）：會連腿一起拉長縮短。"""
    def ch(part, prop, base=0.0, amp=0.0, freq=1.0, phase=0.0):
        c = {"part": part, "prop": prop, "base": base, "amp": amp, "freq": freq}
        if phase:
            c["phase"] = phase
        return c
    def kc(part, prop, keys, amp=0.0, freq=1.0):
        c = {"part": part, "prop": prop, "base": 0.0, "amp": amp, "freq": freq, "keys": keys}
        return c
    breathe = [ch("chest", "y", 0.0, 0.35, 0.31), ch("hip", "y", 0.0, 0.15, 0.31, 0.9)]
    return {
        # 待機：胸口呼吸（約 3.2 秒一次）、臀晚半拍；頭慢慢看、尾巴慢搖；各週期互質不同步。
        "idle": {"root": {"bob_amp": 0.0, "bob_freq": 0.5}, "channels": breathe + [ch("head", "rot", 0.0, 0.035, 0.23), ch("neck", "rot", 0.0, 0.02, 0.19, 1.3), ch("tail", "rot", 0.0, 0.12, 0.71),
                                                                       ch("tail_tip", "rot", 0.0, 0.1, 0.71, -0.9), ch("turret", "rot", 0.0, 0.015, 0.17)]},
        # 睡著：趴下（胸臀放低到腿收起）、頭垂到前腳上、尾巴貼地；呼吸更慢。
        "dormant": {"root": {"bob_amp": 0.0, "bob_freq": 0.25}, "stance": {"front": [4.0, 0.0], "rear": [-2.0, 0.0]},
                    "channels": [ch("chest", "y", 15.0, 0.4, 0.2), ch("hip", "y", 14.0, 0.2, 0.2, 0.9), ch("chest", "rot", 0.06), ch("neck", "rot", 0.25), ch("head", "rot", 0.3, 0.01, 0.25),
                                 ch("jaw", "rot", 0.05), ch("tail", "rot", 0.55), ch("tail_tip", "rot", 0.3), ch("turret", "rot", 0.3)]},
        # 被叫醒（登場 1 秒）：頭抬起看人、站直、尾巴豎起快搖。
        "intro": {"root": {"bob_amp": 0.0, "bob_freq": 2.0}, "channels": [ch("chest", "y", -0.8), ch("head", "rot", -0.2, 0.05, 2.7), ch("tail", "rot", -0.25, 0.25, 3.7)]},
        # 點射預兆：重心往後坐、肩部打開、頭微低對準；開火時後坐。
        "burst_windup": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [2.0, 0.0], "rear": [0.0, 0.0]},
                         "channels": [ch("chest", "x", -1.5), ch("chest", "y", 0.8), ch("hip", "y", 1.5), ch("head", "rot", 0.12), ch("tail", "rot", -0.35, 0.04, 9.0)]},
        "burst": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [2.0, 0.0], "rear": [0.0, 0.0]},
                  "channels": [ch("chest", "x", -1.8, 0.6, 14.0), ch("chest", "y", 0.8), ch("hip", "y", 1.5), ch("head", "rot", 0.1), ch("tail", "rot", -0.35, 0.06, 12.0)]},
        # 撲咬／衝撞／跳壓的預兆：前低後高的反面——後腳蹲下蓄力、胸壓低、頭對準目標、尾巴繃直。
        "leap_windup": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [3.0, 0.0], "rear": [2.0, 0.0]},
                        "channels": [ch("chest", "y", 3.5), ch("hip", "y", 5.0), ch("chest", "rot", 0.06), ch("hip", "rot", -0.05), ch("head", "rot", 0.22),
                                     ch("tail", "rot", -0.5, 0.05, 10.0)]},
        # 奔跑（撲咬、衝撞的出招）：脊椎由奔跑步態伸縮，頭壓低向前、尾巴往後拉。
        "run": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "channels": [ch("chest", "y", 1.5), ch("chest", "rot", 0.04), ch("head", "rot", 0.18), ch("tail", "rot", 0.35)]},
        # 跳壓的空中：全身伸展、前腳往前伸、後腳往後蹬直（腳不踩地）。
        "leap": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "plant": 0.0,
                 "channels": [ch("chest", "rot", -0.14), ch("hip", "rot", 0.1), ch("head", "rot", 0.1), ch("tail", "rot", 0.5), ch("tail_tip", "rot", 0.25),
                              kc("neck", "x", [[0, 0], [0.12, 2.6], [0.45, 2.0]]), kc("neck", "rot", [[0, 0], [0.12, -0.12], [0.45, -0.06]]),
                              kc("jaw", "rot", [[0, 0], [0.1, 0.34], [0.4, 0.28]]),
                              ch("front_upper", "rot", -0.5), ch("far_front_upper", "rot", -0.58), ch("front_lower", "rot", 0.25), ch("far_front_lower", "rot", 0.25),
                              ch("rear_thigh", "rot", 0.45), ch("far_rear_thigh", "rot", 0.38), ch("rear_shank", "rot", -0.15), ch("far_rear_shank", "rot", -0.15),
                              ch("rear_meta", "rot", 0.35), ch("far_rear_meta", "rot", 0.35)]},
        # 吠叫／叫飛彈的預兆：吸氣——胸抬起、前腳撐直、頭往後收再往前推，尾巴繃起抖。
        "fan_windup": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [2.5, 0.0], "rear": [-1.0, 0.0]},
                       "channels": [ch("chest", "y", -1.6, 0.25, 7.0), ch("chest", "rot", -0.07), ch("hip", "y", 0.6), ch("head", "rot", -0.3, 0.04, 8.0),
                                    ch("neck", "x", -1.2), ch("jaw", "rot", 0.12), ch("tail", "rot", -0.6, 0.05, 10.0)]},
        # 階段轉換（砲塔炸掉）：被震得重心不穩，胸左右晃、頭甩。
        "phase_shift": {"root": {"bob_amp": 0.0, "bob_freq": 6.0}, "channels": [ch("chest", "x", 0.0, 0.8, 9.0), ch("chest", "y", 1.0, 0.4, 5.0), ch("hip", "y", 0.5, 0.3, 5.0, 0.5),
                                                                                ch("head", "rot", -0.1, 0.18, 5.3), ch("tail", "rot", 0.0, 0.45, 6.7)]},
        # 撞暈／被貨箱砸中：胸垂低、頭垂下慢慢晃、前腳往兩邊撐開才站得住、尾巴與砲塔垮著。
        "dazed": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [4.0, 0.0], "rear": [-2.0, 0.0]},
                  "channels": [ch("chest", "y", 4.5, 0.8, 0.9), ch("hip", "y", 2.0, 0.5, 0.9, 0.4), ch("chest", "x", 0.0, 0.9, 0.7), ch("chest", "rot", 0.08),
                               ch("head", "rot", 0.45, 0.12, 1.6), ch("jaw", "rot", 0.14, 0.04, 1.6), ch("tail", "rot", 0.5, 0.06, 1.1), ch("tail_tip", "rot", 0.25),
                               ch("turret", "rot", 0.3, 0.04, 1.3)]},
        # 扯斷鍊子前：前腳往前撐、後腳往後蹬、胸往前拉低、頭往前伸，全身細細發抖。
        "strain": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [7.0, 0.0], "rear": [-6.0, 0.0]},
                   "channels": [ch("chest", "x", 2.0, 0.4, 17.0), ch("chest", "y", 2.5), ch("hip", "y", 3.0), ch("chest", "rot", 0.05), ch("head", "rot", -0.12, 0.03, 9.0),
                                ch("tail", "rot", -0.35, 0.04, 11.0)]},
        # 頸圈被鍊子吊在橫梁邊（NE-606）：前半身懸空、前腳離地亂蹬，後腳撐著地發抖，頭被往上扯。
        "caught": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [9.0, -20.0], "rear": [5.0, 0.0]},
                   "channels": [kc("chest", "y", [[0, 0], [0.12, -20.0], [0.24, -15.0], [0.4, -17.0]], 0.8, 5.3), kc("chest", "x", [[0, 0], [0.2, -5.0]], 0.7, 3.7),
                                kc("chest", "rot", [[0, 0], [0.12, -0.5], [0.3, -0.42]], 0.03, 4.1), kc("hip", "y", [[0, 0], [0.2, 4.0]], 0.5, 6.1), ch("hip", "rot", -0.2),
                                kc("neck", "rot", [[0, 0], [0.1, -0.5], [0.3, -0.3]], 0.05, 3.1), kc("head", "rot", [[0, 0], [0.1, -0.5], [0.35, -0.2]], 0.16, 2.3),
                                ch("jaw", "rot", 0.24, 0.1, 3.3), ch("tail", "rot", 0.3, 0.25, 4.7), ch("front_paw", "rot", 0.4, 0.3, 4.3), ch("far_front_paw", "rot", 0.4, 0.3, 4.9)]},
        # 聽到哨子坐下（NE-606）：臀部著地、前腳打直、抬頭看人，尾巴慢慢掃。
        "sit": {"root": {"bob_amp": 0.0, "bob_freq": 0.4}, "stance": {"front": [-3.0, 0.0], "rear": [13.0, 0.0]},
                "channels": [kc("hip", "y", [[0, 0], [0.35, 21.0]], 0.2, 0.3), kc("hip", "x", [[0, 0], [0.35, 5.0]], 0.0, 1.0), kc("chest", "rot", [[0, 0], [0.35, -0.5]], 0.01, 0.3),
                             kc("chest", "y", [[0, 0], [0.35, 1.0]], 0.4, 0.3), kc("neck", "rot", [[0, 0], [0.4, 0.2]], 0.02, 0.3), kc("head", "rot", [[0, 0], [0.4, 0.24]], 0.03, 0.4),
                             ch("jaw", "rot", 0.12, 0.05, 2.1), ch("tail", "rot", 0.5, 0.3, 1.3)]},
        # 被鐵捲門壓在底下（NE-606）：胸臀貼地、四腳攤開，頭抬起來掙扎，尾巴拍地。
        "pinned": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [14.0, 0.0], "rear": [-12.0, 0.0]},
                   "channels": [kc("chest", "y", [[0, 0], [0.08, 19.0], [0.2, 16.0], [0.35, 18.0]], 1.1, 2.9), kc("hip", "y", [[0, 0], [0.1, 21.0]], 0.7, 2.3),
                                ch("chest", "x", 0.0, 0.8, 5.3), kc("neck", "rot", [[0, 0], [0.12, 0.35], [0.6, -0.1]], 0.12, 1.7), kc("head", "rot", [[0, 0], [0.1, 0.4], [0.6, -0.2]], 0.2, 2.1),
                                ch("jaw", "rot", 0.2, 0.12, 3.1), ch("tail", "rot", 0.5, 0.35, 3.7)]},
        # ── 一次性的動作（keys＝[[秒, 值], …]，關鍵之間緩入緩出）──
        # 被鍊子扯回：頸被往後拽（頭往上後甩）、胸往後頓、前腳往後打滑、臀下沉，之後甩頭站穩。
        "yanked": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [-4.0, 0.0], "rear": [0.0, 0.0]},
                   "channels": [kc("chest", "x", [[0, 0], [0.07, -4.0], [0.35, -2.0], [0.9, 0]]), kc("chest", "rot", [[0, 0], [0.07, -0.14], [0.4, -0.04], [1.0, 0]]),
                                kc("chest", "y", [[0, 0], [0.1, -1.5], [0.5, 1.0], [1.0, 0]]), kc("hip", "y", [[0, 0], [0.12, 2.5], [0.6, 1.0], [1.1, 0]]),
                                kc("head", "rot", [[0, 0], [0.06, -0.5], [0.3, -0.15], [0.6, 0.1], [1.0, 0]], 0.05, 6.0),
                                kc("tail", "rot", [[0, 0], [0.08, 0.5], [0.4, -0.3], [0.9, 0]])]},
        # 衝撞撞上：頭與胸被頂回、後半身還往前壓，反彈一下，之後頭垂下搖晃（撞暈）。
        "crash": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [4.0, 0.0], "rear": [-2.0, 0.0]},
                  "channels": [kc("chest", "x", [[0, 0], [0.05, -5.0], [0.25, 0.5], [0.5, -0.5], [0.8, 0]], 0.9, 0.7),
                               kc("chest", "y", [[0, 0], [0.08, 2.0], [0.3, 4.5]], 0.7, 0.9), kc("hip", "y", [[0, 0], [0.1, -1.0], [0.35, 2.0]], 0.4, 0.9),
                               kc("chest", "rot", [[0, 0], [0.06, -0.16], [0.3, 0.06], [0.5, 0.08]]),
                               kc("head", "rot", [[0, 0], [0.05, -0.55], [0.35, 0.35], [0.6, 0.45]], 0.12, 1.6), kc("jaw", "rot", [[0, 0], [0.05, 0.2], [0.4, 0.12]]),
                               kc("tail", "rot", [[0, 0], [0.06, -0.5], [0.4, 0.5]]), kc("turret", "rot", [[0, 0], [0.06, -0.2], [0.4, 0.3]])]},
        # 被貨箱砸中：前腳一軟胸貼地、後腳跪下（約 1.5 秒），再撐前腳、起後腳，最後抖身（整段 2.4 秒＝倒地的時間）。
        "knocked": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [3.0, 0.0], "rear": [-1.0, 0.0]},
                    "channels": [kc("chest", "y", [[0, 0], [0.12, 13.0], [1.5, 13.0], [1.9, 8.0], [2.25, 1.5], [2.4, 0]]),
                                 kc("hip", "y", [[0, 0], [0.18, 9.0], [1.7, 9.0], [2.1, 3.0], [2.4, 0]]),
                                 kc("chest", "rot", [[0, 0], [0.12, 0.1], [1.5, 0.1], [1.9, -0.05], [2.4, 0]]),
                                 kc("hip", "x", [[0, 0], [2.1, 0], [2.18, 1.2], [2.26, -1.2], [2.34, 0]]),
                                 kc("head", "rot", [[0, 0], [0.1, 0.65], [1.4, 0.55], [1.85, 0.0], [2.1, -0.15], [2.4, 0]]),
                                 kc("tail", "rot", [[0, 0], [0.1, 0.6], [1.8, 0.6], [2.2, -0.3], [2.4, 0]]), kc("turret", "rot", [[0, 0], [0.12, 0.35], [1.8, 0.3], [2.3, 0]])]},
        # 貨箱砸在後半身：後腿先折下去、頭往上一甩，胸跟著往下沉；趴住約 0.6 秒，後腿一頓一頓把身體撐起來，甩一下頭（整段 2.4 秒）。
        "knocked_rear": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [6.0, 0.0], "rear": [7.0, 0.0]},
                         "channels": [kc("hip", "y", [[0, 0], [0.12, 26.0], [0.2, 23.0], [0.28, 26.0], [0.88, 26.0], [1.2, 13.0], [1.36, 16.0], [1.8, 2.0], [2.05, 0]]),
                                      kc("chest", "y", [[0, 0], [0.1, 1.0], [0.34, 14.0], [0.88, 14.0], [1.25, 6.0], [1.8, 0.5], [2.05, 0]]),
                                      kc("chest", "rot", [[0, 0], [0.12, -0.3], [0.34, -0.1], [0.88, -0.1], [1.25, -0.2], [1.8, 0]]),
                                      kc("head", "rot", [[0, 0], [0.09, -0.5], [0.3, 0.45], [0.86, 0.4], [1.5, -0.1], [1.8, 0.0], [1.88, -0.14], [1.97, 0.14], [2.06, -0.08], [2.2, 0]]),
                                      kc("jaw", "rot", [[0, 0], [0.08, 0.34], [0.35, 0.1], [0.9, 0.0]]),
                                      kc("tail", "rot", [[0, 0], [0.1, -0.7], [0.3, 0.5], [0.9, 0.5], [1.7, 0]]), kc("turret", "rot", [[0, 0], [0.1, -0.3], [0.28, 0.3], [0.9, 0.25], [1.7, 0]])]},
        # 換階段倒在地上掙扎：撐起來一半又摔回去，再慢慢站起來（5.2 秒）。
        "struggle": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [4.0, 0.0], "rear": [-1.0, 0.0]},
                    "channels": [kc("chest", "y", [[0, 0], [0.3, 16.0], [1.9, 15.0], [2.5, 5.0], [2.8, 3.5], [3.0, 17.0], [3.15, 15.0], [4.1, 15.0], [4.7, 4.0], [5.2, 0]]),
                                      kc("hip", "y", [[0, 0], [0.45, 15.0], [2.0, 14.0], [2.6, 6.0], [2.85, 7.0], [3.1, 15.5], [4.2, 14.0], [4.9, 3.0], [5.2, 0]]),
                                      kc("chest", "rot", [[0, 0], [0.3, 0.1], [1.9, 0.1], [2.5, -0.04], [2.85, 0.02], [3.0, 0.15], [4.1, 0.1], [4.8, -0.04], [5.2, 0]]),
                                      kc("chest", "x", [[0, 0], [2.45, 0], [2.52, 0.8], [2.6, -0.8], [2.68, 0.8], [2.76, -0.8], [2.84, 0], [3.0, 2.0], [4.2, 0]]),
                                      kc("head", "rot", [[0, 0], [0.3, 0.55], [0.9, 0.45], [1.4, -0.1], [1.9, -0.05], [2.5, -0.2], [3.0, 0.6], [3.3, 0.4], [3.42, -0.1], [3.56, 0.45], [3.7, -0.05], [3.84, 0.3], [4.1, 0.1], [4.7, -0.15], [5.2, 0]]),
                                      kc("tail", "rot", [[0, 0], [0.3, 0.6], [2.0, 0.5], [2.6, 0.1], [3.0, 0.65], [4.2, 0.5], [5.0, -0.2], [5.2, 0]]),
                                      kc("turret", "rot", [[0, 0], [0.3, 0.35], [2.0, 0.3], [2.6, 0.1], [3.0, 0.4], [4.2, 0.3], [5.0, 0]])]},
        # 跳壓落地：前腳先著地、胸往下沉吸收，兩格後回彈，之後站著喘（硬直）。
        "landing": {"root": {"bob_amp": 0.0, "bob_freq": 1.0},
                    "channels": [kc("chest", "y", [[0, 0], [0.06, 5.0], [0.25, 1.0], [0.4, 0.5]]), kc("hip", "y", [[0, 0], [0.08, 4.0], [0.3, 0.5]]),
                                 kc("head", "rot", [[0, 0], [0.06, 0.2], [0.3, 0.05]]), kc("tail", "rot", [[0, 0], [0.06, 0.4], [0.35, 0.0]], 0.08, 2.0),
                                 kc("neck", "x", [[0, 2.0], [0.08, -1.0], [0.3, 0]]), kc("jaw", "rot", [[0, 0.28], [0.05, 0.0]])]},
        # 吠叫出聲：頭往前推、胸往前送，再收回。
        "bark": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [2.0, 0.0], "rear": [-1.0, 0.0]},
                 "channels": [kc("head", "rot", [[0, -0.3], [0.06, 0.18], [0.35, 0.05]]), kc("chest", "x", [[0, -1.0], [0.06, 2.5], [0.4, 0.5]]),
                              kc("jaw", "rot", [[0, 0.1], [0.05, 0.38], [0.2, 0.36], [0.4, 0.04]]), kc("neck", "x", [[0, -1.0], [0.06, 1.8], [0.4, 0.3]]),
                              kc("chest", "y", [[0, -1.6], [0.08, 0.5], [0.4, 0.0]]), kc("tail", "rot", [[0, -0.6], [0.1, 0.1], [0.4, 0.0]])]},
        # 低頭咬地上的東西（NE-650）：胸壓低、脖子往下伸，嘴碰到地才合上，咬緊停一下再叼起來。
        "snap": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [6.0, 0.0], "rear": [-3.0, 0.0]},
                 "channels": [kc("chest", "y", [[0, 1.5], [0.16, 16.0], [0.34, 15.0], [0.8, 0.0]]), kc("chest", "rot", [[0, 0.04], [0.16, 0.3], [0.34, 0.27], [0.8, 0.0]]),
                              kc("hip", "y", [[0, 0], [0.16, 3.0], [0.4, 3.0], [0.8, 0.0]]), kc("neck", "rot", [[0, 0], [0.16, 0.6], [0.34, 0.55], [0.75, -0.1], [1.0, 0.0]]),
                              kc("head", "rot", [[0, 0.18], [0.16, 0.3], [0.34, 0.22], [0.7, -0.1], [1.0, 0.0]]), kc("jaw", "rot", [[0, 0.1], [0.1, 0.45], [0.21, 0.42], [0.26, 0.06], [0.8, 0.08], [0.95, 0.3], [1.2, 0.04]]),
                              kc("tail", "rot", [[0, 0.35], [0.16, -0.5], [0.8, 0.0]])]},
        # 飛彈發射後坐：整隻往後坐一下再回正。
        "missile_recoil": {"root": {"bob_amp": 0.0, "bob_freq": 1.0},
                           "channels": [kc("chest", "x", [[0, -2.5], [0.18, 0]]), kc("chest", "y", [[0, 1.5], [0.3, 0]]), kc("hip", "y", [[0, 1.0], [0.3, 0]]),
                                        kc("head", "rot", [[0, -0.15], [0.3, 0]])]},
        # 死亡：前腳一軟、胸先砸到地上彈一下，臀跟著塌，頭最後垂到地面。倒下的機體會留在原地（NE-595），所以要真的趴平。
        "dying": {"root": {"bob_amp": 0.0, "bob_freq": 1.0}, "stance": {"front": [24.0, 0.0], "rear": [-20.0, 0.0]},
                  "channels": [kc("chest", "y", [[0, 0], [0.12, 5.0], [0.38, 22.5], [0.46, 20.5], [0.56, 22.5]]), kc("hip", "y", [[0, 0], [0.25, 4.0], [0.6, 27.0], [0.68, 25.5], [0.78, 27.0]]),
                               kc("chest", "rot", [[0, 0], [0.25, 0.12], [0.6, 0.18]]), kc("neck", "rot", [[0, 0], [0.12, -0.15], [0.45, 0.4], [0.75, 1.2]]),
                               kc("head", "rot", [[0, 0], [0.15, -0.3], [0.5, 0.1], [0.75, -0.1]]), kc("jaw", "rot", [[0, 0], [0.2, 0.0], [0.6, 0.18]]),
                               kc("tail", "rot", [[0, 0], [0.3, -0.2], [0.7, 0.75]]), kc("turret", "rot", [[0, 0], [0.5, 0.4]])]},
    }


def motion() -> dict:
    """四足動作層（NE-532，design/12-cast-redraw/WATCHDOG_MOTION.md 第 4 節）。座標是世界像素；胸、臀是身體零件裡的位置。"""
    return {
        "turn_time": 0.12,
        "spine": {"part": "body", "chest": [19.8, 0.2], "hip": [-16.5, 0.8], "cols": 12, "rows": 6,
                  "chest_parts": ["front_upper", "far_front_upper", "neck", "turret"], "hip_parts": ["rear_thigh", "far_rear_thigh", "tail"]},
        # 尾板（一整片）從中段彎：彈簧跟著軀幹加速度甩，停下衰減。
        # 頸抵銷胸的步態起伏（頭比肩穩）；轉身時頭用兩倍速先翻過去。
        "steady": {"part": "neck", "ratio": 0.6},
        "turn_lead": {"part": "head", "speed": 2.0},
        "bends": [{"part": "tail_tip", "tip": [-3.6, 6.8], "from": 0.35, "freq": 3.0, "damp": 0.3, "gain": 0.002, "limit": 0.45, "kick": 4.0}],
        "legs": [
            {"upper": "front_upper", "lower": "front_lower", "foot": "front_paw"},
            {"upper": "far_front_upper", "lower": "far_front_lower", "foot": "far_front_paw"},
            {"upper": "rear_thigh", "lower": "rear_shank", "mid": "rear_meta", "foot": "rear_paw"},
            {"upper": "far_rear_thigh", "lower": "far_rear_shank", "mid": "far_rear_meta", "foot": "far_rear_paw"},
        ],
        # 肩高 H＝38：走（側對步序）0～110、小跑（對角）110～280、奔跑（後腳一對先、前腳一對後，有騰空）280 以上。
        "gaits": [
            # phases 是「比基準相位早多少」：落地順序跟數字相反（越大越早落地）。center 把落點中心移到肩與髖下方，crouch 壓低身體讓腿跨得開。
            {"name": "walk", "until": 110, "stride": 30, "duty": 0.65, "lift": 3.5, "bob": 0.7, "flex": 0.0, "crouch": 1.0, "center": {"front": 7.0, "rear": 9.0},
             "phases": {"rear_paw": 0.0, "front_paw": 0.75, "far_rear_paw": 0.5, "far_front_paw": 0.25}},
            {"name": "trot", "until": 280, "stride": 60, "duty": 0.45, "lift": 6.0, "bob": 1.1, "flex": 0.04, "crouch": 3.0, "center": {"front": 7.0, "rear": 9.0},
             "phases": {"front_paw": 0.0, "far_rear_paw": 0.0, "far_front_paw": 0.5, "rear_paw": 0.5}},
            {"name": "gallop", "until": 100000, "stride": 100, "duty": 0.3, "lift": 9.0, "bob": 1.5, "flex": 0.24, "crouch": 5.0, "center": {"front": 7.0, "rear": 9.0},
             "phases": {"rear_paw": 0.0, "far_rear_paw": 0.9, "front_paw": 0.5, "far_front_paw": 0.4}},
        ],
        "springs": [
            {"part": "tail", "freq": 4.0, "damp": 0.35, "gain": 0.0015, "limit": 0.5, "kick": 4.0},
            {"part": "turret", "freq": 7.0, "damp": 0.5, "gain": 0.0006, "limit": 0.2, "kick": 2.0},
            {"part": "head", "freq": 5.0, "damp": 0.55, "gain": 0.0003, "limit": 0.25, "kick": 3.0},
            {"part": "tail_tip", "freq": 3.5, "damp": 0.3, "gain": 0.0015, "limit": 0.45, "kick": 4.0},
        ],
    }


def main() -> None:
    for path, want in INPUTS.items():
        got = hashlib.sha256(path.read_bytes()).hexdigest()
        if got != want:
            raise SystemExit(f"[watchdog] {path.name} 的雜湊 {got[:12]} 不是登記的那張（{want[:12]}），停止")
    design = np.asarray(Image.open(DESIGN).convert("RGBA")).copy()
    shape = design.shape[:2]
    hull = np.asarray(Image.open(NOLEGS).convert("RGBA").resize((shape[1], shape[0]), Image.LANCZOS)).copy()
    for picture in (design, hull):
        picture[:, :, 3][picture[:, :, 3] < ALPHA_FLOOR] = 0
        # 米白色的裝甲在場景燈下會整片變成純白、看不到分片線：把亮部壓一半（150 以上的亮度減半，最亮約 200）
        rgb = picture[:, :, :3].astype(np.float32)
        peak = rgb.max(2, keepdims=True)
        picture[:, :, :3] = (rgb * np.where(peak > WHITE_KNEE, (WHITE_KNEE + (peak - WHITE_KNEE) * 0.5) / np.maximum(peak, 1.0), 1.0)).round().astype(np.uint8)
    solid = design[:, :, 3] > 0
    head, tail, turret = (grow(load_mask(name, shape), 2) & solid for name in ("head", "tail", "gun_turret"))
    neck = polygon(shape, NECK_POLY) & solid & ~head & ~turret
    # 頸與頭之間只剩幾像素寬的碎片拿掉（頭一轉就會露出來）
    neck = cv2.morphologyEx(neck.astype(np.uint8), cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))) > 0
    jaw = polygon(shape, JAW_POLY) & head
    fin = tail & polygon(shape, TAIL_FIN_POLY)
    paddle = tail & ~fin
    legs = {name: ndimage.binary_fill_holes(grow(load_mask(name, shape), 2)) & solid for name in ("front_leg", "rear_leg")}
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("*.png"):
        old.unlink()
    textures = {}
    # 身體：底層圖去掉頭、尾、砲塔，但在各自的接點留一小塊被蓋住的底
    keep = hull[:, :, 3] > 0
    keep &= ~((grow(head, 1) | neck) & ~disc(shape, NECK_BASE, 26)) & ~(grow(tail, 3) & ~disc(shape, TAIL_PIVOT, 22)) & ~(grow(turret, 3) & ~disc(shape, TURRET_PIVOT, 16))
    labels, count = ndimage.label(keep)
    if count > 1:  # 底層圖偶爾留下的游離小塊
        keep = labels == (1 + int(np.argmax(ndimage.sum(keep, labels, range(1, count + 1)))))
    textures["body"] = save_part("body", hull, keep, BODY_PIVOT)
    textures["neck"] = save_part("neck", design, (grow(neck, 4) & solid & ~head & ~turret) | (disc(shape, NECK_BASE, 26) & solid & ~head), NECK_BASE)
    # 頭：嘴縫以下（下顎）換成深色的嘴裡，下顎張開時才看得到；下顎自己一片，鉸鏈多留一小塊圓蓋。
    mouth = design.copy()
    inner = jaw & ~grow(~jaw, 2)
    mouth[:, :, :3][inner] = MOUTH_COLOR
    textures["head"] = save_part("head", mouth, head & ~polygon(shape, EAR_CUT), HEAD_PIVOT)
    textures["ear"] = save_part("ear", design, polygon(shape, EAR_POLY) & head, EAR_PIVOT)
    textures["far_ear"] = save_part("far_ear", design, polygon(shape, FAR_EAR_POLY) & head & ~polygon(shape, EAR_POLY), FAR_EAR_PIVOT)
    textures["jaw"] = save_part("jaw", design, jaw | (disc(shape, JAW_PIVOT, 10) & head), JAW_PIVOT)
    textures["tail"] = save_part("tail", design, fin | (disc(shape, TAIL_HINGE, 14) & tail), TAIL_PIVOT)
    textures["tail_tip"] = save_part("tail_tip", design, paddle | (disc(shape, TAIL_HINGE, 14) & tail), TAIL_HINGE)
    textures["turret"] = save_part("turret", design, turret, TURRET_PIVOT)
    textures.update(leg_parts(design, legs["front_leg"], FRONT))
    textures.update(leg_parts(design, legs["rear_leg"], REAR))

    parts = [{"name": "body", **textures["body"], "pos": world(BODY_PIVOT, ORIGIN), "z": 0}]

    def add_leg(prefix: str, chain: list, shift, z: int, tint: float | None) -> None:
        parent, parent_joint = "body", BODY_PIVOT
        for i, (name, joint) in enumerate(chain[:-1]):
            at = (joint[0] + shift[0], joint[1] + shift[1]) if i == 0 else joint
            entry = {"name": prefix + name, **textures[name], "pos": world(at, parent_joint), "parent": parent, "z": z if i == 0 else (-1 if i < len(chain) - 2 else 0)}
            if tint is not None:
                entry["tint"] = tint
            parts.append(entry)
            parent, parent_joint = prefix + name, joint

    add_leg("far_", FRONT, FAR_SHIFT["front"], -3, FAR_TINT)
    add_leg("far_", REAR, FAR_SHIFT["rear"], -3, FAR_TINT)
    parts.append({"name": "tail", **textures["tail"], "pos": world(TAIL_PIVOT, BODY_PIVOT), "parent": "body", "z": -1})
    parts.append({"name": "tail_tip", **textures["tail_tip"], "pos": world(TAIL_HINGE, TAIL_PIVOT), "parent": "tail", "z": 0})
    parts.append({"name": "turret", **textures["turret"], "pos": world(TURRET_PIVOT, BODY_PIVOT), "parent": "body", "z": 1, "aim": 1.0,
                  "recoil": [-1.2, 0.0], "muzzle": world(MUZZLE, TURRET_PIVOT)})
    parts.append({"name": "neck", **textures["neck"], "pos": world(NECK_BASE, BODY_PIVOT), "parent": "body", "z": 2})
    head_at = textures["head"]["pivot"]
    parts.append({"name": "head", **textures["head"], "eye": [head_at[0] + 120, head_at[1] - 57], "pos": world(HEAD_PIVOT, NECK_BASE), "parent": "neck", "z": 0})
    parts.append({"name": "far_ear", **textures["far_ear"], "pos": world(FAR_EAR_PIVOT, HEAD_PIVOT), "parent": "head", "z": -1})
    parts.append({"name": "ear", **textures["ear"], "pos": world(EAR_PIVOT, HEAD_PIVOT), "parent": "head", "z": 1})
    parts.append({"name": "jaw", **textures["jaw"], "pos": world(JAW_PIVOT, HEAD_PIVOT), "parent": "head", "z": 1})
    add_leg("", FRONT, (0, 0), 3, None)
    add_leg("", REAR, (0, 0), 3, None)
    definition = {
        "description": "看門狗（PartCreature，NE-218）：四足機械犬，背上一座小砲塔。小跑時對角的腿同步，砲塔跟著瞄準方向轉；睡著時低頭垂尾，"
                       "連射前後坐、撲擊前壓低再伸展、扇形彈幕前仰頭。零件與這份檔案由 art_src/creatures/watchdog/parts/build_parts.py 產生，不要手改。",
        "dir": "res://art/creatures/watchdog/", "texture_scale": SCALE, "hit_flash_brightness": 1.12,
        # 米白裝甲：單盞光上限壓到和主角一樣（敵人預設是主角的 1.6 倍，深色裝甲才適用），玩家身上的光、受傷閃光、預兆光疊起來才不會整片洗白（NE-484）
        "light_cap_scale": 0.625, "parts": parts,
        "gait": {"stride": 44, "full_speed": 60, "hop": 0.9, "legs": [
            {"part": "front_upper", "phase": 0.0, "swing": 0.3, "lift": 1.0}, {"part": "front_lower", "phase": 0.6, "swing": 0.2, "lift": 0.0},
            {"part": "far_front_upper", "phase": math.pi, "swing": 0.3, "lift": 1.0}, {"part": "far_front_lower", "phase": math.pi + 0.6, "swing": 0.2, "lift": 0.0},
            {"part": "rear_thigh", "phase": math.pi, "swing": 0.26, "lift": 1.0}, {"part": "rear_shank", "phase": math.pi + 0.6, "swing": 0.16, "lift": 0.0},
            {"part": "far_rear_thigh", "phase": 0.0, "swing": 0.26, "lift": 1.0}, {"part": "far_rear_shank", "phase": 0.6, "swing": 0.16, "lift": 0.0}]},
        "states": states(),
        "motion": motion(),
    }
    (ROOT / "art/creatures/watchdog.json").write_text(json.dumps(definition, ensure_ascii=False, indent=1) + "\n", encoding="utf8", newline="\n")
    print(f"watchdog: {len(textures)} 張貼圖、{len(parts)} 個零件；耳尖離地 {round((ORIGIN[1] - np.nonzero(solid)[0].min()) * SCALE, 1)} 世界像素")


def update_states() -> None:
    """只換掉 art/creatures/watchdog.json 的 states（零件貼圖不重建）：調姿勢時用 --states-only。"""
    path = ROOT / "art/creatures/watchdog.json"
    definition = json.loads(path.read_text(encoding="utf8"))
    definition["states"] = states()
    definition["motion"] = motion()
    path.write_text(json.dumps(definition, ensure_ascii=False, indent=1) + "\n", encoding="utf8", newline="\n")
    print(f"watchdog: 更新 {len(definition['states'])} 個狀態")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    update_states() if "--states-only" in sys.argv else main()
