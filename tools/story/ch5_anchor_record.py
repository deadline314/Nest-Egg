"""Scene 5.06's independent sources, owned comparison and optional notebook."""

from ch1_closure import Binding, Option, Quest, QuestStep, all_of, any_of, flag, grant, item, negate, set_flag
from ch5_anchor_layout import POINTS
from ch5_stair_layout import COAT_KNOWN

OFFICE_COPY = "ch4_original_ledger_copy"
OFFICE_READ = "ch4_original_ledger_read"
COUNTERFOIL_CHECKED = "ch5_anchor_counterfoil_verified"
ANCHOR_CONFIRMED = "ch5_anchor_identity_confirmed"
ANCHOR_RECORD = "ch5_anchor_record"
COMPARE = "ch5_t_anchor_record"
CARROT_NOTE = "ch5_carrot_note_read"     # 讀過買菜那一頁：第六章看到紅蘿蔔時凜認得出來（NE-571）


def _counterfoil(source, dispatch):
    found = flag(COUNTERFOIL_CHECKED)
    known_coat = flag(COAT_KNOWN)
    dispatch["anchor_counterfoil"] = ["ch5_t_anchor_counterfoil_seen", "ch5_t_anchor_counterfoil_verification"]
    lines = (
        ("label", "這是當舖留下的搬運回單。第十七批次，送到復原終端。"),
        ("rin", "又是這個章。……我的名字寫這麼大，簽收的人就塗掉。"),
    )
    source.add("ch5_t_anchor_counterfoil_verification", "5.06", lines,
               when=all_of(known_coat, negate(found)), mode="animated",
               completion=(set_flag(COUNTERFOIL_CHECKED),), cancel_on_skip=True)
    source.add("ch5_t_anchor_counterfoil_seen", "5.06", lines,
               when=all_of(known_coat, found), mode="animated")


def _chair(source, dispatch):
    known_coat = flag(COAT_KNOWN)
    confirmed = flag(ANCHOR_CONFIRMED)
    carried = item(OFFICE_COPY)
    read = flag(OFFICE_READ)
    local = flag(COUNTERFOIL_CHECKED)
    verified = any_of(carried, read, local)
    pending = all_of(known_coat, negate(confirmed))
    ready = all_of(known_coat, negate(confirmed), verified)

    # The holder sees her actual document. Preview-only and local counterfoil
    # readers get their own provenance; neither path issues an old chapter item.
    variants = (
        ("copy", carried, "第十七批。跟舊廠那頁一樣，我的名字，旁邊塗黑。"),
        ("memory", all_of(negate(carried), read), "第十七批。舊廠那本也是這樣寫，我的名字，旁邊塗黑。"),
        ("local", all_of(negate(carried), negate(read), local), "回單寫第十七批，還有我的名字。……椅子上應該也有。"),
    )
    entries = ["ch5_t_anchor_revisit"]
    for key, condition, line in variants:
        name = f"ch5_t_anchor_compare_{key}"
        entries.append(name)
        source.add(name, "5.06", (
            ("rin", line),
            ("label", "座椅讀取板記著同一個批次。要核對座椅登記嗎？"),
        ), when=all_of(pending, condition), options=(
            Option("confirm", "核對第十七批的座椅登記", COMPARE, "核對後記進帳冊。"),
            Option("leave", "先離開", None, "座椅紀錄會留在原處。"),
        ), cancel_choice_on_back=True)
    entries.append("ch5_t_anchor_needs_record")
    dispatch["anchor_chair"] = entries
    source.add("ch5_t_anchor_needs_record", "5.06", (
        ("rin", "不知道要對哪一批。……左邊桌上有張搬運的單子。"),
    ), when=all_of(pending, negate(verified)), mode="animated")
    source.add(COMPARE, "5.06", (
        ("label", "第十七批次。登記錨人是老 K，受錨者是凜。"),
        ("rin", "……是老 K。"),
        ("rin", "……椅墊都坐凹了。"),
    ), when=ready, mode="animated", completion=(grant(ANCHOR_RECORD), set_flag(ANCHOR_CONFIRMED)),
        cancel_on_skip=True)
    source.add("ch5_t_anchor_revisit", "5.06", (
        ("label", "第十七批次的座椅登記已抄進凜的帳冊。椅子和頭盔都留在原位。"),
    ), when=confirmed, mode="animated")


def _notebook(source, dispatch):
    known_coat = flag(COAT_KNOWN)
    dispatch["life_notebook"] = ["ch5_t_anchor_life_notebook"]
    pages = (
        ("carrots", "翻看買菜那一頁", "讀桌上筆記的第一頁。", ("label", "她不吃紅蘿蔔。下次買菜記得避開。")),
        ("shoes", "翻看第一天那一頁", "讀桌上筆記的第二頁。", ("label", "她第一天來，把鞋脫在門外，擺得像要被檢查。")),
        ("blank", "翻到最後一頁", "讀桌上筆記的末頁。", ("rin", "最後一頁……空的。")),
    )
    options = []
    for ident, title, explanation, line in pages:
        target = f"ch5_t_anchor_life_{ident}"
        options.append(Option(ident, title, target, explanation))
        source.add(target, "5.06", (line,), when=known_coat, mode="animated",
                   completion=(set_flag(CARROT_NOTE),) if ident == "carrots" else ())
    source.add("ch5_t_anchor_life_notebook", "5.06", (
        ("rin", "是他的字。……在寫我？"),
    ), when=known_coat, options=(*options, Option("leave", "先闔上筆記", None, "還可以回來翻讀。")),
        cancel_choice_on_back=True)


def install(source, dispatch, chapter):
    for name in POINTS:
        source.bindings[name] = Binding("object", chapter, f"res://data/npcs/ch5_{name}.tres")
    source.documents[ANCHOR_RECORD] = {
        "name": "錨椅登記",
        "description": "座椅登記老 K 為錨人，凜為受錨者。",
        "body": "座椅讀取板記著第十七批次，老 K 為登記錨人，凜為受錨者。這一頁抄自座椅讀取板。舊廠原帳的遮蔽欄位照樣保留。",
        "icon": "doc_stub",
        "source_actor": "ch5_anchor_chair",
    }
    _counterfoil(source, dispatch)
    _chair(source, dispatch)
    _notebook(source, dispatch)
    source.quests.append(Quest(
        "ch5_anchor_chair_record", "main", "到地下室核對錨椅登記",
        "必安的衣領留著收件章。地下室有搬運回單和同批次的座椅記錄。",
        "把第十七批次的座椅登記抄進帳冊。", ANCHOR_CONFIRMED,
        (QuestStep("到地下室的錨椅旁核對第十七批次。", ANCHOR_CONFIRMED, "anchor_chair"),),
        visible_flags=(COAT_KNOWN,), completion_requires_steps=True,
    ))
