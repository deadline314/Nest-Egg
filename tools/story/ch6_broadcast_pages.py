"""蘇念的那三頁（6.07）：每頁五筆、每筆三格的內容，和廣播牌近景的版面。

畫牌子的（tools/assets/build_ch6_broadcast_insert.py）和寫字的（ch6_broadcast_result.py）都讀這裡，格子、欄名和總數才會一致。
"""
from __future__ import annotations

# 每一筆：(姓名, 復原費, 代付)；False＝本人沒有同意公開。17-13 是凜那一筆，付錢的人在原帳上就塗黑了。
ALL, FEE, PAID = (True, True, True), (False, True, False), (False, True, True)
PAGES = (
    (ALL, ALL, PAID, ALL, FEE),
    (ALL, FEE, ALL, ALL, PAID),
    (PAID, ALL, FEE, ALL, ALL),
)
ROWS = 5


def totals(pages: int) -> tuple[int, int]:
    """播出去的前 pages 頁：（幾筆, 其中幾筆三格都公開）。"""
    rows = [row for page in PAGES[:pages] for row in page]
    return len(rows), rows.count(ALL)


# 廣播牌近景的版面（1280×720 的圖）
BOARD = (34, 46, 1246, 640)      # 牌框裡面
TITLE_BOTTOM = 116               # 標題列以下是三格面板
BAR_TOP = 572                    # 底下寫總數的那一條
ROWS_BOTTOM = 504                # 最後一筆要在對話框之上
MARK_X, MARK_STEP, MARK_SIZE = 0.44, 0.215, 0.085      # 三格的左緣、間距、大小（相對於一頁的寬）


def pane(page: int) -> tuple[float, float]:
    """第 page 頁面板的左右緣。"""
    width = (BOARD[2] - BOARD[0]) / len(PAGES)
    return BOARD[0] + width * page, BOARD[0] + width * (page + 1)


def page_box(page: int) -> tuple[float, float, float, float]:
    left, right = pane(page)
    return left + 14, TITLE_BOTTOM + 4, right - 14, ROWS_BOTTOM


def column_centre(page: int, column: int) -> float:
    left, _, right, _ = page_box(page)
    return left + (right - left) * (MARK_X + column * MARK_STEP + MARK_SIZE / 2)
