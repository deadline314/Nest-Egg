"""5.01 把燈移過去（NE-586；設計 DULL_BEATS 第三節）：店裡跳電，凜提著電池燈換地方掛，靠光的角度找痕跡。

玩法在 game/props/lamp_search.gd，內容在 data/lamp_search/pawnshop.json；結果旗標由那裡寫，這裡只有她說的話與任務。
標籤和櫃台先做哪一邊都可以，兩邊都看到了街道的門才開（衍生旗標）。第一章讀過那張標籤的人，會想起老K當時說的那一句。
"""
from __future__ import annotations

import json
from pathlib import Path

from ch1_closure import Quest, QuestStep, all_of, flag, say
from ch5_fee_layout import LEDGER_OPENED

SPEC = json.loads((Path(__file__).resolve().parents[2] / "data/lamp_search/pawnshop.json").read_text(encoding="utf-8"))
TAKEN = "ch5_lamp_taken"
HOOK = "ch5_lamp_hook"
MATCHED = "ch5_pawnshop_labels_matched"
DERIVED = {"ch5_shop_searched": all_of(flag(MATCHED), flag(LEDGER_OPENED))}
# 旗標由移燈那一邊寫，不是哪一場的段尾結果，所以預設值登記在這裡
DEFAULTS = {**{name: False for name in (*SPEC["writes"]["labels"], *SPEC["writes"]["ledger"], TAKEN,
                                        *(view["found"] for view in SPEC["views"].values() if "found" in view))},
            HOOK: "unset"}
# 標籤 -> (第一章老K說過的話, 凜這次說的)
PRESSED = {
    "watch": ("他說明天來，那就留到明天喔。", "這張寫了又擦掉，重寫了好幾次。……他每次寫的，都比上次更短。"),
    "raincoat": ("擋過一次就夠啦。", "這張也是，寫到最後就只剩兩個字了。"),
}


def install(source):
    source.add("ch5_b_power_out", "5.01", (
        ("rin", "跳電了。"), ("rin", "工作檯上那盞燈是裝電池的，還可以用。"),
    ), mode="bubbles")
    source.add("ch5_b_lamp_sways", "5.01", (("rin", "燈拿在手上一直晃，我看不清楚，要找個地方掛起來。"),), mode="bubbles")
    source.add("ch5_b_worn_floor", "5.01", (("rin", "從這裡到地下室門口，地板都被踩到磨白了。"),), mode="bubbles")
    for name, (then, now) in PRESSED.items():
        source.add(f"ch5_t_{name}_pressed", "5.01", steps=(
            {"do": "branch", "when": {"flag": f"ch1_label_{name}_seen", "equals": True}, "steps": [say("old_k", then)]},
            say("rin", now),
        ), mode="animated")
    source.add("ch5_t_lift_catch", "5.01", (("rin", "懷錶跟雨衣，連這兩件他都會忘。……他以前從來不會忘的。"),), mode="animated")
    source.quests.extend((
        Quest("ch5_blank_labels", "main", "用電池燈照貨架上的標籤",
              "老K到樓下看漏水，店裡跳電了，只剩工作檯上那盞電池燈。",
              "看出哪兩張標籤的字不見了。", MATCHED,
              (QuestStep("拿工作檯旁邊那盞電池燈。", TAKEN, "lamp_bench"),
               QuestStep("把燈掛在貨架旁邊，找出字不見的標籤。", MATCHED, "lamp_shelf")),
              completion_requires_steps=True),
        Quest("ch5_fee_ledger", "main", "用電池燈照櫃台",
              "老K每晚都在櫃台後面記帳，卻從來不讓凜看那一本。",
              "知道手續費存到哪裡去了。", LEDGER_OPENED,
              (QuestStep("把燈放在櫃台上，找出他常摸的地方。", LEDGER_OPENED, "lamp_counter"),),
              visible_flags=(TAKEN,), completion_requires_steps=True),
    ))
