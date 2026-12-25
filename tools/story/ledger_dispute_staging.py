"""S11 的三份證據副本，沿用已驗證的紙張貼圖與凜的握點。"""
from __future__ import annotations

from guest_ticket_staging import PAPER_FIT, PATH, SOURCE_WIDTH, STATES
from market_pass_staging import RIN_HAND


DESK_TOP = 237.0
RIN_X = 210.0
PAPER_SCALE = 0.20 * PAPER_FIT
PAPER_POINT = [14, 42]  # 紙靠凜這一側的邊緣：拳頭捏著邊，不擋字
FAN = 7.0             # 底下兩張各露出多少
PAPERS = (("s11_contract_copy", 220.0), ("s11_interest_receipt", 234.0), ("s11_collection_copy", 248.0))


def layers() -> tuple[dict, ...]:
    return tuple(
        dict(kind="sprite", id=paper, path=PATH, source_width=SOURCE_WIDTH,
             pos=[RIN_X - 9.0 + x - PAPERS[0][1], 223.0], scale=PAPER_SCALE, filter="linear",
             visible=False, depth="back",
             states={state["id"]: dict(path="res://" + state["path"]) for state in STATES})
        for paper, x in PAPERS
    )


def place_papers(floor: float) -> tuple[dict, ...]:
    """三張疊著一起拿出來，一次放到桌上攤開一點，手指按著說話。"""
    contact_x = PAPERS[0][1] + PAPER_POINT[0] * PAPER_SCALE
    top, *under = [paper for paper, _ in PAPERS]
    steps = [
        dict(do="reach", id="rin", hand="front", space="prop", prop=top, to=PAPER_POINT, contact=RIN_HAND, time=0.3, wait=True),
        dict(do="prop_visible", id=top, visible=True),
        dict(do="prop_hold", id=top, actor="rin", hand="front", point=PAPER_POINT, follow_rotation=False),
        dict(do="reach", id="rin", hand="front", to=[contact_x, DESK_TOP - 18.0], contact=RIN_HAND, time=0.4, wait=True),
    ]
    for state in STATES:
        lift = (state["material_bottom_pixel_centre"] - PAPER_POINT[1]) * PAPER_SCALE
        steps.extend((dict(do="prop", id=top, state=state["id"]),
                      dict(do="reach", id="rin", hand="front", to=[contact_x, DESK_TOP - lift], contact=RIN_HAND, time=0.07, wait=True)))
    flat = STATES[-1]["id"]
    left = PAPERS[0][1]
    for index, paper in enumerate(under, 1):     # 放下的那一下，底下兩張往旁邊滑開
        steps.extend((dict(do="prop", id=paper, state=flat),
                      dict(do="prop_move", id=paper, to=[left, DESK_TOP - STATES[-1]["material_bottom_pixel_centre"] * PAPER_SCALE], time=0),
                      dict(do="prop_visible", id=paper, visible=True),
                      dict(do="prop_move", id=paper, to=[left + index * FAN, DESK_TOP - STATES[-1]["material_bottom_pixel_centre"] * PAPER_SCALE], time=0.18, wait=False)))
    return (*steps, dict(do="prop_release", id=top))
