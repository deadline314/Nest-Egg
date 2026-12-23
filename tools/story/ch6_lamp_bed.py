"""6.11 燈母親的病床（NE-573，支線 SQ5）：問燈、問當班照護者、查灰道安養處，再自願轉床。

轉接過的存檔，芸的床位被收回；留線的存檔床還在，只讀出現況，沒有轉床。燈和芸都不入鏡：燈在電話那一頭，芸睡在簾子後面。
問過、照護者答應、查到床位、轉床各自保存。轉床付的是凜身上的信用點，扣款和新床位一起寫入；取消、錢不夠或存不進去都留在原處。
PAY 只扣款、不說話：扣成了才接燈說人接過去了（DONE，之後再打也是這一段）；錢不夠直接接 INSUFFICIENT，不拿起話筒。
價格 PRICE 是暫定的，依據在 design/13-story-v2/CH06_SECOND_HALF.md 第 6 題；台詞、收據和扣款都從這裡產生。
"""
from __future__ import annotations

from build_ch1_story import sfx, wait
from ch1_closure import Option, Quest, QuestStep, all_of, beats, flag, grant, negate, set_flag, transaction
from ch4_roof_story import MESSAGE_RECORDED
from ch6_control_station_story import RELAYED
from ch6_pawnshop_night import COUNTER_DONE
from ch6_ward_night import MOVED

ASKED = "ch6_lamp_bed_asked"            # 問過燈
AGREED = "ch6_lamp_bed_care_agreed"     # 當班照護者答應交接
FOUND = "ch6_lamp_bed_found"            # 灰道安養處有床、也查到價目
PHONE, CAREGIVER = "bed_phone", "bed_caregiver"
OFFER, PAY, DONE, INSUFFICIENT = "ch6_t_bed_offer", "ch6_t_bed_pay", "ch6_t_bed_moved", "ch6_t_bed_insufficient"
RECEIPT = "ch6_bed_transfer_receipt"
TRANSACTION = "ch6.lamp.bed_transfer"
TRANSACTION_FILE = "ch6_lamp_bed_transfer"
PRICE = 600
PRICE_LINE = ("label", f"轉床費用是 {PRICE} 信用點。")
TAKEN_LINES = (
    ("lamp", "他們說要把我媽的病床收走。……今天晚上，她要睡在哪裡？"),
    ("rin", "灰道那邊有一間安養處，我去幫你問。你先去吃點東西。"),
)
KEPT_LINES = (("lamp", "我媽的床還在啦，一樣在側窗那邊，線也沒有人去動。"),)
# 替燈送過話筒的存檔，他先講那支話筒。
TAKEN_SENT = ("lamp", "妳幫我放在我媽旁邊的話筒，剛剛突然沒有聲音，我還以為是線壞掉了。")
KEPT_SENT = ("lamp", "妳幫我放的那支話筒啊……我今天有跟她多講一點了。")
# 拿起、掛上話筒：音量和第五章電話亭的通話一樣。
PICK_UP = (sfx("phone_pickup", -18), wait(0.3))
HANG_UP = (sfx("phone_hangup", -22),)


def add_lamp_bed(source, dispatch) -> None:
    source.speakers["caregiver"] = {"name": "當班照護者", "name_en": "Caregiver on Duty", "name_ja": "当番の介護員", "color": "#a8d0c8",
                                    "portrait": "res://art/portraits/nurse.png"}
    source.transactions[TRANSACTION] = {"resource": f"res://data/story_transactions/{TRANSACTION_FILE}.tres", "caller": "chapter6", "on_failure": {"insufficient_credits": INSUFFICIENT}}
    source.documents[RECEIPT] = {
        "name": "轉床收據", "description": "燈的母親轉到灰道安養處的收據。",
        "body": f"凜付了 {PRICE} 信用點，把燈的母親芸轉到灰道安養處。床位今晚就可以睡。",
        "icon": "doc_stub", "source_actor": "ch6_bed_phone",
    }
    taken, asked, agreed, found, moved = flag(RELAYED), flag(ASKED), flag(AGREED), flag(FOUND), flag(MOVED)
    sent, kept, here = flag(MESSAGE_RECORDED), negate(taken), flag(COUNTER_DONE)
    dispatch[PHONE] = []

    def phone(ident, lines, when, **extra):
        # 選項是打電話之前的決定，付得出來才拿起話筒。
        steps = tuple(beats(*lines)) if "options" in extra else (*PICK_UP, *beats(*lines), *HANG_UP)
        source.add(ident, "6.11", steps=steps, when=when, mode=extra.pop("mode", "animated"), **extra)
        dispatch[PHONE].append(ident)

    for name, state, sent_line, lines in (("taken", taken, TAKEN_SENT, TAKEN_LINES), ("kept", kept, KEPT_SENT, KEPT_LINES)):
        phone(f"ch6_t_bed_ask_{name}_sent", (sent_line, *lines), all_of(here, negate(asked), state, sent), completion=(set_flag(ASKED),))
        phone(f"ch6_t_bed_ask_{name}", lines, all_of(here, negate(asked), state, negate(sent)), completion=(set_flag(ASKED),))
    phone("ch6_t_bed_search", (("rin", "請問是灰道安養處嗎？你們還有沒有空的床？……晚上會有人顧嗎？……那要多少錢？"), PRICE_LINE),
          all_of(asked, taken, negate(found)), completion=(set_flag(FOUND),))
    phone("ch6_t_bed_ask_caregiver", (("rin", "……等一下，我要先去問在這邊照顧她的人。"),),
          all_of(asked, taken, found, negate(agreed), negate(moved)))
    ready = all_of(asked, taken, found, agreed, negate(moved))
    phone(OFFER, (("label", "燈答應了，他母親也點了頭。照護者說今晚就能搬。"), PRICE_LINE), ready, mode="bubbles", options=(
        Option("pay", f"支付 {PRICE} 信用點。", PAY, "把燈的母親轉到灰道安養處。"),
        Option("later", "先不轉床。", None, "她先睡病房外面，有人顧。"),
    ), cancel_choice_on_back=True)
    phone(DONE, (("lamp", "安養處的人已經把我媽接過去了。……錢我一定會還給妳。"),), moved, reference_items=(RECEIPT,))
    phone("ch6_t_bed_kept_revisit", (("lamp", "她還在啦，我剛剛才問過。妳快回去陪老K。"),), all_of(asked, kept))
    source.add(PAY, "6.11", steps=(wait(0.2),), when=ready, mode="animated",
               completion=(transaction(TRANSACTION), grant(RECEIPT), set_flag(MOVED)), next_scene=DONE)
    source.add(INSUFFICIENT, "6.11", (("rin", "我錢不夠。……先讓她睡在這裡，我去想辦法。"),), when=ready, mode="animated")

    source.add("ch6_t_bed_caregiver", "6.11", (("caregiver", "今天晚上就先讓她睡在外面這邊吧，我值班的時候不會有人來趕她。你們要接她走也可以，她的東西我都會幫忙收好。"),),
               when=all_of(taken, negate(agreed)), mode="animated", completion=(set_flag(AGREED),))
    source.add("ch6_t_bed_caregiver_waiting", "6.11", (("caregiver", "她才剛睡著，妳講話小聲一點。"),),
               when=all_of(taken, agreed, negate(moved)), mode="animated")
    source.add("ch6_t_bed_caregiver_moved", "6.11", (("caregiver", "她已經被接走了。外面在下雨，我怕她冷，多給了她一條毯子。"),), when=moved, mode="animated")
    source.add("ch6_t_bed_caregiver_kept", "6.11", (("caregiver", "妳要找側窗那床嗎？她已經睡了，這個時間不能探病喔。"),), when=kept, mode="animated")
    dispatch[CAREGIVER] = ["ch6_t_bed_caregiver_moved", "ch6_t_bed_caregiver", "ch6_t_bed_caregiver_waiting", "ch6_t_bed_caregiver_kept"]

    source.quests.append(Quest(
        "ch6_lamp_bed_ask", "side", "燈的媽媽今晚睡哪裡", "播完以後，燈一直沒說媽媽今晚睡哪裡。", "知道燈的媽媽今晚睡哪裡。", ASKED,
        (QuestStep("問燈，他媽媽今晚睡哪裡。", ASKED, PHONE),), visible_flags=(COUNTER_DONE,), completion_requires_steps=True))
    source.quests.append(Quest(
        "ch6_lamp_bed_find", "side", "找一張今晚能睡的床", "天穹把燈的媽媽的床位收回去了。", "知道哪裡有床，也知道要多少錢。", FOUND,
        (QuestStep("問當班照護者，燈的媽媽要怎麼照顧。", AGREED, CAREGIVER), QuestStep("用病房門口的電話，打去問灰道安養處。", FOUND, PHONE)),
        visible_flags=(ASKED, RELAYED), completion_requires_steps=True))
