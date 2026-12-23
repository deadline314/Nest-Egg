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
        ("ali", "妳先把家裡那兩張單子對完，我來幫妳找日期。"),
    ), when=negate(flag(LEDGER_COMPARED)), mode="animated")
    source.add("ch5_t_pear_question", "5.03", (
        ("rin", "有一個穿灰色外套的人，會來妳店裡嗎？"),
        ("ali", "會啊，他每個月都會來。妳先坐一下，交班表我都有留著，我去拿給妳看。"),
    ), when=ready, options=(
        Option("check_dates", "看阿梨留的交班表", RECORD, "看完抄進帳冊。"),
        Option("leave", "先離開", None, "可以隨時回來問。"),
    ), cancel_choice_on_back=True)
    source.add(RECORD, "5.03", (
        ("ali", "妳翻到杯墊背面看，每一張都有蓋章。他每個月都是同一天來，都帶現金。"),
        ("ali", "他都坐那個位子，把收條壓在杯子下面，等人來蓋章。……旁邊那個杯子妳先不要動，那是鷺姐的。"),
        ("rin", "……好。他有沒有講過是誰叫他來的？"),
        ("ali", "沒有，他都不跟我聊天的。可是我看他每次都是從妳家後面那條巷子走過來。"),
    ), when=ready, mode="animated", completion=(grant(DOCUMENT), set_flag(DATES)),
       cancel_on_skip=True)
    _review(source)
    source.quests.append(Quest(
        "ch5_pear_testimony", "main", "到復原館跟阿梨對日期",
        "當舖的帳看過了。原帳上的搬運費是誰付的，去復原館問阿梨。",
        "把阿梨留的日期抄進帳冊。", DATES,
        (QuestStep("到復原館吧台，問阿梨灰衣人是哪幾天來的。", DATES, "pear"),),
        visible_flags=(LEDGER_COMPARED,), completion_requires_steps=True,
    ))


def _review(source):
    confirmed = all_of(flag(LEDGER_COMPARED), flag(DATES))
    source.add("ch5_t_pear_review_offer", "5.03", (
        ("ali", "妳都抄好了嗎？妳想再看一次也可以，我還沒有要關門。"),
    ), when=confirmed, options=(
        Option("review", "把手上的單據再看一遍", "ch5_t_pear_review", "三張放在一起看。"),
        Option("leave", "先離開", None, "日期都抄在帳冊裡了。"),
    ), reference_items=(DOCUMENT,), cancel_choice_on_back=True)
    evidence = (
        ("receipt", "看店裡的收條", "看看收條上寫了什麼。",
         "這是搬運費的收條。……上面沒有寫是誰收的。"),
        ("dates", "看阿梨的交班日期", "看看蓋章的日期。",
         "每次來的都是同一個人。……那是誰拿錢給他的？"),
        ("ledger", "看舊帳裡的搬運費", "看看原帳留下的記號。",
         "這裡也沒有寫是誰付的錢。……老K會不會知道？"),
    )
    options = []
    for short_id, text, explanation, line in evidence:
        scene = f"ch5_t_pear_review_{short_id}"
        options.append(Option(short_id, text, scene, explanation))
        source.add(scene, "5.03", (("rin", line),), when=confirmed, mode="animated")
    source.add("ch5_t_pear_review", "5.03", (
        ("rin", "一共有三張，我要先看哪一張？"),
    ), when=confirmed, options=(*options, Option("leave", "收起帳冊", None, "之後可以再看。")),
        reference_items=(DOCUMENT,), cancel_choice_on_back=True)
