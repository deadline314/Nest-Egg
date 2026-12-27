"""第六章的點歌簿（NE-614）：桌面、攤開的簿子、單獨一頁的正反面、夾在裡面的那張點歌單。
python art_src/minigames/counter/song_book/build.py
原圖：本機 Qwen Image（桌面、簿子）；格線是程式畫的。這裡把「點給」那一格的兩條橫線拿掉，讓它是一大格，再從背面那一頁裁出點歌單。
"""
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[3] / "art/minigames/counter"
K = 1600 / 900                # 一本簿子 900 個單位寬
RULES = [88 + i * 52 for i in range(7)]
JOINED = RULES[4:6]           # 最下面三列併成一格
FRONT_X, BACK_X, PAGE_Y = int(451 * K - 3), int(148 * K - 3), int(30 * K)


def joined(name: str, left: int, top: int) -> Image.Image:
    """把併掉的兩條橫線用上下的紙色補起來。"""
    px = np.asarray(Image.open(HERE / name).convert("RGBA")).astype("float32").copy()
    rng = np.random.default_rng(6)
    for rule in JOINED:
        y0, y1 = int(rule * K - top) - 13, int(rule * K - top) + 8
        for x0, x1 in ((170, 434), (468, 730)):
            a, b = max(0, int(x0 * K - left)), min(px.shape[1], int(x1 * K - left))
            if b <= a:
                continue
            t = np.linspace(0, 1, y1 - y0)[:, None, None]
            above, under = px[y0 - 4:y0, a:b, :3].mean(0), px[y1:y1 + 4, a:b, :3].mean(0)
            px[y0:y1, a:b, :3] = above * (1 - t) + under * t + cv2.GaussianBlur(rng.normal(0, 5, (y1 - y0, b - a, 1)).astype("float32"), (0, 0), .8)[..., None]
    return Image.fromarray(px.clip(0, 255).astype("uint8"))


def slip(page: Image.Image) -> Image.Image:
    """一張撕下來的點歌單：同一種表格，紙比較白，對折過。"""
    part = page.crop((int(156 * K - BACK_X), int(62 * K - PAGE_Y), int(440 * K - BACK_X), int(418 * K - PAGE_Y)))
    px = np.asarray(part).astype("float32").copy()
    h, w = px.shape[:2]
    px[..., :3] = px[..., :3] * [1.0, 1.015, 1.07]
    y, x = np.mgrid[0:h, 0:w]
    fold = np.exp(-((y - h * .52 - 2 * np.sin(x / 40)) / 2.2) ** 2)
    px[..., :3] *= (1 - .16 * fold)[..., None]
    px[..., :3] *= np.where(y > h * .52, .965, 1.0)[..., None]
    rng = np.random.default_rng(61)
    ragged = cv2.GaussianBlur(rng.random((h, w)).astype("float32"), (0, 0), 5)
    ragged = (ragged - ragged.mean()) / ragged.std()
    edge = np.minimum(np.minimum(x, w - 1 - x), np.minimum(y * 1.0, h - 1 - y)) + ragged * np.where(y < 24, 3.0, .8)   # 上緣是撕的
    px[..., 3] = np.minimum(px[..., 3], np.clip(edge - 4, 0, 1) * 255)
    px[..., :3] *= (1 - .18 * np.exp(-np.clip(edge - 4, 0, 40) / 5))[..., None]
    return Image.fromarray(px.clip(0, 255).astype("uint8"))


def in_the_room() -> None:
    """房間裡的簿子：抱起來、平放在播放台上的樣子，和簿子拿走以後空的木架。"""
    props = OUT.parents[1] / "environment/scene_props/recording_booth"
    book = Image.open(OUT / "request_open.webp").convert("RGBA").crop((180, 40, 1420, 930))
    small = book.resize((248, 178), Image.LANCZOS)
    px = np.asarray(small).astype("float32")
    # 平放著從前面看：遠的那一邊窄一點、整本壓扁。
    w, h, flat = 248, 178, 96
    warp = cv2.getPerspectiveTransform(np.float32([[0, 0], [w, 0], [w, h], [0, h]]), np.float32([[14, 6], [w - 14, 6], [w, flat - 8], [0, flat - 8]]))
    px[..., :3] *= px[..., 3:] / 255
    out = cv2.warpPerspective(px, warp, (w, flat), flags=cv2.INTER_AREA)
    out[..., :3] /= np.maximum(out[..., 3:], 1) / 255
    # 書的厚度：下緣多一層頁邊和封面。
    thick = np.zeros_like(out)
    for drop, tone in ((7, (58, 42, 36)), (4, (168, 156, 132)), (2, (120, 108, 90))):
        layer = np.roll(out, drop, 0)
        solid = layer[..., 3:] / 255
        thick = np.where(solid > .5, np.dstack([np.full((flat, w, 1), t) for t in tone] + [layer[..., 3:]]), thick)
    solid = out[..., 3:] / 255
    whole = np.dstack([out[..., :3] * solid + thick[..., :3] * (1 - solid), np.maximum(out[..., 3], thick[..., 3])])
    Image.fromarray(whole.clip(0, 255).astype("uint8")).resize((124, 48), Image.LANCZOS).save(props / "recording_booth__request_book_lifted.png")

    stand = np.asarray(Image.open(props / "recording_booth__request_book.png").convert("RGBA")).astype("float32").copy()
    rgb, solid = stand[..., :3], stand[..., 3] > 128
    wood = solid & (rgb[..., 0] - rgb[..., 2] > 26) & (rgb.max(2) < 170)
    ledge = np.zeros_like(wood)
    ledge[66:75] = solid[66:75]
    tassel = np.zeros_like(wood)
    tassel[75:] = True
    keep = (wood | ledge) & ~(tassel & (np.abs(np.mgrid[0:81, 0:128][1] - 58) < 12))
    board = Image.new("L", (128, 81))
    ImageDraw.Draw(board).polygon([(12, 5), (117, 5), (122, 67), (7, 67)], fill=255)
    inside = np.asarray(board) > 0
    rng = np.random.default_rng(5)
    grain = cv2.GaussianBlur(rng.normal(0, 1, (81, 128)).astype("float32"), (0, 0), sigmaX=9, sigmaY=.7)
    grain /= grain.std()
    y = np.mgrid[0:81, 0:128][0]
    plank = np.where((y - 5) % 21 < 1.2, .62, 1.0)[..., None]
    back = np.clip(np.array([74, 52, 40]) * (1 + .1 * grain[..., None]) * plank * (.72 + .28 * y / 81)[..., None], 0, 255)
    keep &= ~inside   # 書頁留下的碎邊和書籤帶都不要
    empty = np.where(keep[..., None], rgb, back)
    alpha = np.where(keep | inside, 255, 0).astype("float32")
    alpha = np.where(keep, stand[..., 3], alpha)
    Image.fromarray(np.dstack([empty, alpha]).clip(0, 255).astype("uint8")).save(props / "recording_booth__request_book_stand.png")


def main() -> None:
    joined("request_open.png", 0, 0).save(OUT / "request_open.webp", quality=93, method=6)
    joined("request_page_front.png", FRONT_X, PAGE_Y).save(OUT / "request_page_front.webp", quality=93, method=6)
    back = joined("request_page_back.png", BACK_X, PAGE_Y)
    back.save(OUT / "request_page_back.webp", quality=93, method=6)
    slip(back).save(OUT / "request_slip.webp", quality=93, method=6)
    in_the_room()
    Image.open(HERE / "ch6_desk_top.png").convert("RGB").save(OUT / "booth_desk_top.webp", quality=90, method=6)


main()
