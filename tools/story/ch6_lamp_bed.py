"""6.11 燈母親的病床（NE-573，支線 SQ5）：問燈、問當班照護者、查灰道安養處，再自願轉床。

轉接過的存檔，芸的床位被收回；留線的存檔床還在，只讀出現況，沒有轉床。燈和芸都不入鏡：燈在電話那一頭，芸睡在簾子後面。
問過、照護者答應、查到床位、轉床各自保存。轉床付的是凜身上的信用點，扣款和新床位一起寫入；取消、錢不夠或存不進去都留在原處。
PAY 只扣款、不說話：扣成了才接「轉床辦好了」（DONE，之後再打也是這一段）；錢不夠直接接 INSUFFICIENT，不拿起話筒。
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
    ("lamp", "他們把床收走了。……今天晚上，她要睡哪裡？"),
    ("rin", "灰道那邊有安養處，我去問。你先去吃飯。"),
)
KEPT_LINES = (("label", "燈母親的病床還在原位，接線也沒有動過。"),)
SENT_LINE = ("label", "燈先提起凜替他送過的那支話筒。")
# 拿起、掛上話筒：音量和第五章電話亭的通話一樣。
PICK_UP = (sfx("phone_pickup", -18), wait(0.3))
HANG_UP = (sfx("phone_hangup", -22),)


def add_lamp_bed(source, dispatch) -> None:
    source.speakers["caregiver"] = {"name": "當班照護者", "name_en": "Caregiver on Duty", "name_ja": "当番の介護員", "color": "#a8d0c8",
                                    "portrait": "res://art/portraits/nurse.png"}
    source.transactions[TRANSACTION] = {"resource": f"res://data/story_transactions/{TRANSACTION_FILE}.tres", "caller": "chapter6", "on_failure": {"insufficient_credits": INSUFFICIENT}}
    source.documents[RECEIPT] = {
        "name": "轉床收據", "description": "燈的母親轉到灰道安養處的收據。",
        "body": f"凜支付 {PRICE} 信用點，把燈的母親芸轉到灰道安養處。床位從今晚開始使用。",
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

    for name, state, lines in (("taken", taken, TAKEN_LINES), ("kept", kept, KEPT_LINES)):
        phone(f"ch6_t_bed_ask_{name}_sent", (SENT_LINE, *lines), all_of(here, negate(asked), state, sent), completion=(set_flag(ASKED),))
        phone(f"ch6_t_bed_ask_{name}", lines, all_of(here, negate(asked), state, negate(sent)), completion=(set_flag(ASKED),))
    phone("ch6_t_bed_search", (("label", "灰道安養處有一張空床，晚上有人照顧。"), PRICE_LINE),
          all_of(asked, taken, negate(found)), completion=(set_flag(FOUND),))
    phone("ch6_t_bed_ask_caregiver", (("label", "先和當班照護者談過，再決定要不要轉床。"),),
          all_of(asked, taken, found, negate(agreed), negate(moved)))
    ready = all_of(asked, taken, found, agreed, negate(moved))
    phone(OFFER, (("label", "燈、他的母親和當班照護者都同意轉床。"), PRICE_LINE), ready, mode="bubbles", options=(
        Option("pay", f"支付 {PRICE} 信用點。", PAY, "把燈的母親轉到灰道安養處。"),
        Option("later", "先不轉床。", None, "她繼續在病房外側休息，有人照看。"),
    ), cancel_choice_on_back=True)
    phone(DONE, (("label", "轉床辦好了。燈的母親今晚就住進灰道安養處。"),), moved, reference_items=(RECEIPT,))
    phone("ch6_t_bed_kept_revisit", KEPT_LINES, all_of(asked, kept))
    source.add(PAY, "6.11", steps=(wait(0.2),), when=ready, mode="animated",
               completion=(transaction(TRANSACTION), grant(RECEIPT), set_flag(MOVED)), next_scene=DONE)
    source.add(INSUFFICIENT, "6.11", (("label", "凜身上的信用點不夠。燈的母親今晚繼續在病房外側休息。"),), when=ready, mode="animated")

    source.add("ch6_t_bed_caregiver", "6.11", (("caregiver", "今晚先睡外面這床，沒有人會來趕。要搬的話，東西我幫她收好。"),),
               when=all_of(taken, negate(agreed)), mode="animated", completion=(set_flag(AGREED),))
    source.add("ch6_t_bed_caregiver_waiting", "6.11", (("label", "當班照護者把簾子拉好，燈的母親在裡面休息。"),),
               when=all_of(taken, agreed, negate(moved)), mode="animated")
    source.add("ch6_t_bed_caregiver_moved", "6.11", (("label", "當班照護者把燈母親用得上的東西都交給接手的人了。"),), when=moved, mode="animated")
    source.add("ch6_t_bed_caregiver_kept", "6.11", (("label", "當班照護者說，燈的母親今晚睡在側窗那張床。"),), when=kept, mode="animated")
    dispatch[CAREGIVER] = ["ch6_t_bed_caregiver_moved", "ch6_t_bed_caregiver", "ch6_t_bed_caregiver_waiting", "ch6_t_bed_caregiver_kept"]

    source.quests.append(Quest(
        "ch6_lamp_bed_ask", "side", "燈母親的病床", "廣播之後，燈還沒說他母親今晚睡在哪裡。", "知道燈的母親今晚睡在哪裡。", ASKED,
        (QuestStep("先問燈母親今晚住哪裡。", ASKED, PHONE),), visible_flags=(COUNTER_DONE,), completion_requires_steps=True))
    source.quests.append(Quest(
        "ch6_lamp_bed_find", "side", "找一處能過夜的床", "天穹把燈母親的床位收回去了。", "知道哪裡有床，也知道要多少錢。", FOUND,
        (QuestStep("問當班照護者怎麼照顧燈的母親。", AGREED, CAREGIVER), QuestStep("用病房門口的電話問灰道安養處。", FOUND, PHONE)),
        visible_flags=(ASKED, RELAYED), completion_requires_steps=True))
