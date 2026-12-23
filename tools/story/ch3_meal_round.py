"""C05～C08 三份飯，十一個人（NE-588；設計 DULL_BEATS 第二節）：早班還沒到，凜先幫芷姐送一趟午飯，再回來談報表。

玩法在 game/props/meal_round.gd，內容在 data/meal_round/clinic.json；每一碗幾勺由那裡記，這裡只有兩個人說的話與結果。
公開報表照舊攤在閱覽桌上，想看才看。送完去跟芷姐說一聲，名冊、輪班表、異議回執與夾層證由她交給凜。
"""
from __future__ import annotations

import json
from pathlib import Path

from ch1_closure import Quest, QuestStep, all_of, flag, grant, negate, say, set_flag, transaction, transfer

SPEC = json.loads((Path(__file__).resolve().parents[2] / "data/meal_round/clinic.json").read_text(encoding="utf-8"))
STARTED = "ch3_meal_started"
AWAKE = "ch3_meal_cart"
SERVED = "ch3_meal_served"
SHARED = "ch3_lunch_shared"
FULLEST = "ch3_meal_fullest"
JIA_FED = "ch3_jia_fed"
JIA_BOWL = "ch3_jia_bowl"
DEFAULTS = {AWAKE: False, SERVED: False, SHARED: False, "ch3_meal_bowls": "unset", FULLEST: "unset"}
DOCUMENTS = {JIA_BOWL: {
    "name": "老賈的午飯", "icon": "doc_stub", "description": "芷姐蓋好的一碗粥，要拿給門禁大廳的老賈。",
    "body": "碗上蓋了一個盤子，盤子上放著湯匙。芷姐說老賈在門禁大廳站門口，他自己不會過來拿。"}}
ASK = (
    ("zhi", "報表在桌上，妳自己看。不過妳先幫我一個忙，早班的人還沒到，午飯沒有人送。"),
    ("zhi", "粥已經放在裡面的推車上了。哪一扇窗的燈亮了，妳就盛一碗放上去。"),
    ("rin", "裡面有幾個人？"),
    ("zhi", "廚房照報表給我三份，妳去看就知道了。"),
)
# 碗倒得最滿的那個人（手的樣子）-> 芷姐事後說的話
TOO_FULL = {
    "old": "有個婆婆的碗妳倒得太滿了，她拿不動，我等一下要進去幫她端。",
    "iv": "手上貼膠布的那個，他一次只吃得下半碗，剩下的都會藏到枕頭底下。",
    "young": "戴手環的小姐妳給多少她都吃，等一下肚子又要痛了。",
}


def install(source, dispatch):
    access, reconciled, started, served = (flag(name) for name in ("ch3_clinic_access", "ch3_report_reconciled", STARTED, SERVED))
    waiting = all_of(access, negate(reconciled))
    dispatch["zhi"][2:2] = ["ch3_t_c05_lunch_ask", "ch3_t_c08_result", "ch3_t_c05_lunch_wait"]
    # 換版以前就拿到核閱號的存檔：芷姐在櫃檯再請凜幫忙一次。
    source.add("ch3_t_c05_lunch_ask", "C05", (("zhi", "妳還在啊，正好。"), *ASK), when=all_of(waiting, negate(started)),
               mode="animated", completion=(set_flag(STARTED),))
    source.add("ch3_t_c05_lunch_wait", "C05", (("zhi", "燈還亮著，就是還有人在等吃飯。"),), when=all_of(waiting, started, negate(served)))
    source.add("ch3_b_meal_start", "C05", (("zhi", "一碗要盛多少妳自己決定，粥就只有這一鍋。"),), mode="bubbles")
    source.add("ch3_b_meal_fourth", "C05", (("rin", "這是第四個人了。"), ("zhi", "三個人是報表寫的。")), mode="bubbles")
    source.add("ch3_b_meal_empty", "C05", (("rin", "粥沒有了，後面還有人在等。"),), mode="bubbles")
    source.add("ch3_b_meal_lunch", "C05", (("zhi", "把我的便當分給他們，我晚一點再吃。"),), mode="bubbles")
    source.add("ch3_b_meal_gives", "C05", (("rin", "她自己把碗推出來，說她吃不完。"),), mode="bubbles")
    source.add("ch3_b_meal_keeps", "C05", (("rin", "他把碗收回去了，他不想給。"),), mode="bubbles")
    source.add("ch3_b_meal_nobody", "C05", (("rin", "這一扇沒有人出來拿。"), ("zhi", "那碗是老賈的，他在外面站門口，妳先幫他盛。")), mode="bubbles")

    pause = {"do": "wait", "time": 0.35}
    said = [{"do": "branch", "when": {"flag": FULLEST, "equals": who}, "steps": [say("zhi", text)]} for who, text in TOO_FULL.items()]
    source.add("ch3_t_c08_result", "C08", steps=[
        say("rin", "我送完了，一共十一個人。"),
        {"do": "branch", "when": {"flag": SHARED, "equals": True}, "steps": [
            say("rin", "妳的便當被我分完了，對不起。"), say("zhi", "沒關係，我本來就吃不下。")]},
        pause,
        *said,
        pause,
        say("zhi", "報表上寫三個人，另外八個寫成已經轉走了。他們明明都還在這裡，我早上才幫其中一個剪指甲。"),
        say("rin", "一百個人裡面有十一個，他們只寫三個。"),
        pause,
        say("zhi", "輪班表跟名冊都是我寫的，妳拿去。外面那張不是。"),
        say("lamp", "凜，這樣就可以申請異議了，三張都有了。"),
        say("rin", "那要交給誰？"),
        pause,
        say("label", "異議回執：公開報表寫3%，名冊追蹤的是11%，已要求發布單位回覆。"),
        say("zhi", "妳拿這張證走側門，搭邊緣電梯，去上面的接待廊投。"),
        say("zhi", "老賈那碗我蓋好了，妳經過門口的時候幫我拿給他。"),
        ], when=all_of(waiting, served), mode="animated", completion=(
            set_flag("ch3_public_report_taken"), set_flag("ch3_nursing_roster_taken"), set_flag("ch3_followup_register_taken"),
            set_flag("ch3_report_reconciled"), transaction("ch3.report_reconciled"),
            grant("ch3_report_p17"), grant("ch3_roster_n17"), grant("ch3_register_t17"),
            grant("ch3_petition_receipt"), grant("ch3_mezz_pass"), grant(JIA_BOWL)))
    source.add("ch3_t_c08_eleven", "C08", (("zhi", "我打電話叫廚房明天送十一份過來，他們問我怎麼多了八個人。"),),
               when=all_of(reconciled, served))
    dispatch["zhi"].insert(dispatch["zhi"].index("ch3_t_c08_zhi_revisit"), "ch3_t_c08_eleven")


def install_gatekeeper(source, dispatch, item):
    """停下工作架、老賈坐好之後，凜可以把那一碗放到他手上（可以不做）。"""
    dispatch["gatekeeper"].insert(1, "ch3_t_c12_meal")
    source.add("ch3_t_c12_meal", "C12", (
        ("rin", "這是你的午飯，芷姐叫我拿給你的，還是熱的。"),
        ("janus", "不好意思，我在值班，不能吃東西。"),
        ("zhi", "老賈，你今天休息，先吃飯。"),
        ("janus", "……謝謝。湯匙幫我放右邊就好。"),
        ), when=all_of(flag("ch3_janus_aftercare_done"), item(JIA_BOWL), negate(flag(JIA_FED))), mode="animated",
        completion=(transfer(JIA_BOWL, "gatekeeper"), set_flag(JIA_FED)))


def quest():
    return Quest("ch3_reconcile", "main", "幫芷姐送午飯", "早班的護理員還沒到，芷姐一個人走不開。廚房照報表只給了三份粥。",
                 "異議回執與180信用點。", "ch3_report_reconciled", (
                     QuestStep("到裡面的走廊推餐車，燈亮的窗口都要送。", SERVED, "zhi_round"),
                     QuestStep("跟芷姐說午飯送完了。", "ch3_report_reconciled", "zhi_round")),
                 visible_flags=(STARTED,), completion_requires_steps=True)
