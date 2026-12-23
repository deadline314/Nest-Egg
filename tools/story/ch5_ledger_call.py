"""The optional durable chapter-ending call through the actual street booth."""

import ch5_booth_call
from ch1_closure import Binding, Option, Quest, QuestStep, all_of, flag, negate, say, set_flag

OFFER_SETTLED = "ch5_ye_offer_declined"
CALL_REQUESTED = "ch5_ledger_broadcast_requested"
BOOTH = "paymaster_phone"
COMPLETE = "ch5_t_make_ledger_call"
INTRO = "ch5_t_offer_ledger_call"


def install(source, dispatch, chapter):
    source.bindings[BOOTH] = Binding("object", chapter, "res://data/npcs/ch5_paymaster_phone.tres")
    ready = all_of(flag(OFFER_SETTLED), negate(flag(CALL_REQUESTED)))
    dispatch[BOOTH] = ["ch5_t_ledger_call_revisit", INTRO, "ch5_t_ledger_call_wait"]
    source.add("ch5_t_ledger_call_wait", "5.11", (
        ("rin", "葉還在店裡，我先回去叫她走，再打電話給燈。"),
    ), when=negate(flag(OFFER_SETTLED)))
    source.add(INTRO, "5.11", (
        ("rin", "電話還可以打。……我要從哪裡開始講？"),
    ), when=ready, options=(
        Option("call", "把帳的事告訴燈。", COMPLETE, "問他怎麼讓大家看到帳本。"),
        Option("leave", "先離開電話亭。", None, "可以隨時回來打給燈。"),
    ), cancel_choice_on_back=True)
    # CH5-4 公開帳本（ST-71）：在電話亭巷的舞台上演，凜拿起話筒（tools/story/ch5_booth_call.py），台詞不變
    source.add(COMPLETE, "5.11", steps=ch5_booth_call.call_steps(say, (
        ("rin", "燈，那個人是老K，一直都是他在付。其他簽過名的人，他們知道要付的是什麼嗎？"),
        ("lamp", "好，鷺姐，我……啊，對不起。……凜，妳想要我做什麼？"),
        ("rin", "我要把這本帳給大家看。"),
    )), when=ready, mode="animated", cancel_on_skip=True, completion=(set_flag(CALL_REQUESTED),))
    source.add("ch5_t_ledger_call_revisit", "5.11", (
        ("lamp", "我在找可以播出去的地方了。帳本妳要帶在身上，不要弄丟。"),
    ), when=flag(CALL_REQUESTED), mode="animated")

    source.quests.append(Quest(
        "ch5_ledger_call", "main", "請燈準備公開帳本",
        "保密要約沒有簽。電話亭巷的電話還打得到燈那裡。",
        "燈開始想辦法讓大家看到帳本。", CALL_REQUESTED,
        (QuestStep("到電話亭巷打電話，把帳的事告訴燈。", CALL_REQUESTED, BOOTH),),
        visible_flags=(OFFER_SETTLED,),
    ))
