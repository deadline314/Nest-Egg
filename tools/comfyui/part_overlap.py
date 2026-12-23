"""Extend only the concealed alpha margins of pinned character parts."""

from hashlib import sha256
from io import BytesIO
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt


def approved_pixels(source: Path, expected: str) -> np.ndarray:
    content = source.read_bytes()
    if sha256(content).hexdigest() != expected:
        raise ValueError(f"{source}: expected the approved contact source")
    with Image.open(BytesIO(content)) as image:
        return np.asarray(image.convert("RGBA"))


def extend_overlap(source: Path, expected: str, contacts: tuple, *,
                   last_row: int | None = None, last_column: int | None = None) -> Image.Image:
    return extend_pixels(approved_pixels(source, expected), contacts, last_row=last_row, last_column=last_column)


def extend_pixels(original: np.ndarray, contacts: tuple, *,
                  last_row: int | None = None, last_column: int | None = None) -> Image.Image:
    result = original.copy()
    alpha = original[:, :, 3]
    source_y, source_x = distance_transform_edt(alpha < 128, return_distances=False, return_indices=True)
    for x, y, reach in contacts:
        from_x = source_x[round(y), round(x)]
        from_y = source_y[round(y), round(x)]
        left = int(min(x, from_x) - reach - 2)
        right = int(max(x, from_x) + reach + 3)
        top = int(min(y, from_y) - reach - 2)
        bottom = int(max(y, from_y) + reach + 3)
        rows, columns = np.ogrid[top:bottom, left:right]
        vx, vy = x - from_x, y - from_y
        progress = np.clip(((columns + 0.5 - from_x) * vx + (rows + 0.5 - from_y) * vy)
                           / max(vx * vx + vy * vy, 0.01), 0.0, 1.0)
        distance = np.hypot(columns + 0.5 - from_x - progress * vx,
                            rows + 0.5 - from_y - progress * vy)
        coverage = np.clip((reach - distance) * 255.0, 0.0, 255.0).astype(np.uint8)
        region = np.s_[top:bottom, left:right]
        local = result[region]
        mask = (coverage > local[:, :, 3]) & (alpha[region] < 128)
        if last_row is not None:
            mask &= rows <= last_row
        if last_column is not None:
            mask &= columns <= last_column
        local[mask, :3] = original[source_y[region][mask], source_x[region][mask], :3]
        local[mask, 3] = coverage[mask]
    return Image.fromarray(result)


def plain_cloth(original: np.ndarray, *, erase: tuple = (), paint: tuple = ()) -> np.ndarray:
    """Clean the side of the clothes that the arm hides at rest. erase: polygons to clear (a sleeve that was cut out with the torso);
    paint: ({"poly" or "line": points, "color": rgb, "width": px}, ...) in drawing order, only on pixels the part already has;
    "adds": True also covers empty pixels (cloth that the cut lost)."""
    fine, result = 4, original.copy()

    def coverage(shape: dict) -> np.ndarray:
        area = Image.new("L", (original.shape[1] * fine, original.shape[0] * fine))
        points = [(x * fine, y * fine) for x, y in shape.get("poly") or shape["line"]]
        if "poly" in shape:
            ImageDraw.Draw(area).polygon(points, fill=255)
        else:
            ImageDraw.Draw(area).line(points, fill=255, width=round(shape["width"] * fine), joint="curve")
        return np.asarray(area.resize((original.shape[1], original.shape[0]), Image.Resampling.BOX), np.float32) / 255.0

    for points in erase:
        result[:, :, 3] = np.rint(result[:, :, 3] * (1.0 - coverage({"poly": points})))
    for shape in paint:
        area = coverage(shape)
        if shape.get("adds"):
            empty = result[:, :, 3] == 0
            result[empty, :3] = shape["color"]
            result[:, :, 3] = np.maximum(result[:, :, 3], np.rint(area * 255.0))
        share = (area * (result[:, :, 3] > 0))[:, :, None]
        result[:, :, :3] = np.rint(result[:, :, :3] * (1.0 - share) + np.array(shape["color"]) * share)
    result[result[:, :, 3] == 0] = 0
    return result
