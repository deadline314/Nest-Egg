"""標題字的點：原字型把「床、六、市、高、言」上面那一點畫成一條橫線，讀起來像錯字，這裡換回一點。

原字型裡這種橫線有固定的樣子：一端比另一端高約 30 單位。右端高的多半是點，左端高的多半是撇；
左右成對的是「丷」。分不出來的字列在下面，都逐字看過。
「亭、停」下半部的「丁」原本拉得和「享」一樣寬，也在這裡重畫。
新增標題後如果有字讀起來不對，把字加進對應的一行再重建字型。
"""

import sys

from fontTools.pens.basePen import BasePen
from fontTools.pens.recordingPen import RecordingPen
from fontTools.ttLib import TTFont

TILT = 12            # 兩端高低差超過這個值才是點或撇，平的是真正的橫
MAX_HEIGHT = 150
MIN_WIDTH, MIN_RATIO = 220, 1.75            # 寬是高的幾倍以上
NARROW_WIDTH, NARROW_RATIO = 150, 1.2       # 左偏旁的字身窄，點也短
PAIR_WIDTH = 360     # 「丷」的一半不會比這寬
LOWER_PART = 300     # 頂端低於這裡的是「彡、冬」這類下半部的筆畫
LEFT_EDGE = 120      # 從這裡以左開始的是左偏旁
DOT_WIDTH = (56, 94)
JOIN_GAP = 170       # 點到下一筆的距離在這之內就接上去
JOIN_OVERLAP = 20

# 右端高、但本來是撇的字：爫、釆、豸、⺈、乏、舟、修。
STROKES = set(
    "乳亂受妥孚俘爭浮採綵彩援暖緩璦曖愛授爰爵猙睜淨錚靜舀滔稻蹈韜采釀睬踩稱穩隱番播翻蟠潘蕃藩"
    "豹豺貂貉貊貌墾懇乏泛眨砭貶舟修綬諼煖湲嗳噯菜淫崢諍箏掙嚼奚溪蹊谿雞為偽爲僞舜瞬覓象媛鍰綏餒霪"
    "奨将揺渓遥隠稲穏蒋醤髪"
)
# 左端高、但本來是點的字：左邊是方、享、亥。
DOTS = set("旖放於族施旅旋旌旎旗游遊敦郭刻劾初視覦祝祥憲")
# 左偏旁一定有點的部首（字碼範圍）：示、衣、言。
LEFT_RADICALS = ((0x793B, 0x79B0), (0x8863, 0x8966), (0x8A00, 0x8B9F))
CAVE = (0x7A74, 0x7ACA)  # 穴部：最上面一定有點


NAIL_FOOT = set("亭停婷")  # 最後一筆是「丁」
NAIL_STEM, NAIL_BAR, NAIL_HOOK = 92, 84, 150  # 豎的寬、橫與鉤的高、鉤往左伸多長


class _Flatten(BasePen):
    def __init__(self):
        super().__init__(None)
        self.points = []

    def _moveTo(self, point):
        self.points.append(point)

    def _lineTo(self, point):
        self.points.append(point)

    def _curveToOne(self, first, second, end):
        start = self.points[-1]
        for step in range(1, 5):
            t = step / 4
            u = 1 - t
            self.points.append(tuple(
                u ** 3 * start[axis] + 3 * u * u * t * first[axis] + 3 * u * t * t * second[axis] + t ** 3 * end[axis]
                for axis in (0, 1)))


class _Contour:
    def __init__(self, commands):
        self.commands = commands
        controls = [point for _, points in commands for point in points]
        self.left, self.right = min(p[0] for p in controls), max(p[0] for p in controls)
        self.bottom, self.top = min(p[1] for p in controls), max(p[1] for p in controls)
        width, height = self.right - self.left, self.top - self.bottom
        self.tilt = 0
        self.wide = width >= max(MIN_WIDTH, MIN_RATIO * height)
        if height <= MAX_HEIGHT and width >= max(NARROW_WIDTH, NARROW_RATIO * height):
            left_top = max(p[1] for p in controls if p[0] < self.left + width * 0.35)
            right_top = max(p[1] for p in controls if p[0] > self.right - width * 0.35)
            if abs(right_top - left_top) > TILT:
                self.tilt = right_top - left_top

    def height_at(self, x, below):
        """x 這條直線上，不高於 below 的最高點；沒有就是 None。"""
        pen = _Flatten()
        for operator, points in self.commands:
            getattr(pen, operator)(*points)
        heights = [
            a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0])
            for a, b in zip(pen.points, pen.points[1:] + pen.points[:1])
            if min(a[0], b[0]) <= x < max(a[0], b[0])]
        return max((height for height in heights if height <= below), default=None)


def _contours(outline) -> list[_Contour]:
    pen = RecordingPen()
    outline.draw(pen)
    found, commands = [], []
    for operator, points in pen.value:
        commands.append((operator, points))
        if operator in ("closePath", "endPath"):
            found.append(_Contour(commands))
            commands = []
    return found


def _is_dot(char: str, bar: _Contour, bars: list[_Contour], glyph_top: float) -> bool:
    code = ord(char)
    if bar.top < LOWER_PART or char == "裳":  # 裳在衣部，但左上是「⺌」
        return False
    if bar.left < LEFT_EDGE and any(low <= code <= high for low, high in LEFT_RADICALS):
        return True
    if not bar.wide:
        return False
    if CAVE[0] <= code <= CAVE[1] and bar.top == glyph_top:
        return True
    if char in STROKES:
        return False
    if bar.right - bar.left < PAIR_WIDTH and any(
            other.wide and other.tilt * bar.tilt < 0 and abs(other.top - bar.top) < 20 for other in bars):
        return False
    return bar.tilt > 0 or char in DOTS


def _draw_dot(pen, bar: _Contour, others: list[_Contour]) -> None:
    width = max(DOT_WIDTH[0], min(DOT_WIDTH[1], bar.top - bar.bottom - abs(bar.tilt)))
    middle = (bar.left + bar.right) / 2
    heights = [height for contour in others if (height := contour.height_at(middle, bar.bottom + 5)) is not None]
    bottom = bar.bottom
    if heights and bar.bottom - max(heights) < JOIN_GAP:
        bottom = max(heights) - JOIN_OVERLAP
    left, right, cut = middle - width / 2, middle + width / 2, width * 0.3
    pen.moveTo((left, bottom))
    for point in ((left, bar.top - cut), (left + cut, bar.top), (right - cut, bar.top), (right, bar.top - cut), (right, bottom)):
        pen.lineTo(point)
    pen.closePath()


def _draw_nail(pen, foot: _Contour) -> None:
    """在 foot 的範圍裡重畫一個「丁」。"""
    left, right, top, bottom = foot.left, foot.right, foot.top, foot.bottom
    stem_left = (left + right - NAIL_STEM) / 2
    stem_right, cut = stem_left + NAIL_STEM, NAIL_STEM * 0.3
    points = (
        (left, top - NAIL_BAR + cut), (left, top - cut), (left + cut, top), (right - cut, top), (right, top - cut),
        (right, top - NAIL_BAR + cut), (right - cut, top - NAIL_BAR), (stem_right, top - NAIL_BAR),
        (stem_right, bottom + cut * 1.6), (stem_right - cut * 1.6, bottom), (stem_left - NAIL_HOOK + cut, bottom),
        (stem_left - NAIL_HOOK, bottom + cut), (stem_left - NAIL_HOOK, bottom + NAIL_BAR - cut),
        (stem_left - NAIL_HOOK + cut, bottom + NAIL_BAR), (stem_left, bottom + NAIL_BAR), (stem_left, top - NAIL_BAR),
        (left + cut, top - NAIL_BAR))
    pen.moveTo(points[0])
    for point in points[1:]:
        pen.lineTo(point)
    pen.closePath()


def draw_with_dots(char: str, outline, pen) -> int:
    """把 outline 畫到 pen，該是點的橫線換成點；回傳換了幾筆。"""
    contours = _contours(outline)
    bars = [contour for contour in contours if contour.tilt]
    glyph_top = max((contour.top for contour in contours), default=0)
    replaced = 0
    for contour in contours:
        if contour.tilt and _is_dot(char, contour, bars, glyph_top):
            _draw_dot(pen, contour, [other for other in contours if other is not contour])
            replaced += 1
            continue
        if char in NAIL_FOOT and contour is contours[-1]:
            _draw_nail(pen, contour)
            continue
        for operator, points in contour.commands:
            getattr(pen, operator)(*points)
    return replaced


def main() -> int:
    """檢查：python tools/ui/sign_dots.py 標題字檔。列出點還是畫成橫線的漢字，有就回傳 1。"""
    sys.stdout.reconfigure(encoding="utf-8")
    with TTFont(sys.argv[1]) as font:
        outlines = font.getGlyphSet()
        left = [chr(code) for code, glyph in sorted(font.getBestCmap().items())
                if 0x3400 <= code <= 0x9FFF and draw_with_dots(chr(code), outlines[glyph], RecordingPen())]
    print("點還是橫線的字：%d %s" % (len(left), "".join(left)))
    return 1 if left else 0


if __name__ == "__main__":
    sys.exit(main())
