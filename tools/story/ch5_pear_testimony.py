"""Compile the owned testimony and the optional evidence review in scene 5.03."""

from ch1_closure import Binding, Option, Quest, QuestStep, all_of, flag, grant, negate, set_flag
from ch5_revival_route import LEDGER_COMPARED

DATES = "ch5_pear_dates_confirmed"
DOCUMENT = "ch5_pear_shift_dates"
RECORD = "ch5_t_pear_record_dates"


def add_pear_testimony(source, dispatch, chapter):
    source.bindings["pear"] = Binding("npc", chapter, "res://data/npcs/ch5_pear.tres")
    source.documents[DOCUMENT] = {
        "name": "阿梨抄下的交班日期",
        "description": "杯墊背面的店章，每個月都蓋在同一天。",
        "body": "阿梨把杯墊背面的店章抄了下來，連續好幾個月都蓋在同一天。穿灰外套的人每次都帶現金，把收條壓在杯子底下。阿梨只有日期，原帳上付錢的人還是空的。",
        "icon": "doc_stub",
        "source_actor": "ch5_pear",
    }
    ready = all_of(flag(LEDGER_COMPARED), negate(flag(DATES)))
    dispatch["pear"] = ["ch5_t_pear_review_offer", "ch5_t_pear_question", "ch5_t_pear_wait"]
    source.add("ch5_t_pear_wait", "5.03", (
        ("ali", "妳先把家裡那兩張對完，我幫妳找日期。"),
    ), when=negate(flag(LEDGER_COMPARED)), mode="animated")
    source.add("ch5_t_pear_question", "5.03", (
        ("rin", "有個穿灰外套的人，會來妳這裡嗎？"),
        ("ali", "每個月都來。交班表我都留著，妳先坐，我拿給妳看。"),
    ), when=ready, options=(
        Option("check_dates", "看阿梨留的交班表", RECORD, "看完抄進帳冊。"),
        Option("leave", "先離開", None, "可以隨時回來問。"),
    ), cancel_choice_on_back=True)
    source.add(RECORD, "5.03", (
        ("ali", "妳看杯墊背面，都有蓋章。每個月同一天，他帶現金來。"),
        ("ali", "他就坐那裡，收條壓杯子底下，等人來蓋章。……旁邊那個杯子別拿，鷺姐的。"),
        ("rin", "……嗯。他有說是誰叫他來的嗎？"),
        ("ali", "他不聊天的。可是他每次都從妳家後面那條巷子過來。"),
    ), when=ready, mode="animated", completion=(grant(DOCUMENT), set_flag(DATES)),
       cancel_on_skip=True)
    _review(source)
    source.quests.append(Quest(
        "ch5_pear_testimony", "main", "到復原館找阿梨核對日期",
        "當舖的帳已核對。要追查原帳的搬運費，去復原館問阿梨。",
        "把阿梨留下的交班日期抄進帳冊。", DATES,
        (QuestStep("到復原館吧台問阿梨灰衣人領款的日期。", DATES, "pear"),),
        visible_flags=(LEDGER_COMPARED,), completion_requires_steps=True,
    ))


def _review(source):
    confirmed = all_of(flag(LEDGER_COMPARED), flag(DATES))
    source.add("ch5_t_pear_review_offer", "5.03", (
        ("ali", "妳都抄好了嗎？要再看一次也可以，我不會趕妳。"),
    ), when=confirmed, options=(
        Option("review", "把手上的單據再看一遍", "ch5_t_pear_review", "三張放在一起看。"),
        Option("leave", "先離開", None, "日期都抄在帳冊裡了。"),
    ), reference_items=(DOCUMENT,), cancel_choice_on_back=True)
    evidence = (
        ("receipt", "看店裡的收條", "看看收條上寫了什麼。",
         "這是搬運費。……沒有寫是誰收的。"),
        ("dates", "看阿梨的交班日期", "看看蓋章的日期。",
         "每次都是他來。……是誰拿錢給他的？"),
        ("ledger", "看舊帳裡的搬運費", "看看原帳留下的記號。",
         "付錢的人是誰，還是沒有寫。……老K會不會知道？"),
    )
    options = []
    for short_id, text, explanation, line in evidence:
        scene = f"ch5_t_pear_review_{short_id}"
        options.append(Option(short_id, text, scene, explanation))
        source.add(scene, "5.03", (("rin", line),), when=confirmed, mode="animated")
    source.add("ch5_t_pear_review", "5.03", (
        ("rin", "一共三張。要先看哪一張？"),
    ), when=confirmed, options=(*options, Option("leave", "收起帳冊", None, "之後可以再看。")),
        reference_items=(DOCUMENT,), cancel_choice_on_back=True)
