"""第五章後巷的燈籠（NE-614）：掛在當舖後門旁邊，轉一圈看底下的刻痕，決定掛回去還是帶著走。

台詞由故事線寫（story-NE-614-ch5），使用者的窗口看過才改的句子在 play-lantern-lines。東西在誰手上、什麼時候亮在 game/level/lantern_loop.gd；沒看也走得完主線。
第六章必安拿毛巾來的那幾句在 ch6_song_book.py 的 visitors()。
"""
from __future__ import annotations

from ch1_closure import all_of, flag, item

LANTERN = "ch5_bian_lantern"
EXPLAINED = "ch5_backup_trade_explained"
DEFAULTS = {"ch5_lantern_choice": "unset", "ch5_lantern_with_him": False, "ch5_lantern_returned": False}
OLD_K_TALK = "ch5_t_lantern_old_k"
DOCUMENT = {
    "name": "後巷的燈籠", "icon": "bian_lantern", "description": "掛在當舖後巷的舊燈籠，油是滿的。",
    "body": "鐵框底下刻著短線，五道一組，一共八組。"}


def install(source, dispatch, old_k) -> None:
    source.documents[LANTERN] = DOCUMENT
    # 前四段和「剛好四十」在近看的畫面裡說（game/minigames/counter/lantern_counter.gd）：影子轉完一圈才數得出來。
    source.add("ch5_t_lantern_found", "5.05", (("rin", "油還是滿的，剛剛才有人加過。"),), mode="animated")
    source.add("ch5_t_lantern_look", "5.05", (("rin", "五道一組，一共八組。這是在算什麼啊？"),), mode="animated")
    source.add("ch5_t_lantern_choice", "5.05", steps=({"do": "choice", "text": "這盞燈籠要怎麼辦？", "default": "hang", "options": [
        {"id": "hang", "text": "掛回去", "target": "ch5_t_lantern_hang"},
        {"id": "take", "text": "帶著走", "target": "ch5_t_lantern_take"}]},), mode="animated")
    source.add("ch5_t_lantern_hang", "5.05", (("rin", "還是掛回去好了，不然掛燈的人回來會看不到路。"),), mode="animated")
    source.add("ch5_t_lantern_take", "5.05", (("rin", "借我一下，我等一下掛回來。"),), mode="animated")
    source.add("ch5_t_lantern_count", "5.08", (("rin", "五道一組，八組……剛好四十。"),), mode="animated")
    # 後巷追逐（data/encounters/ch5_haul.json）裡的兩句。
    source.add("ch5_b_lantern_lit", "5.05", (("rin", "那不是剛剛掛在後門的燈籠嗎？"),), mode="bubbles")
    source.add("ch5_b_lantern_out", "5.05", (("rin", "燈一吹掉，他就站著不動了。"),), mode="bubbles")
    source.add("ch5_t_lantern_after_take", "5.08", (("rin", "他知道是我拿的……"),), mode="animated")
    source.add(OLD_K_TALK, "5.08", (
        ("old_k", "那盞是必安的喔。"),
        ("rin", "我跟他借的。"),
        ("old_k", "他有說好嗎？"),
        ("rin", "他又不講話。"),
        ("old_k", "他沒有跟妳拿回去，就是說好了喔。")), when=all_of(flag(EXPLAINED), item(LANTERN)), mode="animated")
    dispatch[old_k].insert(0, OLD_K_TALK)
