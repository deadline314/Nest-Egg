"""凜的存錢本上的字（NE-685）：一筆一筆的手寫筆畫，不用字型。遊戲照順序畫，寫的時候看得到筆劃。

每個數字是幾條手寫筆畫，每次寫都有一點歪、大小與粗細的差別；同一筆金額每次產生都一樣（種子跟著那一筆走）。
輸出 data/films/notebook_strokes.json：每一段字從基準線左端算起，單位是字高，y 往下。
用法：python tools/assets/build_rin_notebook_strokes.py
"""
from __future__ import annotations

import json
import math
import random
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "data/films/notebook_strokes.json"
OLD = ("3,200", "8,900", "14,000", "19,600", "25,300")

# 筆畫：0～1 是字高，y 往下；寬度另外給。點之間用平滑曲線接。
GLYPHS: dict[str, tuple[float, tuple[tuple[tuple[float, float], ...], ...]]] = {
    "0": (0.56, (((.33, .04), (.10, .22), (.05, .58), (.20, .95), (.42, .90), (.53, .52), (.46, .14), (.27, .03)),)),
    "1": (0.34, (((.06, .22), (.21, .03), (.20, .45), (.17, .98)),)),
    "2": (0.56, (((.07, .22), (.20, .04), (.42, .08), (.44, .32), (.26, .66), (.04, .95), (.10, .93), (.32, .92), (.55, .95)),)),
    "3": (0.52, (((.08, .12), (.27, .02), (.43, .17), (.36, .37), (.19, .45), (.38, .50), (.48, .73), (.30, .97), (.03, .88)),)),
    "4": (0.58, (((.33, .03), (.19, .34), (.03, .64), (.28, .63), (.56, .60)), ((.42, .36), (.39, .66), (.36, 1.02)))),
    "5": (0.54, (((.14, .07), (.11, .26), (.08, .46), (.28, .39), (.47, .56), (.41, .86), (.20, .98), (.02, .88)), ((.13, .07), (.30, .06), (.51, .02)))),
    "6": (0.52, (((.41, .03), (.20, .24), (.06, .60), (.14, .93), (.36, .95), (.46, .72), (.32, .52), (.10, .64)),)),
    "7": (0.52, (((.03, .09), (.24, .08), (.49, .04), (.36, .38), (.24, .70), (.17, 1.0)),)),
    "8": (0.52, (((.40, .13), (.23, .02), (.10, .17), (.22, .41), (.43, .64), (.38, .92), (.17, .97), (.06, .77), (.20, .52), (.41, .29), (.40, .11)),)),
    "9": (0.52, (((.43, .16), (.24, .03), (.07, .21), (.17, .44), (.37, .37), (.44, .13), (.41, .50), (.30, 1.0)),)),
    ",": (0.13, (((.06, .90), (.08, .99), (.00, 1.15)),)),
    "明": (0.98, (((.06, .16), (.07, .50), (.08, .80)), ((.06, .17), (.22, .14), (.36, .13), (.36, .45), (.35, .78)),
                ((.09, .45), (.22, .43), (.33, .42)), ((.09, .77), (.22, .75), (.35, .73)),
                ((.55, .08), (.55, .45), (.50, .76), (.38, 1.0)), ((.56, .09), (.72, .06), (.90, .05), (.90, .50), (.90, .93), (.85, .97), (.77, .89)),
                ((.57, .34), (.72, .32), (.88, .31)), ((.55, .58), (.72, .56), (.88, .55)))),
    "早": (0.94, (((.22, .06), (.24, .28), (.26, .50)), ((.23, .07), (.48, .04), (.73, .03), (.71, .25), (.69, .46)),
                ((.26, .27), (.48, .25), (.69, .24)), ((.27, .49), (.48, .47), (.69, .45)),
                ((.02, .72), (.30, .69), (.62, .66), (.95, .65)), ((.49, .50), (.49, .78), (.47, 1.06)))),
}


def _curve(points: list[tuple[float, float]]) -> list[tuple[float, float]]:
    """經過每一點的平滑曲線（Catmull-Rom）。"""
    out = []
    ends = [points[0], *points, points[-1]]
    for a, b, c, d in zip(ends, ends[1:], ends[2:], ends[3:]):
        for i in range(6):
            t = i / 6
            out.append(tuple(.5 * (2 * q + (r - p) * t + (2 * p - 5 * q + 4 * r - s) * t * t + (3 * q - p - 3 * r + s) * t ** 3)
                             for p, q, r, s in zip(a, b, c, d)))
    return [*out, points[-1]]


def _stroke(points: list[tuple[float, float]], width: float) -> dict:
    return {"width": round(width, 3), "points": [[round(x, 3), round(y, 3)] for x, y in _curve(points)]}


def write(text: str, seed: str) -> tuple[list[dict], float]:
    """回傳筆畫與寫完的 x。"""
    rng = random.Random(f"{seed}:{text}")
    slope, x, strokes = rng.uniform(-.03, .012), 0.0, []
    for glyph in text:
        advance, shapes = GLYPHS[glyph]
        size, lean, sink = rng.uniform(.92, 1.07), rng.uniform(.02, .16), rng.uniform(-.045, .045)
        for shape in shapes:
            wobbled = [(px + rng.uniform(-.016, .016), py + rng.uniform(-.016, .016)) for px, py in shape]
            strokes.append(_stroke([(x + (px + (1 - py) * lean) * size, sink + x * slope + (py - 1) * size) for px, py in wobbled], rng.uniform(.9, 1.12)))
        x += (advance + (.02 if glyph == "," else rng.uniform(.07, .13))) * size
    return strokes, x


def strike(span: float, seed: str) -> dict:
    """手畫的刪除線：起點、終點、弧度每一條都不同。"""
    rng = random.Random(f"strike:{seed}")
    x0, x1 = -rng.uniform(.1, .3), span + rng.uniform(.05, .3)
    drop, bow = rng.uniform(-.09, .03) * span, rng.uniform(-.035, .035) * span
    points = [(x0 + (x1 - x0) * t, -.48 + drop * (t - .5) + bow * math.sin(math.pi * t) + rng.uniform(-.02, .02)) for t in (0, .22, .5, .78, 1)]
    return _stroke(points, rng.uniform(.85, 1.1))


def words() -> dict[str, list[dict]]:
    out = {}
    for amount in OLD:
        strokes, end = write(amount, "old")
        out[amount] = [*strokes, strike(end, amount)]
    out["27,400"], _ = write("27,400", "owed")
    out["800"], end = write("800", "pay")
    out["800_strike"] = [strike(end, "pay")]
    out["明早"], _ = write("明早", "morning")
    return out


if __name__ == "__main__":
    OUT.write_text(json.dumps(words(), ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8", newline="")
    print(OUT)
