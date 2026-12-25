"""S08～S10 跟著收帳人走一圈（NE-587；設計 DULL_BEATS 第一節）：利息拿著代收簿去收下一攤，凜在雨棚上面跟著他。

玩法在 game/props/collector_round.gd，路線在 data/collector_round/market.json；這裡只有沿路的話和結果。
簿子吊進裝卸間之後由凜去拿，拿到就知道錢送去哪裡。租攤合約照舊可以要，不要也能往下走。
"""
from __future__ import annotations

from ch1_closure import Quest, QuestStep, all_of, flag, grant, negate, set_flag

STOPS = ("ch2_round_window", "ch2_round_banyan", "ch2_round_hawker", "ch2_round_done")
DONE = STOPS[-1]
DEFAULTS = {name: False for name in STOPS}
TALK = {
    "start": (("lamp", "凜，那個收帳的要走了，他還要去收別攤的錢。"), ("rin", "我從雨棚上面跟著他，看他到底怎麼收。")),
    "climb": (("lamp", "妳站在下面他會看到妳，先爬到雨棚上面啦。"),),
    "rain": (("lamp", "雨變小了，他聽得到妳在走路，先停下來！"),),
    "window": (("vig", "小姐辛苦了，今天要收的名單麻煩給我一份。"), ("window_clerk", "名單在這裡，打勾的今天都不用再收了。"),
               ("vig", "繳清的才好，繳得出來就表示他還有錢。")),
    "banyan": (("banyan", "我早上就繳過了，你看，章都蓋在這裡。"), ("vig", "這張沒有錯。可是簿子上，您還欠我二十。"),
               ("banyan", "每次都這樣。……拿去啦，我還要做生意。")),
    "hawker": (("hawker", "這二十我昨天付過了，收據還在我手上。"), ("vig", "您覺得不對的話，明天可以去帳房排隊問。"),
               ("hawker", "排隊要排一整天，我的攤子誰幫我顧？")),
    "basket": (("vig", "今天的都收齊了，麻煩幫我拉上去。"),),
    "gone": (("lamp", "他把簿子送到後面的裝卸間去了，我們去拿。"),),
    "seen1": (("vig", "這麼巧，您也走這邊？您先請。"),),
    "seen2": (("vig", "雨棚上面很滑，您走路要小心一點。"),),
    "seen3": (("vig", "您是不是有事要找我？沒有的話，我先去忙了。"),),
    "avoid": (("vig", "哎呀，我突然想到還有別的事，先走一步。"),),
}


def install_market(source):
    for key, lines in TALK.items():
        source.add(f"ch2_b_round_{key}", "S08", lines, mode="bubbles")
    reconciled = flag("ch2_market_reconciled")
    source.add("ch2_t_s08_banyan_paid", "S08", (
        ("rin", "你剛剛又給他二十了？"),
        ("banyan", "收據都拿給他看了，他還是要收。我一個賣茶的，能拿他怎麼辦？")),
        when=all_of(flag("ch2_round_banyan"), negate(reconciled)))
    source.add("ch2_t_s08_hawker_paid", "S08", (
        ("hawker", "妳剛剛有看到吧？同一筆錢，他昨天收一次，今天又收一次。"),
        ("rin", "我看到了。他把簿子送走了，我現在去拿。")),
        when=all_of(flag("ch2_round_hawker"), negate(reconciled)))


def install_loading(source):
    held, done, reconciled = flag("ch2_evidence_collection"), flag(DONE), flag("ch2_market_reconciled")
    source.add("ch2_t_s08_collection_old", "S08", (
        ("label", "攤開的這一本是昨天的。今天的那一本還在利息手上。"),), when=all_of(negate(held), negate(done)), mode="animated")
    source.add("ch2_t_s08_collection", "S08", (
        ("label", "今天的代收簿，剛剛從市集那邊吊過來的。榕伯和小販的名字後面，都收了兩次二十。"),
        ("rin", "每一攤他都多收一次。")),
        when=all_of(negate(held), done), completion=(grant("ch2_evidence_collection"), set_flag("ch2_evidence_collection")))
    source.add("ch2_t_s08_collection_revisit", "S08", (("label", "代收簿的副本在筆記裡，正本留在裝卸間。"),), when=held)
    # 拿到簿子以後，燈仔和鷺在通訊裡接話（由裝卸間的 CollectorRound 播）。
    source.add("ch2_t_s10_upstairs", "S10", (
        ("lamp", "簿子最後面寫著，收來的錢都送到北棟二樓。"),
        ("egret", "一攤是才多二十沒錯，可是小鬼，妳算算看這個市場有多少攤。"),
        ("rin", "那我就上二樓去問他們。")),
        when=all_of(held, negate(reconciled)), mode="animated", completion=(set_flag("ch2_market_reconciled"),))
    source.add("ch2_t_s10_desk", "S10", (("label", "作業桌的線上晾著幾張單子，紙都還是濕的。"),), mode="animated")
    source.add("ch2_t_s10_revisit", "S10", (("label", "晾著的單子都乾了。每一張都寫著：送到北棟二樓。"),), when=reconciled)


def quest():
    return Quest("ch2_reconcile", "main", "查市集為什麼多收一次利息", "那筆帳沒有付款的單子，要去市集找出來。", "",
                 "ch2_market_reconciled", (
                     QuestStep("拿查核證給巡帳員看，進市集。", "ch2_gate_checked", "patroller"),
                     QuestStep("到代收處問這筆錢是怎麼算的。", "ch2_market_contact_done", "vig"),
                     QuestStep("爬到市集的雨棚上，跟著利息去收帳。", DONE, "vig"),
                     QuestStep("到雨棚後面的裝卸間拿今天的代收簿。", "ch2_market_reconciled", "collection_book")),
                 visible_flags=("ch2_brief_done",))
