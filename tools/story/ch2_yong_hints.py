"""帳房開打之前看得到、聽得到、拿得到的東西，與連輸三次後老K的話（NE-607）。

都只是那個地方本來就有的事：門口兩個人聊阿勇的帳本、桌上那道溝、壓在榕伯錶盒底下的單子。沒有人說裡面會怎麼打，沒看也打得過。
位置在 tools/level/build_ch2.py 的前室；台詞由故事線寫（boss-yong-NE-607-lines、story-NE-614-ch2）。
"""
from __future__ import annotations

from ch1_closure import flag, grant, negate, set_flag

SLIP = "ch2_paid_slip"
CHOICE = "ch2_slip_choice"            # 單子怎麼處理：unset／keep；拿去還、拿去給鷺由 NE-614 接上
LOSSES = "ch2_yong_losses"            # 輸給阿勇幾次（章節的 cause_counters）
CAUSE = "yong_"                       # 他每一種傷害的來源名稱都這樣開頭
THIRD = 3
THIRD_LOSS = "ch2_s12_defeat_hint"
GUARDS = {
    "ledger_guard": {"name": "帳房門口的人", "name_en": "Ledger Office Guard", "name_ja": "帳場の見張り", "color": "#c0a080",
                     "portrait": "res://art/portraits/ch2_patroller.png"},
    "ledger_guard_b": {"name": "帳房門口的年輕人", "name_en": "Young Ledger Office Guard", "name_ja": "帳場の若い見張り", "color": "#9fb0c8",
                       "portrait": "res://art/portraits/resident.png"},
}
FLAG_DEFAULTS = {CHOICE: "unset", LOSSES: 0}
RESPAWN = [{"scene": THIRD_LOSS, "min_deaths": THIRD, "counter": LOSSES, "when": negate(flag("ch2_yong_subdued"))}]


def add_slip(source) -> None:
    """早上顧完櫃台：錶盒底下掉出來的單子。看完就先帶在身上。"""
    source.documents[SLIP] = {
        "name": "寫著「清」的單子", "icon": "doc_paid_slip", "description": "壓在榕伯錶盒底下的單子，紙邊都磨毛了。",
        "source_actor": "ch2_old_k",
        "body": "榕借了三百塊，十月十四日已經全部還完。最下面用粗筆寫了一個「清」，旁邊簽著「勇」。"}
    source.add("ch2_t_slip_found", "S01", (
        ("rin", "錶盒底下墊著一張紙。"),
        ("old_k", "這張不是我們家的當票喔。"),
        ("label", "借三百，三年前的十月還清。最下面用粗筆寫了一個「清」，旁邊簽著「勇」。"),
        ("rin", "這個「勇」是誰？"),
        ("old_k", "收帳的阿勇啊。妳看，他寫到紙都破了。"),
        ("old_k", "現在大家都用蓋章的，好久沒看到用寫的了喔。"),
        ("rin", "我先帶著。"),
        ("old_k", "那個摺痕快斷掉了，妳不要塞口袋喔。")),
        when=flag(CHOICE, "unset"), mode="animated", completion=(grant(SLIP), set_flag(CHOICE, "keep")))


def add_yong_hints(source, dispatch) -> None:
    source.speakers.update(GUARDS)
    source.add("ch2_b_yong_guards_debt", "S11", (
        ("ledger_guard", "你走路看一下啦，剛剛差點撞到勇哥。"),
        ("ledger_guard_b", "我上次真的撞到他，他馬上翻開本子寫下來欸。"),
        ("ledger_guard", "撞一下也要寫？寫了要幹嘛？"),
        ("ledger_guard_b", "月底他走過來撞了我一下，再把那一行劃掉。")),
        when=negate(flag("ch2_yong_subdued")), mode="bubbles")
    source.add("ch2_b_yong_guards_plate", "S11", (
        ("ledger_guard", "勇哥又站在那塊亮燈的鐵板上算帳了，叫他吃飯都不理我。"),
        ("ledger_guard_b", "他算到一半你不要叫他啦，上次他整本從頭再算一次。"),
        ("ledger_guard", "那我先幫他把便當蓋起來好了。")),
        when=negate(flag("ch2_yong_subdued")), mode="bubbles")
    source.add("ch2_t_yong_notched_desk", "S11", (
        ("label", "桌面上有一道很深的溝，裡面卡著半截斷掉的鐵棍。"),
        ("rin", "拔不出來。……這是用多大的力氣打的啊。")), mode="animated")
    dispatch["notched_desk"] = ["ch2_t_yong_notched_desk"]
    source.add(THIRD_LOSS, "S12", (
        ("old_k", "阿勇那個人喔，誰欠他、他欠誰，每一筆都記得清清楚楚。"),
        ("old_k", "我幫他付過一碗麵，他隔天就拿錢來還，連加蛋的錢都沒少喔。")), mode="radio")
    source.add("ch2_b_slip_yong_kept", "S12", (
        ("yong", "……這張是我寫的。"),
        ("rin", "榕伯一直壓在手錶下面。"),
        ("yong", "他那扇門還會卡嗎？")), mode="bubbles")
