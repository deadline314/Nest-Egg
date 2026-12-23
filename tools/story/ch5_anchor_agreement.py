"""5.08 separates Old K's explanation from the physical redemption clause."""

from ch1_closure import Binding, Option, Quest, QuestStep, all_of, flag, negate, say, set_flag
from ch5_agreement_layout import APPENDIX, CONFIRMED, OLD_K
import ch5_backup_trade
import ch5_flood_memory

EXPLAINED = "ch5_backup_trade_explained"
CLAUSE_READ = "ch5_redemption_clause_read"
CONSENT_STATUS = "ch5_memory_redemption_status"
AWAITING = "awaiting_personal_consent"
OFFER = "ch5_t_ask_backup_trade"
EXPLAIN = "ch5_t_explain_backup_trade"
SUMMARY = "ch5_t_summarize_backup_trade"
READ = "ch5_t_read_redemption_clause"

FACT = ("old_k", ch5_backup_trade.FACT)
DECISION = ("old_k", ch5_backup_trade.DECISION)
CLAUSE = (
    ("label", "沈望簽過的原條文寫著，契約一旦成立，不得中止。"),
    ("label", "讀去的記憶存放在天穹帳房。贖回須當事人與錨人同意。"),
    ("label", "贖回費用是 480,000 信用點。目前等待本人同意。"),
)


def _old_k(source, dispatch):
    ready = all_of(flag(ch5_flood_memory.SEEN), negate(flag(EXPLAINED)))
    dispatch[OLD_K] = ["ch5_t_backup_revisit", "ch5_t_backup_clause_hint", OFFER]
    source.add(OFFER, "5.08", (
        ("rin", "你那天晚上揹我回來，我看到了。"),
        ("old_k", "……妳看到了喔。"),
    ),
               when=ready, cancel_choice_on_back=True, options=(
                   Option("explain", "問他為什麼把備份給別人。", EXPLAIN, "聽老K怎麼說。"),
                   Option("summary", "只問他拿去換了什麼。", SUMMARY, "先弄清楚他跟葉講好的條件。"),
                   Option("leave", "先離開。", None, "可以再回樓梯旁找老K。"),
               ))
    # CH5-2「是我想付」（ST-71）：地下室錨椅旁的舞台演出，十句台詞照原順序；短版只有那兩句，同一個附頁特寫收尾
    source.add(EXPLAIN, "5.08", steps=ch5_backup_trade.explain_steps(say), when=ready, mode="animated",
               completion=(set_flag(EXPLAINED),), cancel_on_skip=True)
    source.add(SUMMARY, "5.08", steps=ch5_backup_trade.summary_steps(say), when=ready, mode="animated",
               completion=(set_flag(EXPLAINED),), cancel_on_skip=True)
    source.add("ch5_t_backup_clause_hint", "5.08", (
        ("old_k", "要怎麼拿回來，桌上那張紙有寫。妳自己拿去看。"),
    ), when=all_of(flag(EXPLAINED), negate(flag(CLAUSE_READ))), mode="animated")
    source.add("ch5_t_backup_revisit", "5.08", (
        ("rin", "上面說你忘掉的可以拿回來。……你想拿回來嗎？"), DECISION,
    ), when=flag(CLAUSE_READ), mode="animated")


def _appendix(source, dispatch):
    ready = all_of(flag(CONFIRMED), flag(EXPLAINED), negate(flag(CLAUSE_READ)))
    dispatch[APPENDIX] = ["ch5_t_redemption_revisit", READ, "ch5_t_redemption_ask_first", "ch5_t_redemption_chair_first"]
    source.add(READ, "5.08", CLAUSE, when=ready, mode="animated", cancel_on_skip=True,
               completion=(set_flag(CLAUSE_READ), set_flag(CONSENT_STATUS, AWAITING)))
    source.add("ch5_t_redemption_revisit", "5.08", CLAUSE, when=flag(CLAUSE_READ), mode="animated")
    source.add("ch5_t_redemption_ask_first", "5.08", (
        ("rin", "我要先問過他，我不想再偷看他的東西了。"),
    ), when=all_of(flag(CONFIRMED), negate(flag(EXPLAINED))), mode="animated")
    source.add("ch5_t_redemption_chair_first", "5.08", (
        ("rin", "那張椅子我還沒有看完。"),
    ), when=negate(flag(CONFIRMED)), mode="animated")


def install(source, dispatch, chapter):
    source.bindings[OLD_K] = Binding("npc", chapter, f"res://data/npcs/ch5_{OLD_K}.tres")
    source.bindings[APPENDIX] = Binding("object", chapter, f"res://data/npcs/ch5_{APPENDIX}.tres")
    _old_k(source, dispatch)
    _appendix(source, dispatch)
    source.quests.append(Quest(
        "ch5_anchor_agreement", "main", "看完那張記憶片，再去問老K",
        "錨椅是老K的。椅子旁邊留著一張記憶片，標籤寫著洪水那一夜。",
        "知道備份換了什麼，還有怎麼贖回來。", CLAUSE_READ,
        (QuestStep("到地下室右邊的讀片機，看洪水那一夜。", ch5_flood_memory.KNOWN, ch5_flood_memory.CHIP),
         QuestStep("到地下室樓梯旁邊，問老K備份的事。", EXPLAINED, OLD_K),
         QuestStep("看檯燈下那份記憶贖回附頁。", CLAUSE_READ, APPENDIX)),
        visible_flags=(CONFIRMED,), completion_requires_steps=True,
    ))
