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
        ("lamp", "欸，妳知道電話亭那句「歡迎回來」，是我錄的嗎？十二歲的時候。"),
        ("rin", "……每次都是你啊。"),
        ("lamp", "他們說新的明天就換。講了好幾年了，都是明天。……今天鷺姐那台，連播都沒播。"),
    ), when=all_of(ledger_saved, negate(heard)), mode="animated", cancel_on_skip=True,
        completion=(set_flag(ROOF_HEARD),))
    source.add("ch4_t_lamp_offer", "16", (
        ("rin", "你要我做什麼，講啊。"),
        ("lamp", "妳要是還會去病房……可以幫我放個話筒在我媽旁邊嗎？她聽到的一直是十二歲那個。"),
    ), when=all_of(heard, negate(requested)), mode="animated",
        cancel_choice_on_back=True, options=(
            Option("take", "帶話筒去病房。", "ch4_t_lamp_accept", "側窗床位在病房走廊的東邊。"),
            Option("later", "等下次回病房再帶去。", "ch4_t_lamp_later", "話筒可以先留在屋頂的收訊箱。"),
        ))
    source.add("ch4_t_lamp_accept", "16", (
        ("rin", "交給我。是側窗那床，對吧？"),
    ), when=all_of(heard, negate(requested)), mode="animated", cancel_on_skip=True,
        completion=(grant(MICROPHONE), set_flag(MIC_REQUESTED)))
    source.add("ch4_t_lamp_later", "16", (
        ("rin", "今天先把帳帶回家，話筒我下次再帶去。"),
    ), when=all_of(heard, negate(requested)))
    source.add("ch4_t_lamp_route_reminder", "16", (
        ("lamp", "我媽在走廊最東邊，側窗那床。到了叫我，我先想一下要講什麼。"),
    ), when=all_of(requested, negate(recorded)))
    source.add("ch4_t_lamp_delivered_revisit", "16", (
        ("lamp", "放在那裡就好。謝謝妳。"),
    ), when=recorded)

    dispatch["lamp_bedside"] = ["ch4_t_lamp_bedside_record", "ch4_t_lamp_bedside_revisit"]
    source.add("ch4_t_lamp_bedside_record", "16", steps=(
        dict(do="world_action", id="ch4_lamp_recorder_press"),
        say("rin", "好了，你可以講了。我先去走廊。"),
        say("lamp", "媽，是我。……我今天有吃飯。明天再跟妳講別的。"),
    ), when=all_of(requested, item(MICROPHONE), negate(recorded)), mode="animated", silence_music=True,
        cancel_on_skip=True, completion=(transfer(MICROPHONE, DESTINATION), set_flag(MESSAGE_RECORDED)))
    source.add("ch4_t_lamp_bedside_revisit", "16", (
        ("lamp", "她剛剛手動了一下。……是我看錯吧。"),
    ), when=recorded)

    source.quests.append(Quest(
        "ch4_roof_transmission", "main", "上屋頂聽燈現在的聲音",
        "原帳辦公室的維修樓梯通到舊廠屋頂，那裡的天線收得到燈的通訊。",
        "聽到電話亭那段舊錄音的來歷。", ROOF_HEARD,
        (QuestStep("上屋頂找天線旁的收訊箱。", ROOF_HEARD, "roof_lantern"),),
        visible_flags=(LEDGER_SAVED,),
    ))
    source.quests.append(Quest(
        "ch4_lamp_bedside", "side", "替燈把話筒帶到母親床邊",
        "燈想留下一段現在的聲音。公用病房最東邊的那張床，是他母親的床位。",
        "在側窗那張床邊留下燈的錄音。", MESSAGE_RECORDED,
        (QuestStep("把話筒放到病房的側窗床邊，讓燈錄下留言。", MESSAGE_RECORDED, "lamp_bedside"),),
        visible_flags=(MIC_REQUESTED,),
    ))
