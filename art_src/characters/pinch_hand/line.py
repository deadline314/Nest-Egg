"""手的外框線（NE-531）：照輪廓重描一條連續的線，粗細照遊戲裡的大小算，再縮到和其他部件一樣細。

手的圖畫得比角色其他部件細三到五倍，線只有一兩個像素，縮進遊戲後斷成一粒一粒的點。
原本就沒有線的開口（手腕接袖口、被紙或拇指蓋住的切口）不描。
"""
import cv2
import numpy as np
from PIL import Image

INK = (22, 16, 16)
DARK = 100        # 比這個暗算線
FINE = 4          # 描線時放大幾倍再縮回來


def _runs(flags: np.ndarray, shortest: int) -> np.ndarray:
    """輪廓是一圈：沒有線的段落短於 shortest 就當成斷線補起來。"""
    if flags.all() or not flags.any():
        return flags
    start = int(np.argmax(flags)); f = np.roll(flags, -start); i = 0
    while i < len(f):
        if f[i]:
            i += 1
            continue
        j = i
        while j < len(f) and not f[j]:
            j += 1
        if j - i < shortest:
            f[i:j] = True
        i = j
    return np.roll(f, start)


def draw(image: Image.Image, width: float, inner: float = 0.0, gap: int = 24, near: float = 4.0, closed: tuple = (), wrist: int = 2) -> Image.Image:
    """width、inner：外框線與指縫線要多粗（圖的像素）；closed：這些方框裡的輪廓一定描（x0, y0, x1, y1）；wrist：左邊多寬是接袖口的切口，不描。"""
    p = np.array(image.convert("RGBA")).astype(np.float32)
    solid = (p[..., 3] > 128).astype(np.uint8)
    dark = ((p[..., :3].max(2) < DARK) & (solid > 0)).astype(np.uint8)
    reach = cv2.distanceTransform(1 - dark, cv2.DIST_L2, 5)
    if inner > 1.0:      # 線往兩邊長：每個像素取附近最暗的顏色，只在有線的地方
        k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (int(inner) | 1, int(inner) | 1))
        thick = cv2.dilate(dark, k)[..., None] * solid[..., None]
        soft = cv2.GaussianBlur(thick.astype(np.float32), (0, 0), 0.6)[..., None]
        p[..., :3] = p[..., :3] * (1 - soft) + np.array(INK, np.float32) * soft
    h, w = solid.shape
    ink = np.zeros((h * FINE, w * FINE), np.uint8)
    for line in cv2.findContours(solid, cv2.RETR_LIST, cv2.CHAIN_APPROX_NONE)[0]:
        pts = line[:, 0, :]
        if len(pts) < 12:
            continue
        flags = reach[pts[:, 1], pts[:, 0]] <= near
        for x0, y0, x1, y1 in closed:
            flags |= (pts[:, 0] >= x0) & (pts[:, 0] <= x1) & (pts[:, 1] >= y0) & (pts[:, 1] <= y1)
        on_rim = pts[:, 0] < wrist
        flags = _runs(flags, gap) & ~on_rim
        smooth = np.stack([np.convolve(np.r_[pts[-3:, i], pts[:, i], pts[:3, i]], np.ones(7) / 7, "valid") for i in (0, 1)], 1)
        for i in np.nonzero(flags)[0]:
            a, b = smooth[i], smooth[(i + 1) % len(pts)]
            # 手畫的線有粗有細
            thick = width * (1.0 + 0.16 * np.sin(i * 0.045) + 0.08 * np.sin(i * 0.13 + 1.0))
            cv2.line(ink, tuple(int((v + 0.5) * FINE) for v in a), tuple(int((v + 0.5) * FINE) for v in b), 255, max(1, round(thick * FINE)), cv2.LINE_AA)
    ink = cv2.resize(ink, (w, h), interpolation=cv2.INTER_AREA).astype(np.float32) / 255.0
    alpha = np.maximum(p[..., 3] / 255.0, ink)
    p[..., :3] = p[..., :3] * (1 - ink[..., None]) + np.array(INK, np.float32) * ink[..., None]
    p[..., 3] = alpha * 255
    return Image.fromarray(np.clip(p, 0, 255).round().astype(np.uint8))


def shrink(image: Image.Image, size: tuple) -> Image.Image:
    return image.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")
