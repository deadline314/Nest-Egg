"""守門人開打前看得到、聽得到、撿得到的東西，與他打鬥時說的話（NE-608）。

都是他平常上班的樣子：幾點吃飯、叫號叫幾遍、每一步做完打一個勾。沒有人說要怎麼打，沒看也打得過。
位置在 tools/level/build_ch3.py（候診區、門禁大廳入口）；台詞由故事線寫（story-NE-608）。
"""
from __future__ import annotations

from ch1_closure import all_of, flag, grant, negate, set_flag

NOTE = "ch3_608_note"
NOTE_TAKEN = "ch3_608_note_taken"
LUNCH = "ch3_janus_lunch_break"
THANKED = "ch3_608_lunch_thanked"
WAITING = {"name": "候診的人", "name_en": "Waiting Patient", "name_ja": "待合の人", "portrait": "res://art/portraits/resident.png"}
SPEAKERS = {
    "clinic_waiter": {**WAITING, "color": "#c0a080"},
    "gantry": {"name": "門禁工作架", "name_en": "Entrance Machine", "name_ja": "入口の機械", "color": "#9ad7ff", "portrait": "res://art/portraits/system.png", "formal": True},
    "clinic_waiter_b": {**WAITING, "name": "旁邊的候診人", "name_en": "Neighboring Patient", "name_ja": "隣の待合の人", "color": "#9fb0c8"},
}
FLAG_DEFAULTS = {LUNCH: False, NOTE_TAKEN: False, THANKED: False}
DOCUMENT = {
    "name": "門口用的小抄", "icon": "doc_log", "description": "貼在櫃台旁邊的紙條，寫著三個步驟。",
    "body": "紙上照順序寫著叫號、掃描和放行，每一項後面都打了好幾個勾，紙邊都快寫滿了。最下面還有一行字：剛剛做過了沒有？"}
# 戰鬥中他說的話：同一步被打斷過一次的下一輪、卡住重複時、關門時、每解開一條安全帶、去吃飯與回來。
LINES = {
    "stutter_call": "下一位……下、下一位……", "stutter_scan": "我再幫您……再幫您……", "stutter_pass": "可以了……可、可以了……",
    "stuck_call": "下一位請到門口。……下一位請到門口。", "stuck_scan": "我再幫您查一次。……我再幫您查一次。",
    "stuck_pass": "可以了，您請進。……可以了，您請進。",
    "noon": "十二點了，不好意思，我去吃個飯。", "back": "讓您久等了。請問您有預約嗎？",
    "closing": "要關門了，請您往後站一點，小心夾到手。",
    "strap_1": "不好意思，要麻煩您再等我一下。", "strap_2": "這條好緊喔……我年紀大了，手沒什麼力氣。",
    "strap_3": "小姐，妳撐很久了，手會不會痠？",
}


def install(source, dispatch) -> None:
    source.speakers.update(SPEAKERS)
    source.documents[NOTE] = DOCUMENT
    source.add("ch3_608_overheard_noon", "C04", (
        ("clinic_waiter", "我上次中午來，站在門口都沒有人理我。"),
        ("clinic_waiter_b", "老賈在吃便當啦。你坐一下，他吃完就會叫你了。")),
        when=negate(flag("ch3_janus_disabled")), mode="bubbles")
    source.add("ch3_608_lunchbox", "C04", (("label", "鐵便當盒用橡皮筋綁得緊緊的，蓋子上貼了一張紙：「十二點」。"),), mode="animated")
    source.add("ch3_608_roster", "C10", (
        ("label", "作息表貼在員工門上，中午那一格被紅筆畫了一個很大的圈。"),
        ("rin", "圈畫這麼大，是有多餓啊。")), mode="animated")
    source.add("ch3_608_note_pickup", "C04", (("rin", "勾打這麼多次，他到底做了幾遍？"),),
               when=negate(flag(NOTE_TAKEN)), mode="animated", completion=(grant(NOTE), set_flag(NOTE_TAKEN)))
    dispatch["jia_lunchbox"] = ["ch3_608_lunchbox"]
    dispatch["jia_roster"] = ["ch3_608_roster"]
    dispatch["jia_note"] = ["ch3_608_note_pickup"]
    for key, text in LINES.items():
        source.add(f"ch3_608_{key}", "C11", (("janus", text),), mode="radio")
    # 換階段時說的話（ST-98）：機器的燈閃一下叫號鈴響，他就忘了剛剛寫過；通訊器扯掉以後機器自己報下班，夾臂夾住他。
    source.add("ch3_b_janus_number", "C11", (
        ("janus", "三十七號，請您到這邊來。"),
        ("rin", "我不是三十七號，我叫凜。"),
        ("janus", "凜小姐，好，我幫您寫上去了。"),
        ("janus", "……三十七號，請您到這邊來。")), mode="bubbles")
    source.add("ch3_b_janus_pinned", "C11", (
        ("gantry", "本日作業結束，大門關閉。"),
        ("janus", "不好意思，這個好像把我夾住了。"),
        ("rin", "你手先不要動，我過去幫你。"),
        ("janus", "沒關係，您先請。後面還有人在等。")), mode="bubbles")
    source.add("ch3_608_noon_after", "C12", (("janus", "今天中午有人等我把飯吃完。……那個人是妳嗎？"),),
               when=all_of(flag("ch3_janus_aftercare_done"), flag(LUNCH), negate(flag(THANKED))), mode="animated", completion=(set_flag(THANKED),))
    dispatch["gatekeeper"].insert(-1, "ch3_608_noon_after")
