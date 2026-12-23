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
        ("label", "這是當舖留底的搬運單，寫著第十七批次，送到復原終端。"),
        ("rin", "又是這個章。……我的名字就寫這麼大，簽收的人是誰就塗掉。"),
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
        ("copy", carried, "又是第十七批，跟舊廠那頁一樣。上面是我的名字，旁邊那格塗黑了。"),
        ("memory", all_of(negate(carried), read), "第十七批，我記得舊廠那本也是這樣。上面是我的名字，旁邊那格塗黑了。"),
        ("local", all_of(negate(carried), negate(read), local), "回單上寫的是第十七批，還有我的名字。……這張椅子上應該也有寫。"),
    )
    entries = ["ch5_t_anchor_revisit"]
    for key, condition, line in variants:
        name = f"ch5_t_anchor_compare_{key}"
        entries.append(name)
        source.add(name, "5.06", (
            ("rin", line),
            ("label", "椅子的讀取板上也是第十七批。要看登記嗎？"),
        ), when=all_of(pending, condition), options=(
            Option("confirm", "看第十七批是誰登記的", COMPARE, "看完記進帳冊。"),
            Option("leave", "先離開", None, "紀錄會留在這裡。"),
        ), cancel_choice_on_back=True)
    entries.append("ch5_t_anchor_needs_record")
    dispatch["anchor_chair"] = entries
    source.add("ch5_t_anchor_needs_record", "5.06", (
        ("rin", "我還不知道要對哪一批。……左邊桌上好像有一張搬運的單子。"),
    ), when=all_of(pending, negate(verified)), mode="animated")
    source.add(COMPARE, "5.06", (
        ("label", "第十七批次。登記錨人是老K，受錨者是凜。"),
        ("rin", "……是老K。"),
        ("rin", "……椅墊都坐凹了。"),
        ("label", "第一筆在旁邊的記憶片裡。七年前，洪水那一夜。"),
        ("rin", "那天的事我都不記得。右邊那台應該能讀。"),
    ), when=ready, mode="animated", completion=(grant(ANCHOR_RECORD), set_flag(ANCHOR_CONFIRMED)),
        cancel_on_skip=True)
    source.add("ch5_t_anchor_revisit", "5.06", (
        ("label", "第十七批的登記已經抄進帳冊。椅子和頭盔都沒動過。"),
    ), when=confirmed, mode="animated")


def _notebook(source, dispatch):
    known_coat = flag(COAT_KNOWN)
    dispatch["life_notebook"] = ["ch5_t_anchor_life_notebook"]
    pages = (
        ("carrots", "翻看買菜那一頁", "讀桌上筆記的第一頁。", ("label", "她不喜歡吃紅蘿蔔，下次不要買。")),
        ("shoes", "翻看第一天那一頁", "讀桌上筆記的第二頁。", ("label", "她第一天來的時候，把鞋子脫在門外面，排得整整齊齊，好像怕被人家罵。")),
        ("blank", "翻到最後一頁", "讀桌上筆記的末頁。", ("rin", "最後一頁……怎麼是空的。")),
    )
    options = []
    for ident, title, explanation, line in pages:
        target = f"ch5_t_anchor_life_{ident}"
        options.append(Option(ident, title, target, explanation))
        source.add(target, "5.06", (line,), when=known_coat, mode="animated",
                   completion=(set_flag(CARROT_NOTE),) if ident == "carrots" else ())
    source.add("ch5_t_anchor_life_notebook", "5.06", (
        ("rin", "這是老K的字。……他寫的都是我的事？"),
    ), when=known_coat, options=(*options, Option("leave", "先闔上筆記", None, "之後可以再來看。")),
        cancel_choice_on_back=True)


def install(source, dispatch, chapter):
    for name in POINTS:
        source.bindings[name] = Binding("object", chapter, f"res://data/npcs/ch5_{name}.tres")
    source.documents[ANCHOR_RECORD] = {
        "name": "錨椅登記",
        "description": "椅子登記的錨人是老K，受錨者是凜。",
        "body": "椅子的讀取板上寫著第十七批，錨人是老K，受錨者是凜。這一頁是照著讀取板抄的。舊廠原帳上，那個名字還是遮著的。",
        "icon": "doc_stub",
        "source_actor": "ch5_anchor_chair",
    }
    _counterfoil(source, dispatch)
    _chair(source, dispatch)
    _notebook(source, dispatch)
    source.quests.append(Quest(
        "ch5_anchor_chair_record", "main", "到地下室看錨椅的登記",
        "必安的衣領上有收件章。地下室有搬運單，還有同一批椅子的紀錄。",
        "把第十七批的登記抄進帳冊。", ANCHOR_CONFIRMED,
        (QuestStep("到地下室看錨椅上的第十七批登記。", ANCHOR_CONFIRMED, "anchor_chair"),),
        visible_flags=(COAT_KNOWN,), completion_requires_steps=True,
    ))
