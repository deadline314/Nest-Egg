"""Production story and quest records for the factory roof."""

from ch1_closure import Option, Quest, QuestStep, all_of, flag, grant, item, negate, say, set_flag, transfer
from ch4_roof_layout import LEDGER_SAVED, MESSAGE_RECORDED, MIC_REQUESTED, ROOF_HEARD

MICROPHONE = "ch4_lamp_microphone"
DESTINATION = "ch4_lamp_bedside"


def install(source, dispatch):
    heard = flag(ROOF_HEARD)
    requested = flag(MIC_REQUESTED)
    recorded = flag(MESSAGE_RECORDED)
    ledger_saved = flag(LEDGER_SAVED)
    dispatch["roof_lantern"] = [
        "ch4_t_roof_transmission", "ch4_t_lamp_offer", "ch4_t_lamp_delivered_revisit", "ch4_t_lamp_route_reminder",
    ]
    source.add("ch4_t_roof_transmission", "16", (
        ("lamp", "欸，妳知道嗎？電話亭那句「歡迎回來」是我錄的，那時候我十二歲。"),
        ("rin", "……所以每次跟我說歡迎回來的，都是你啊。"),
        ("lamp", "他們每次都說明天就會換新的，講了好幾年都沒有換。……今天鷺姐那台，連那句都沒有播出來。"),
    ), when=all_of(ledger_saved, negate(heard)), mode="animated", cancel_on_skip=True,
        completion=(set_flag(ROOF_HEARD),))
    source.add("ch4_t_lamp_offer", "16", (
        ("rin", "你想要我做什麼，你就說啊。"),
        ("lamp", "如果妳還會去病房……可以幫我放一支話筒在我媽旁邊嗎？她每天聽到的，都還是我十二歲的聲音。"),
    ), when=all_of(heard, negate(requested)), mode="animated",
        cancel_choice_on_back=True, options=(
            Option("take", "帶話筒去病房。", "ch4_t_lamp_accept", "側窗床位在病房走廊的東邊。"),
            Option("later", "等下次回病房再帶去。", "ch4_t_lamp_later", "話筒可以先留在屋頂的收訊箱。"),
        ))
    source.add("ch4_t_lamp_accept", "16", (
        ("rin", "好，交給我。她是側窗那床對不對？"),
    ), when=all_of(heard, negate(requested)), mode="animated", cancel_on_skip=True,
        completion=(grant(MICROPHONE), set_flag(MIC_REQUESTED)))
    source.add("ch4_t_lamp_later", "16", (
        ("rin", "我今天要先把帳帶回家，下次再幫你拿話筒去。"),
    ), when=all_of(heard, negate(requested)))
    source.add("ch4_t_lamp_route_reminder", "16", (
        ("lamp", "我媽在走廊最東邊，靠側窗的那一床。妳到了再叫我，我先想一下要跟她講什麼。"),
    ), when=all_of(requested, negate(recorded)))
    source.add("ch4_t_lamp_delivered_revisit", "16", (
        ("lamp", "放在那邊就好了。謝謝妳，真的。"),
    ), when=recorded)

    dispatch["lamp_bedside"] = ["ch4_t_lamp_bedside_record", "ch4_t_lamp_bedside_revisit"]
    source.add("ch4_t_lamp_bedside_record", "16", steps=(
        dict(do="world_action", id="ch4_lamp_recorder_press"),
        say("rin", "弄好了，你可以跟她講話了。我先去走廊等。"),
        say("lamp", "媽，是我啦。……我今天有吃飯，妳不用擔心。明天我再跟妳講別的事。"),
    ), when=all_of(requested, item(MICROPHONE), negate(recorded)), mode="animated", silence_music=True,
        cancel_on_skip=True, completion=(transfer(MICROPHONE, DESTINATION), set_flag(MESSAGE_RECORDED)))
    source.add("ch4_t_lamp_bedside_revisit", "16", (
        ("lamp", "我剛剛好像看到她的手動了一下。……應該是我看錯了吧。"),
    ), when=recorded)

    source.quests.append(Quest(
        "ch4_roof_transmission", "main", "上屋頂聽燈現在的聲音",
        "辦公室的維修樓梯通到屋頂。那邊有天線，收得到燈的聲音。",
        "知道電話亭那段錄音是怎麼來的。", ROOF_HEARD,
        (QuestStep("上屋頂找天線旁的收訊箱。", ROOF_HEARD, "roof_lantern"),),
        visible_flags=(LEDGER_SAVED,),
    ))
    source.quests.append(Quest(
        "ch4_lamp_bedside", "side", "替燈把話筒帶到母親床邊",
        "燈想錄一段現在的聲音給媽媽。她睡在公用病房最東邊那張床。",
        "把燈的錄音留在床邊。", MESSAGE_RECORDED,
        (QuestStep("把話筒放到側窗的床邊，讓燈錄音。", MESSAGE_RECORDED, "lamp_bedside"),),
        visible_flags=(MIC_REQUESTED,),
    ))
