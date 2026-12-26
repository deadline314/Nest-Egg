"""帳房開打之前看得到、聽得到、拿得到的東西，與連輸三次後老K的話（NE-607）。

都只是那個地方本來就有的事：門口兩個人聊阿勇的帳本、桌上那道溝、壓在榕伯錶盒底下的單子。沒有人說裡面會怎麼打，沒看也打得過。
位置在 tools/level/build_ch2.py 的前室；台詞由故事線寫（boss-yong-NE-607-lines、story-NE-614-ch2）。
"""
from __future__ import annotations

from ch1_closure import all_of, flag, grant, negate

SLIP = "ch2_paid_slip"
CHOICE = "ch2_slip_choice"            # 單子怎麼處理：unset／return／sell／keep
LOSSES = "ch2_yong_losses"            # 輸給阿勇幾次（章節的 cause_counters）
CAUSE = "yong_"                       # 他每一種傷害的來源名稱都這樣開頭
THIRD = 3
THIRD_LOSS = "ch2_s12_defeat_hint"
OPTIONS = (("return", "拿去還榕伯", "ch2_t_slip_return"), ("sell", "拿去給鷺", "ch2_t_slip_egret"), ("keep", "先帶在身上", "ch2_t_slip_keep"))
GUARDS = {
    "ledger_guard": {"name": "帳房門口的人", "name_en": "Ledger Office Guard", "name_ja": "帳場の見張り", "color": "#c0a080",
                     "portrait": "res://art/portraits/ch2_patroller.png"},
    "ledger_guard_b": {"name": "帳房門口的年輕人", "name_en": "Young Ledger Office Guard", "name_ja": "帳場の若い見張り", "color": "#9fb0c8",
                       "portrait": "res://art/portraits/resident.png"},
}
# 還不知道他是阿勇的時候（ST-90）：名字只寫看得到、聽得到的樣子。
STRANGERS = {
    "mover_front": {"name": "前面的人", "name_en": "Man in Front", "name_ja": "前の人", "color": "#c8b090",
                    "portrait": "res://art/portraits/night_worker.png"},
    "mover_back": {"name": "後面的人", "name_en": "Man Behind", "name_ja": "後ろの人", "color": "#9fb0c8",
                   "portrait": "res://art/portraits/resident.png"},
    "tea_customer": {"name": "客人", "name_en": "Customer", "name_ja": "客", "color": "#d46a4a", "portrait": "res://art/portraits/system.png"},
    "girl_voice": {"name": "小女孩的聲音", "name_en": "Little Girl's Voice", "name_ja": "女の子の声", "color": "#f4e07a",
                   "portrait": "res://art/portraits/system.png"},
    "man_voice": {"name": "男人的聲音", "name_en": "Man's Voice", "name_ja": "男の声", "color": "#d46a4a", "portrait": "res://art/portraits/system.png"},
}
FLAG_DEFAULTS = {CHOICE: "unset", LOSSES: 0,
                 # 單子在誰手上、誰提過了（NE-614，game/level/slip_loop.gd 寫）。
                 "ch2_slip_returned": False, "ch2_slip_lent": False, "ch2_slip_for_egret": False, "ch2_slip_door_shown": False,
                 "ch2_slip_banyan_asked": False, "ch2_slip_vig_seen": False}
RESPAWN = [{"scene": THIRD_LOSS, "min_deaths": THIRD, "counter": LOSSES, "when": negate(flag("ch2_yong_subdued"))}]


def add_slip(source) -> None:
    """早上顧完櫃台：錶盒底下掉出來的單子，在櫃台上攤平看完，決定還榕伯、拿給鷺還是帶著（旗標由 game/level/slip_loop.gd 寫）。"""
    source.documents[SLIP] = {
        "name": "寫著「清」的單子", "icon": "doc_paid_slip", "description": "壓在榕伯錶盒底下的單子，紙邊都磨毛了。",
        "source_actor": "ch2_old_k",
        "body": "榕借了三百塊，十月十四日已經全部還完。最下面用粗筆寫了一個「清」，旁邊簽著「勇」。"}
    source.add("ch2_t_slip_found", "S01", (
        ("rin", "錶盒底下墊著一張紙。"),
        ("old_k", "這張不是我們家的當票喔。")),
        when=flag(CHOICE, "unset"), mode="animated", completion=(grant(SLIP),))
    # 以下在櫃台近看的畫面裡說（game/minigames/counter）：攤平了才念得到字，再決定要給誰。
    source.add("ch2_t_slip_look", "S01", (
        ("label", "借三百，三年前的十月還清。最下面用粗筆寫了一個「清」，旁邊簽著「勇」。"),
        ("rin", "這個「勇」是誰？"),
        ("old_k", "收帳的阿勇啊。妳看，他寫到紙都破了。"),
        ("old_k", "現在大家都用蓋章的，好久沒看到用寫的了喔。")), mode="animated")
    source.add("ch2_t_slip_return", "S01", (
        ("rin", "我拿去市集還他。"),
        ("old_k", "那妳順便幫我帶一包茶葉回來喔。")), mode="animated")
    source.add("ch2_t_slip_egret", "S01", (("old_k", "她在樓上泡茶了，快上去。"),), mode="animated")
    source.add("ch2_t_slip_keep", "S01", (
        ("rin", "我先帶著。"),
        ("old_k", "那個摺痕快斷掉了，妳不要塞口袋喔。")), mode="animated")
    source.add("ch2_t_slip_choice", "S01", steps=({"do": "choice", "text": "這張單子要怎麼辦？", "default": "keep", "options": [
        {"id": ident, "text": text, "target": target} for ident, text, target in OPTIONS]},), mode="animated")


def add_slip_after(source, dispatch) -> None:
    """單子離開櫃台以後：拿給鷺、還給榕伯、帶在身上，各有人說起它（NE-614）。東西換手與旗標在 game/level/slip_loop.gd。"""
    returning, selling, kept = (flag(CHOICE, value) for value in ("return", "sell", "keep"))
    given, lent = flag("ch2_slip_returned"), flag("ch2_slip_lent")
    asked, shown = "ch2_slip_banyan_asked", "ch2_slip_vig_seen"
    source.add("ch2_t_slip_sell", "S03", (
        ("rin", "這張妳要不要？上面有阿勇簽的名字。"),
        ("egret", "妳去哪裡翻出來的？借我用，我拿錢跟妳換。榕伯那邊我去講。"),
        ("rin", "這樣太少了吧。"),
        ("egret", "妳跟老頭子學壞了。……好啦，再加二十。")),
        when=all_of(selling, negate(lent)), mode="animated")
    source.add("ch2_t_slip_banyan_return", "S08", (
        ("banyan", "我就說少了一張紙。這張我壓在錶下面，壓了三年欸。"),
        ("rin", "阿勇以前還會自己寫喔？"),
        ("banyan", "會啊。那天他寫完，還順便幫我修那扇拉門，修到天都黑了。"),
        ("banyan", "就後面這扇，妳拉拉看，一根手指就推得動。"),
        ("rin", "……真的欸。"),
        ("banyan", "後面通到裝卸間，妳要走就走，門記得幫我帶上。")),
        when=all_of(returning, negate(given)), mode="animated")
    source.add("ch2_t_slip_banyan_sold", "S08", (
        ("banyan", "鷺跟我借了一張紙，說明天就還。她上次說明天，是好幾年前欸。"),
        ("rin", "那她後來有還嗎？"),
        ("banyan", "有啊，多還了我兩個茶壺。")),
        when=all_of(lent, negate(flag(asked))), mode="animated")
    source.add("ch2_t_slip_banyan_kept", "S08", (
        ("banyan", "我錶下面那張紙，是不是在妳那裡？"),
        ("rin", "在我這裡，我等一下要用。"),
        ("banyan", "那妳不要弄濕喔，我就只有那一張。")),
        when=all_of(kept, negate(flag(asked))), mode="animated")
    source.add("ch2_t_slip_vig", "S06", (
        ("vig", "這個字真有精神。可是簿子上沒有這一筆，我就沒辦法算您的。"),
        ("rin", "這是榕伯三年前還清的。"),
        ("vig", "那您請他明天帶著，來帳房排隊問問看。")),
        when=all_of(kept, flag("ch2_market_contact_done"), negate(flag(shown))), mode="animated")
    source.add("ch2_b_slip_doorman", "S11", (
        ("ledger_guard", "這是勇哥的字欸。……好啦，妳上去。"),),
        when=all_of(kept, negate(flag("ch2_yong_subdued"))), mode="bubbles")
    source.add("ch2_b_slip_yong_egret", "S12", (
        ("egret", "阿勇，這個字是不是你寫的？"),
        ("yong", "……妳從哪裡拿來的？")),
        mode="radio")
    source.add("ch2_t_slip_yong_after", "S13", (
        ("rin", "榕伯那扇拉門，現在一根手指就推得動。"),
        ("yong", "廢話，那個輪子是我自己車的。")),
        when=all_of(given, flag("ch2_original_ledger_taken")), mode="animated")
    dispatch["banyan"][:0] = ["ch2_t_slip_banyan_return", "ch2_t_slip_banyan_sold", "ch2_t_slip_banyan_kept"]
    dispatch["vig"].insert(1, "ch2_t_slip_vig")


def add_street_acts(source) -> None:
    """去帳房的路上先遇到三次（ST-90）；動作寫在 data/street_acts/ch2_*.json。"""
    source.speakers.update(STRANGERS)
    source.add("ch2_b_fridge_lift", "S05", (
        ("mover_front", "你那邊再抬高一點。"),
        ("mover_back", "我已經抬到胸口了欸。")), mode="bubbles")
    source.add("ch2_b_fridge_yong", "S05", (
        ("mover_front", "以前阿勇一個人就揹上去了，還可以一邊跟我聊天。"),
        ("mover_back", "那你叫他來啊。"),
        ("mover_front", "他現在幫人家收錢，沒有在搬家了。")), mode="bubbles")
    source.add("ch2_b_tea_change", "S08", (
        ("banyan", "一塊錢而已，你拿去啦。"),
        ("tea_customer", "不行，這樣我晚上會多一塊。")), mode="bubbles")
    source.add("ch2_b_tea_every_time", "S08", (("banyan", "你每次都這樣。"),), mode="bubbles")
    source.add("ch2_b_cord_out", "S11", (
        ("girl_voice", "爸爸，你的線又掉了。"),
        ("man_voice", "喔，好，我接回去。")), when=negate(flag("ch2_yong_subdued")), mode="bubbles")


def add_yong_hints(source, dispatch) -> None:
    source.speakers.update(GUARDS)
    add_street_acts(source)
    add_slip_after(source, dispatch)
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
