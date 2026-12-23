"""Office evidence and an optional factory recording for Hollow Shell."""

from ch1_closure import Option, Quest, QuestStep, all_of, flag, grant, item, negate, set_flag
from ch4_ledger_page import ledger_steps

LEDGER_DOCUMENT = "ch4_original_ledger_copy"
OFFICE_OPEN = "ch4_office_access"
WARD_SLIP = "ch4_ward_collection_slip"
LEDGER_READ = "ch4_original_ledger_read"
LEDGER_SAVED = "ch4_original_ledger_saved"


def add_office_evidence(source, dispatch):
    source.documents[LEDGER_DOCUMENT] = {
        "name": "舊廠原帳副本",
        "icon": "doc_stub",
        "description": "原帳上有凜的名字和耗損，另一個簽名被遮住了。",
        "body": (
            "第十七批的原帳上，受錨者寫著凜，錨人沒有寫名字。\n"
            "到現在復原了 {run_restorations} 次。\n"
            "原帳當時寫的耗損是 91%。"
        ),
        "source_actor": "ch4_original_ledger",
        "show_run_restorations": True,
    }
    dispatch["original_ledger"] = [
        "ch4_t_ledger_revisit", "ch4_t_ledger_read_again",
        "ch4_t_ledger_check", "ch4_t_ledger_needs_slip",
    ]
    can_read = all_of(flag(OFFICE_OPEN), item(WARD_SLIP))
    source.add("ch4_t_ledger_check", "12", (
        ("rin", "第十七批。……就是這一本了。"),
        ("lamp", "取件聯上面有寫頁碼。……沒關係，妳慢慢找。"),
    ), when=all_of(can_read, negate(flag(LEDGER_READ))), options=(
        Option("compare", "對照取件聯，翻開原帳。", "ch4_t_ledger_page", "找同一批的紀錄。"),
        Option("leave", "我想先去看看旁邊的檔案。", None, "取件聯會留在背包。"),
    ), cancel_choice_on_back=True)
    source.add("ch4_t_ledger_needs_slip", "12", (
        ("rin", "沒有取件聯，我不知道要看哪一頁。"),
    ), when=all_of(flag(OFFICE_OPEN), negate(item(WARD_SLIP))))
    # CH4-3 後半：辦公室遠景與帳本特寫（ST-70，ch4_ledger_page）
    source.add("ch4_t_ledger_page", "12", steps=ledger_steps(),
               when=all_of(can_read, negate(flag(LEDGER_READ))), mode="animated", completion=(set_flag(LEDGER_READ),))
    source.add("ch4_t_ledger_read_again", "12", (
        ("rin", "我一直以為那是保單付的。"),
    ), when=all_of(can_read, flag(LEDGER_READ), negate(flag(LEDGER_SAVED))), options=(
        Option("save", "把原帳的這一頁存下來。", "ch4_t_ledger_saved", "原帳留在桌上，背包多一份副本。"),
        Option("leave", "先把原帳闔上。", None, "還可以回來保存這一頁。"),
    ), cancel_choice_on_back=True)
    source.add("ch4_t_ledger_saved", "12", (
        ("rin", "塗黑的地方也要一起印。這一頁我全部都要。"),
    ), when=all_of(can_read, flag(LEDGER_READ), negate(flag(LEDGER_SAVED))),
       mode="animated", completion=(grant(LEDGER_DOCUMENT, "original_ledger"), set_flag(LEDGER_SAVED)))
    source.add("ch4_t_ledger_revisit", "12", (
        ("rin", "我拿去燈下面看，還是看不出來是誰的名字。"),
    ), when=all_of(flag(OFFICE_OPEN), flag(LEDGER_SAVED)))

    source.quests.append(Quest(
        "ch4_read_original_ledger", "main", "到辦公室抄一份原帳",
        "月報十七那一批的原帳還在舊廠房裡，可以拿病房的取件聯去對。",
        "拿到原帳的副本。", LEDGER_SAVED,
        (QuestStep("到工作臺對取件聯，看原帳。", LEDGER_READ, "original_ledger"),
         QuestStep("把這一頁抄下來。", LEDGER_SAVED, "original_ledger")),
        visible_flags=(OFFICE_OPEN,), completion_requires_steps=True,
    ))
