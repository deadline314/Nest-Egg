"""Optional ward visit and Linden’s consent to read the witness names."""
from ch1_closure import Option, all_of, flag, grant, negate, set_flag

WITNESS_NOTE = "ch4_linden_witness_note"
WITNESS_NOTED = "ch4_linden_witnesses_noted"
WARD_SCARF = "ch4_b_ward_scarf"
SCARF_SEEN = "ch4_ward_scarf_seen"     # 第六章查名冊時認得出這個床號（NE-574）


def add_ward_letter(source, dispatch, consent: str, collected: str):
    source.speakers["ward_letter"] = {"name": "凜讀信", "name_ja": "手紙を読む凛", "name_en": "Rin, Reading Aloud",
                        "color": "#e2d5b8", "portrait": "res://art/portraits/rin.png"}
    source.documents[WITNESS_NOTE] = {
        "name": "棠同意抄下的名單", "icon": "doc_stub", "source_actor": "ch4_cabinet",
        "description": "信裡提到可以去問的四個地方。棠說可以抄，凜就抄下來了。",
        "body": "市集可以問榕伯，復原館可以問阿梨。當舖可以問老K，病房可以問那天幫棠辦入院的護理員。信還在棠那裡。",
    }

    available = all_of(flag(consent), flag(collected))
    unrecorded = all_of(flag(consent), flag(collected), negate(flag(WITNESS_NOTED)))
    source.add("ch4_t_ask_linden_letter", "15", (
        ("rin", "這封信是寫給妳的。妳要自己看，還是我念給妳聽？"),
        ("linden", "妳念給我聽好了。不過太長我會累，妳念裡面的人名就好。"),
    ), when=available, options=(
        Option("read_aloud", "只念信裡的四個人。", "ch4_t_read_linden_letter", "只念她說可以的。"),
        Option("leave", "先讓棠收著信。", None, "下次可以再問她。"),
    ), cancel_choice_on_back=True)
    source.add("ch4_t_read_linden_letter", "15", (
        ("ward_letter", "妳想知道我的事，就去市集找榕伯，他一定會說我翻過他的攤子。復原館有一個阿梨，她煮的湯很好喝。"),
        ("ward_letter", "當舖的老K嘴巴很硬，妳要多問他幾次。還有一個，是那天幫妳辦住院的護理員。"),
        ("ward_letter", "他們講的一定都不一樣，妳喜歡哪一個就信哪一個。"),
    ), when=available, options=(
        Option("note", "把四個地方抄進自己的筆記。", "ch4_t_note_linden_witnesses", "信留在棠的床頭櫃。", when=negate(flag(WITNESS_NOTED))),
        Option("leave", "把信放回棠伸手拿得到的地方。", None, "下次回病房還能再問。"),
    ), cancel_choice_on_back=True)
    source.add("ch4_t_note_linden_witnesses", "15", (
        ("rin", "我把信放在這裡，妳手伸過來就拿得到。"),
    ), when=unrecorded, mode="animated", cancel_on_skip=True,
               completion=(grant(WITNESS_NOTE), set_flag(WITNESS_NOTED)))

    dispatch["ward_scarf"] = [WARD_SCARF]
    source.add(WARD_SCARF, "15", (
        ("rin", "圍巾上面沒有名字，只有寫床號。"),
        ("rin", "……摸起來還溫溫的，剛剛應該有人拿過。"),
    ), mode="animated", completion=(set_flag(SCARF_SEEN),), repeats=True)
