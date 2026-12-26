"""老賈的鐵便當盒（NE-614 第三章）：從診所的櫃子上拿下來，在掛號櫃台上敲開蓋子，決定放回他桌上還是先帶著。

台詞由故事線寫（story-NE-614-ch3）。東西換手、旗標與敲蓋子的玩法在 game/level/lunchbox_loop.gd；沒拿也走得完主線。
"""
from __future__ import annotations

from ch1_closure import all_of, flag, grant, item, negate, set_flag

BOX = "ch3_iron_lunchbox"
TAKEN = "ch3_lunchbox_taken"
CHOICE = "ch3_lunchbox_choice"        # unset／return／keep
RETURNED = "ch3_lunchbox_returned"    # 放回他桌上了
PAWNED = "ch3_lunchbox_pawned"
ASKED = "ch3_lunchbox_pawn_asked"
FLAG_DEFAULTS = {TAKEN: False, CHOICE: "unset", RETURNED: False, PAWNED: False, ASKED: False}
OPTIONS = (("return", "放回他桌上", "ch3_t_lunchbox_return"), ("keep", "先帶在身上", "ch3_t_lunchbox_keep"))
DOCUMENT = {
    "name": "鐵便當盒", "icon": "doc_lunchbox", "description": "蓋子貼著「十二點」，裡面是空的。",
    "body": "蓋子內側貼著一張紙，用鉛筆寫滿了客人的名字。最後一行是芷姐，後面寫著「不用看證件」。"}


def install(source, dispatch, option) -> None:
    source.documents[BOX] = DOCUMENT
    source.add("ch3_t_lunchbox_shelf", "C04", (
        ("label", "架子最上層有一個鐵便當盒，積了一層灰，蓋子上貼著「十二點」。"),
        ("rin", "拿起來好重，結果裡面是空的。")),
        when=negate(flag(TAKEN)), mode="animated", completion=(grant(BOX), set_flag(TAKEN)))
    dispatch["jia_lunchbox"] = ["ch3_t_lunchbox_shelf"]
    # 以下四段在櫃台近看的畫面裡說（game/minigames/counter/lunchbox_counter.gd）：蓋子敲開了才看得到名字。
    source.add("ch3_t_lunchbox_open", "C04", (
        ("label", "蓋子裡面貼著一張紙，用鉛筆寫滿了名字。最後一行是芷姐，後面寫著「不用看證件」。"),), mode="animated")
    source.add("ch3_t_lunchbox_zhi", "C04", (
        ("rin", "這個便當盒是誰的？"),
        ("zhi", "老賈的。他以前十二點一到就下樓吃飯，客人排到門口他也照走。"),
        ("rin", "蓋子裡面都是名字。"),
        ("zhi", "他一邊吃一邊背。我的名字，他背了一個禮拜才會。")), mode="animated")
    source.add("ch3_t_lunchbox_choice", "C04", steps=({"do": "choice", "text": "這個便當盒要怎麼辦？", "default": "keep", "options": [
        {"id": ident, "text": text, "target": target} for ident, text, target in OPTIONS]},), mode="animated")
    source.add("ch3_t_lunchbox_return", "C04", (
        ("rin", "我等一下會經過，幫他放在桌上。"),
        ("zhi", "放右邊喔，他都用右手拿。")), mode="animated")
    source.add("ch3_t_lunchbox_keep", "C04", (
        ("rin", "這個先借我，它敲起來很大聲。"),
        ("zhi", "小心不要敲凹喔，以前誰碰這個，他都會生氣。")), mode="animated")
    source.add("ch3_t_lunchbox_desk", "C11", (("label", "桌子右邊有一圈淡淡的印子，便當盒放上去剛剛好。"),), mode="animated")
    source.add("ch3_b_lunch_noon_box", "C11", (("janus", "咦，今天已經有人幫我拿好了。"),), mode="radio")
    source.add("ch3_b_lunch_knock", "C11", (("janus", "不好意思，請問現在幾點了？"),), mode="radio")
    source.add("ch3_t_lunchbox_after", "C12", (
        ("janus", "不好意思，這個是哪位客人忘了拿？"),
        ("zhi", "那是你的啦，我幫你洗好了。"),
        ("janus", "這樣啊。……那請幫我放在右邊。")),
        when=flag(RETURNED), mode="animated")
    # 還帶在身上的話，晚飯後可以拿給老K。
    source.add("ch3_t_lunchbox_offer", "C22", (("old_k", "妳手上拿的那個是什麼？"),),
               when=all_of(item(BOX), flag(CHOICE, "keep"), negate(flag(ASKED))), options=(
                   option("pawn", "當給老K。", "ch3_t_lunchbox_pawn", "拿80信用點。"),
                   option("keep", "還是帶著。", None, "便當盒還在凜身上。")),
               mode="animated", completion=(set_flag(ASKED),))
    source.add("ch3_t_lunchbox_pawn", "C22", (
        ("old_k", "鐵的欸，這種現在都買不到了喔。"),
        ("rin", "夾層那邊顧門的老先生的。可以當多少？"),
        ("old_k", "那他明天中午要用什麼裝飯？"),
        ("rin", "……他們那邊有碗。"),
        ("old_k", "我先幫他收著，錢妳拿去。他想到要找的話，叫他來拿喔。")), mode="animated")
