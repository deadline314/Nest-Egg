"""The optional paid service route and the opening of its return latch."""

from ch1_closure import Binding, Option, Quest, QuestStep, all_of, flag, grant, negate, set_flag, transaction, say

DECLINED_BUYOUT = "ch5_ye_offer_declined"
PAID = "ch5_gray_first_wage_paid"
UNLATCHED = "ch5_gray_return_unlatched"
RECEIPT = "ch5_gray_wage_receipt"
TRANSACTION = "ch5.gray_path.first_wage"
AMOUNT = 800
COUNTER = "gray_wage_notice"
LATCH = "gray_return_latch"
PAY = "ch5_t_pay_first_gray_wage"
INSUFFICIENT = "ch5_t_gray_wage_insufficient"


def install(source, dispatch, chapter):
    for name in (COUNTER, LATCH):
        source.bindings[name] = Binding("object", chapter, f"res://data/npcs/ch5_{name}.tres")
    source.transactions[TRANSACTION] = {
        "resource": "res://data/story_transactions/ch5_gray_first_wage.tres",
        "caller": "chapter5",
        "on_failure": {"insufficient_credits": INSUFFICIENT},
    }
    source.documents[RECEIPT] = {
        "name": "灰道第一期工錢收據",
        "description": "必安留下的交班單，第一期凜付清了。",
        "body": f"凜付了這一期的 {AMOUNT} 信用點。憑這張收據可以走當舖地下室到電話亭的通道。後面幾段另外算。",
        "icon": "doc_stub",
        "source_actor": "ch5_gray_wage_notice",
    }
    eligible = flag(DECLINED_BUYOUT)
    unpaid = all_of(eligible, negate(flag(PAID)))
    notice = "ch5_t_gray_wage_menu"
    dispatch[COUNTER] = ["ch5_t_gray_wage_paid", notice, "ch5_t_gray_wage_wait"]
    source.add("ch5_t_gray_wage_wait", "5.10",
               (("rin", "葉還在店裡等，我要先回去一趟。"),), when=negate(eligible))
    source.add(notice, "5.10", (
        ("label", f"這一期工錢是 {AMOUNT} 信用點。付清以後，可以從小桌旁邊走到電話亭巷。"),
        ("rin", "八百。……每次人家把我載回來，這個錢都是老K在付嗎？"),
    ), when=unpaid, options=(
        Option("pay", f"支付 {AMOUNT} 信用點。", PAY, "付清這一期，灰道的第一段會打開。"),
        Option("street", "先走上面的街。", None, "從港區街道走到電話亭巷。"),
    ), cancel_choice_on_back=True)
    source.add(PAY, "5.10", (
        ("rin", "這一期的錢我自己付，收據要寫我的名字。"),
    ), when=unpaid, mode="animated", cancel_on_skip=True,
        completion=(transaction(TRANSACTION), grant(RECEIPT), set_flag(PAID)))
    source.add(INSUFFICIENT, "5.10", (
        ("rin", "我錢不夠。……那我走上面那條路好了。"),
    ), when=unpaid, mode="animated")
    source.add("ch5_t_gray_wage_paid", "5.10", (
        ("label", "這一期付清了。裡面的回口要從小桌那邊拉開。"),
    ), when=flag(PAID), reference_items=(RECEIPT,), mode="animated")

    dispatch[LATCH] = ["ch5_t_gray_latch_open", "ch5_t_gray_latch_release"]
    source.add("ch5_t_gray_latch_release", "5.10", steps=(
        dict(do="world_action", id="ch5_gray_latch_press"),
        say("rin", "把這個扳下去，之後就可以從電話亭這邊走回來了。"),
    ), when=all_of(flag(PAID), negate(flag(UNLATCHED))), mode="animated", cancel_on_skip=True,
        completion=(set_flag(UNLATCHED),))
    source.add("ch5_t_gray_latch_open", "5.10", (
        ("rin", "從這裡回家比較快。"),
    ), when=flag(UNLATCHED), mode="animated")

    source.quests.append(Quest(
        "ch5_gray_first_wage", "side", "付灰道第一期的工錢",
        "地下室有一張交班單，要不要付都可以。不付就走上面的街去電話亭。",
        "從當舖地下室可以走灰道到電話亭。", UNLATCHED,
        (QuestStep("看地下室的交班單，決定要不要付。", PAID, COUNTER),
         QuestStep("到灰道的小桌旁邊，從裡面把回口打開。", UNLATCHED, LATCH)),
        visible_flags=(DECLINED_BUYOUT,), completion_requires_steps=True,
    ))
