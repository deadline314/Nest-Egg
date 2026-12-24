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
UMBRELLA_HEARD = "ch3_umbrella_girl_heard"
JIA_BOWL = "ch3_jia_bowl"
DEFAULTS = {AWAKE: False, SERVED: False, SHARED: False, "ch3_meal_bowls": "unset", FULLEST: "unset"}
DOCUMENTS = {JIA_BOWL: {
    "name": "老賈的午飯", "icon": "doc_stub", "description": "芷姐蓋好的一碗粥，要拿給門禁大廳的老賈。",
    "body": "碗上蓋了一個盤子，盤子上放著湯匙。芷姐說老賈在門禁大廳站門口，他自己不會過來拿。"}}
ASK = (
    ("zhi", "報表就在桌上，妳等一下自己看。可以先幫我一個忙嗎？早班的人還沒來，沒有人幫我送午飯。"),
    ("zhi", "粥我已經放在裡面的推車上了。妳看哪一扇窗的燈亮了，就盛一碗放在那裡。"),
    ("rin", "裡面有幾個人？"),
    ("zhi", "報表寫三個人，廚房就只給我三人份。妳自己進去看就知道了。"),
)
# 碗倒得最滿的那個人（手的樣子）-> 芷姐事後說的話
TOO_FULL = {
    "old": "妳有一碗裝太滿了，婆婆端不動，我等一下去餵她。",
    "iv": "手上貼膠布的那個先生，一次只吃得下半碗，吃不完的他都會藏在枕頭底下。",
    "young": "戴手環的小姐一吃就停不下來，等一下又要喊肚子痛。",
}

# 沒有哪一碗特別滿，也沒有動到她的便當（ST-88）
EVEN = "每一碗妳都盛得差不多欸。平常一定有人跑來跟我說，隔壁那碗比較多。"


def install(source, dispatch):
    access, reconciled, started, served = (flag(name) for name in ("ch3_clinic_access", "ch3_report_reconciled", STARTED, SERVED))
    waiting = all_of(access, negate(reconciled))
    dispatch["zhi"][2:2] = ["ch3_t_c05_lunch_ask", "ch3_t_c08_result", "ch3_t_c05_lunch_wait"]
    # 換版以前就拿到核閱號的存檔：芷姐在櫃檯再請凜幫忙一次。
    source.add("ch3_t_c05_lunch_ask", "C05", (("zhi", "妳還在啊？來得正好。"), *ASK), when=all_of(waiting, negate(started)),
               mode="animated", completion=(set_flag(STARTED),))
    source.add("ch3_t_c05_lunch_wait", "C05", (("zhi", "妳看燈還亮著，還有人在等飯吃。"),), when=all_of(waiting, started, negate(served)))
    source.add("ch3_b_meal_start", "C05", (("zhi", "粥就只有這一鍋，一碗要盛多少，妳自己看著辦。"),), mode="bubbles")
    source.add("ch3_b_meal_fourth", "C05", (("rin", "這是第四個人了。"), ("zhi", "只有三個人，那是報表寫的。")), mode="bubbles")
    source.add("ch3_b_meal_empty", "C05", (("rin", "粥已經沒有了，可是還有人沒吃到。"),), mode="bubbles")
    source.add("ch3_b_meal_lunch", "C05", (("zhi", "我的便當拿去分給他們，我晚一點再吃就好。"),), mode="bubbles")
    source.add("ch3_b_meal_gives", "C05", (("rin", "她把碗推回來給我，說她吃不完。"),), mode="bubbles")
    source.add("ch3_b_meal_keeps", "C05", (("rin", "他把碗抱得緊緊的，不想分給別人。"),), mode="bubbles")
    source.add("ch3_b_meal_nobody", "C05", (("rin", "這扇窗沒有人來拿。"), ("zhi", "那是老賈的，他在外面顧門口。妳先幫他盛一碗。")), mode="bubbles")

    # 上一章接回來的時候，小薇認不出自己的黃傘；父女後來到過診所（C03 的回執），遇到他們的是芷姐（ST-88）
    source.add("ch3_t_c08_umbrella", "C08", (
        ("zhi", "昨天有個小女孩來，問我她手上那把黃傘是誰的。她爸爸一直說，那是妳的啊。"),
    ), when=all_of(reconciled, flag("yong_revival_done"), flag("xiaowei_yellow_umbrella_recognized", False), negate(flag(UMBRELLA_HEARD))),
               mode="animated", completion=(set_flag(UMBRELLA_HEARD),))

    pause = {"do": "wait", "time": 0.35}
    said = [{"do": "branch", "when": {"flag": FULLEST, "equals": who}, "steps": [say("zhi", text)]} for who, text in TOO_FULL.items()]
    said.append({"do": "branch", "when": all_of(flag(FULLEST, "none"), negate(flag(SHARED))), "steps": [say("zhi", EVEN)]})
    source.add("ch3_t_c08_result", "C08", steps=[
        say("rin", "飯都送完了，裡面一共有十一個人。"),
        {"do": "branch", "when": {"flag": SHARED, "equals": True}, "steps": [
            say("rin", "對不起，妳的便當也被我分完了。"), say("zhi", "沒關係啦，我本來就沒什麼胃口。")]},
        pause,
        *said,
        pause,
        say("zhi", "報表說另外那八個都轉走了，可是他們明明都還在這裡。我早上才幫其中一個人剪指甲。"),
        say("rin", "一百個人裡面明明有十一個，他們只寫三個。"),
        pause,
        say("zhi", "輪班表跟名冊都是我自己寫的，妳拿去。外面那張報表不是我寫的。"),
        say("lamp", "凜，三張都有了，這樣我們就可以去申請異議了。"),
        say("rin", "那我要拿去給誰？"),
        pause,
        say("label", "異議回執：公開報表寫3%，名冊追蹤的是11%，已要求發布單位回覆。"),
        say("zhi", "這張證給妳，妳從側門出去搭邊緣電梯，拿到上面的接待廊去交。"),
        say("zhi", "這碗是老賈的，我已經蓋好了。妳等一下經過門口，幫我拿給他。"),
        ], when=all_of(waiting, served), mode="animated", completion=(
            set_flag("ch3_public_report_taken"), set_flag("ch3_nursing_roster_taken"), set_flag("ch3_followup_register_taken"),
            set_flag("ch3_report_reconciled"), transaction("ch3.report_reconciled"),
            grant("ch3_report_p17"), grant("ch3_roster_n17"), grant("ch3_register_t17"),
            grant("ch3_petition_receipt"), grant("ch3_mezz_pass"), grant(JIA_BOWL)))
    source.add("ch3_t_c08_eleven", "C08", (("zhi", "我叫廚房明天送十一份過來，他們居然問我，怎麼突然多了八個人。"),),
               when=all_of(reconciled, served))
    dispatch["zhi"].insert(dispatch["zhi"].index("ch3_t_c08_zhi_revisit"), "ch3_t_c08_eleven")
    dispatch["zhi"].insert(dispatch["zhi"].index("ch3_t_c08_eleven"), "ch3_t_c08_umbrella")


def install_gatekeeper(source, dispatch, item):
    """停下工作架、老賈坐好之後，凜可以把那一碗放到他手上（可以不做）。"""
    dispatch["gatekeeper"].insert(1, "ch3_t_c12_meal")
    source.add("ch3_t_c12_meal", "C12", (
        ("rin", "這是你的午飯，芷姐叫我拿來的。還熱熱的，你快吃。"),
        ("janus", "不好意思，我現在在值班，不能吃東西。"),
        ("zhi", "老賈，你今天不用上班，先吃飯。"),
        ("janus", "……謝謝妳們。湯匙放在我右邊就好。"),
        ), when=all_of(flag("ch3_janus_aftercare_done"), item(JIA_BOWL), negate(flag(JIA_FED))), mode="animated",
        completion=(transfer(JIA_BOWL, "gatekeeper"), set_flag(JIA_FED)))


def quest():
    return Quest("ch3_reconcile", "main", "幫芷姐送午飯", "早班的護理員還沒到，芷姐一個人走不開。廚房照報表只給了三份粥。",
                 "異議回執和180信用點。", "ch3_report_reconciled", (
                     QuestStep("到裡面的走廊推餐車，燈亮的窗口都要送。", SERVED, "zhi_round"),
                     QuestStep("跟芷姐說午飯送完了。", "ch3_report_reconciled", "zhi_round")),
                 visible_flags=(STARTED,), completion_requires_steps=True)
