"""第四章起的死亡畫面（ST-77）：凜知道多少，畫面就變多少；燈的話越來越短，前兩次之後不說話。

全部直接顯示（instant）：話、紀錄和按鈕同時出現，不用等，也沒有步驟要略過。
狀態依序排，條件成立的最後一組優先；次數從進入那個狀態以後算起（counter），所以每次換狀態都會再聽到一次。
狀態不分章：翻過原帳以後回到前面的地方死掉，也是這個畫面。
"""
from ch1_closure import flag

EGRET_COUNTER, LEDGER_COUNTER, ANCHOR_COUNTER = "restored_after_egret", "restored_after_ledger", "restored_after_anchor"
FLAG_DEFAULTS = {EGRET_COUNTER: 0, LEDGER_COUNTER: 0, ANCHOR_COUNTER: 0}


def _screens(first: str, second: str, record: str = "") -> list[dict]:
    """第一次一句、第二次一句，之後不說話。"""
    extra = {"record": record} if record else {}
    return [{"min_deaths": count, "instant": True, **extra,
             "steps": [{"kind": "line", "speaker": "lamp", "text": text}] if text else []}
            for count, text in ((1, first), (2, second), (3, ""))]


# 第四章開頭到鷺倒下以前：和前三章後來的死亡一樣短。
CH4_SEQUENCES = [
    {"min_deaths": 1, "instant": True, "steps": [{"kind": "line", "speaker": "lamp", "text": "歡迎回來。路我幫妳記著。"}]},
    {"min_deaths": 3, "instant": True, "steps": [{"kind": "line", "speaker": "lamp", "text": "好，再來一次。"}]},
]
STATES = [
    # 鷺沒有醒來，她醒來了
    {"when": flag("ch4_egret_departed"), "counter": EGRET_COUNTER,
     "sequences": _screens("歡迎回來。……還好，妳有回來。", "……回來了。")},
    # 知道有人在付，不知道是誰
    {"when": flag("ch4_original_ledger_read"), "counter": LEDGER_COUNTER,
     "sequences": _screens("……歡迎回來。", "回來就好。", "masked")},
    # 知道是老 K
    {"when": flag("ch5_anchor_identity_confirmed"), "counter": ANCHOR_COUNTER,
     "sequences": _screens("……凜。", "……我在。", "named")},
]
