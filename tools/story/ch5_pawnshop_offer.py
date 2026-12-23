"""Scene 5.09 quotes the offer and records only Rin's deliberate decisions."""

from ch1_closure import Binding, Option, Quest, QuestStep, all_of, any_of, flag, item, negate, say, set_flag
from build_ch1_story import wait
from ch5_offer_layout import CLAUSE_READ, PAPERS, YE
import ch5_offer_counter

DECLINED = "ch5_ye_offer_declined"
ASKED = "ch5_ye_ahan_asked"
NAME_WITNESSED = "sq7_ye_name_seen"
HELD_TAPE = "ch3_ahan_tape"
REFUSE = "ch5_t_ye_decline"
ASK = "ch5_t_ye_ahan"

OFFER_LINES = (
    ("ye", "我們願意付妳四十八萬信用點。妳之後照常工作，帳本的事就不要再查了。"),
    ("rin", "剛好可以買一間晴岸的房子。……妳們連我想買房子都去查了。"),
    ("ye", "妳是我們最好的樣本，我們當然會查。文件就在桌上，妳簽好名，今天就可以領到錢。"),
)
REFUSAL = Option("refuse", "不簽這份保密要約", REFUSE, "帳本跟紀錄都留在自己手上。")
QUESTION = Option("ask_ahan", "問她手背上的名字", ASK, "問她阿翰是誰。")
LEAVE = Option("leave", "先離開", None, "可以再到工作桌找葉談。")
DECLINE_LINES = (
    ("rin", "妳拿回去吧。我家的人叫我不要亂簽名。"),
    ("ye", "我知道了，我會照實跟上面報告。"),
)
# CH5-3 同一個數字（ST-71）：要約與拒簽在當舖櫃台的舞台上演（tools/story/ch5_offer_counter.py），台詞與選項不變
OFFER_STEPS = ch5_offer_counter.offer_steps(say, OFFER_LINES)


def _negotiation(source, dispatch):
    entered = flag(CLAUSE_READ)
    closed = flag(DECLINED)
    known_name = any_of(flag(NAME_WITNESSED), item(HELD_TAPE))
    can_ask = all_of(entered, known_name, negate(flag(ASKED)))
    pending = all_of(entered, negate(closed))

    dispatch[YE] = ["ch5_t_ye_offer_with_ahan", "ch5_t_ye_offer",
                    "ch5_t_ye_revisit_with_ahan", "ch5_t_ye_revisit"]
    source.add("ch5_t_ye_offer_with_ahan", "5.09", steps=OFFER_STEPS,
               when=all_of(pending, can_ask), options=(REFUSAL, QUESTION, LEAVE),
               cancel_choice_on_back=True)
    source.add("ch5_t_ye_offer", "5.09", steps=OFFER_STEPS,
               when=pending, options=(REFUSAL, LEAVE), cancel_choice_on_back=True)
    source.add(REFUSE, "5.09", steps=ch5_offer_counter.decline_steps(say, DECLINE_LINES), when=pending, mode="animated", cancel_on_skip=True, completion=(set_flag(DECLINED),))
    source.add("ch5_t_ye_revisit_with_ahan", "5.09", (
        ("ye", "文件我已經收回來了。妳還有別的事嗎？"),
    ), when=all_of(closed, can_ask), options=(QUESTION, LEAVE), cancel_choice_on_back=True)
    source.add("ch5_t_ye_revisit", "5.09", (
        ("ye", "正本我已經收回來了。桌上那份是影本，妳可以留著。"),
    ), when=all_of(entered, closed), mode="animated")
    source.add(ASK, "5.09", steps=(
        say("rin", "妳手上寫的那個阿翰，是妳哥哥吧。"),
        wait(0.45),
        say("ye", "……對。我每天早上都要重寫一次，因為洗手就會洗掉。"),
    ), when=can_ask, mode="animated", cancel_on_skip=True, completion=(set_flag(ASKED),))


def _read_papers(source, dispatch):
    entrance = flag(CLAUSE_READ)
    quote = ("label", "保密要約上寫著 480,000 信用點，還沒簽名。")
    selection = flag("sq3_room_proposal_done")
    proposals = (
        ("morning", "剛好是早上有太陽那間的價錢。……我都還沒有問過他喜不喜歡。"),
        ("quiet", "剛好是很安靜那間的價錢。……我都還沒有問過他喜不喜歡。"),
        ("late", "剛好是下午有太陽那間的價錢。……我都還沒有問過他喜不喜歡。"),
    )
    entries = []
    for room, line in proposals:
        scene = f"ch5_t_ye_quote_{room}"
        entries.append(scene)
        source.add(scene, "5.09", (quote, ("rin", line)),
                   when=all_of(entrance, selection, flag("room_choice", room)), mode="animated")
    entries.append("ch5_t_ye_quote")
    dispatch[PAPERS] = entries
    source.add("ch5_t_ye_quote", "5.09", (quote,), when=entrance, mode="animated")


def install(source, dispatch, chapter):
    source.bindings[YE] = Binding("npc", chapter, f"res://data/npcs/ch5_{YE}.tres")
    source.bindings[PAPERS] = Binding("object", chapter, f"res://data/npcs/ch5_{PAPERS}.tres")
    _negotiation(source, dispatch)
    _read_papers(source, dispatch)
    source.quests.append(Quest(
        "ch5_ye_pawnshop_offer", "main", "回當舖聽葉開什麼條件",
        "贖回的條件看過了。葉在當舖，帶了一份保密要約，金額一模一樣。",
        "不簽的話，帳本要怎麼辦由凜自己決定。", DECLINED,
        (QuestStep("回當舖櫃台跟葉談完，不簽保密要約。", DECLINED, YE),),
        visible_flags=(CLAUSE_READ,), completion_requires_steps=True,
    ))
