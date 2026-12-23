"""Scene 6.03 permission checks and a local-only microphone rehearsal."""

from build_ch1_story import sfx
from ch1_closure import Option, Quest, QuestStep, all_of, flag, item, negate, say, set_flag
from ch6_relay_water import POWERED
from ch6_studio_trial import BOOTH_SU, MET, MONITOR, TRIAL, YARD_SU

ORIGINAL = "ch4_original_ledger_copy"
MEETING = "ch6_t_meet_su_studio"
CHECK = "ch6_t_choose_studio_trial"
CHECK_BLANK = "ch6_t_choose_blank_trial"
TAKE = "ch6_t_studio_trial"


def add_studio_trial(source, dispatch, request):
    powered = all_of(flag(request), flag(POWERED))
    met = flag(MET)
    rehearsed = flag(TRIAL)
    original = item(ORIGINAL)
    ready = all_of(powered, met, negate(rehearsed))
    heard_earlier = flag("sq4_broadcast_heard")
    dispatch[YARD_SU] = [MEETING]
    source.add(MEETING, "6.03", steps=(
        say("su", "進來吧，這間不會漏水。門上的燈亮起來的時候，請妳不要說話。"),
        say("rin", "我有聽過妳的廣播。我在修收音機的那天，妳正在念名字。"),
    ), when=all_of(powered, negate(met)), mode="animated", completion=(set_flag(MET),),
        cancel_on_skip=True)

    dispatch[MONITOR] = ["ch6_t_trial_monitor_ready", "ch6_t_trial_read_scope", "ch6_t_trial_wait_for_su"]
    source.add("ch6_t_trial_wait_for_su", "6.03", (
        ("label", "試音稿在桌上。先去掛著白燈的門外找蘇。"),
    ), when=negate(met), mode="animated")
    source.add("ch6_t_trial_read_scope", "6.03", steps=(
        say("label", "試音稿上只有本人同意公開的姓名、復原費和付錢的人。還沒問到的留在原帳裡。"),
        say("label", "播出線關著。這裡可以重看字幕。"),
        dict(do="branch", when=heard_earlier, steps=[
            say("rin", "妳廣播說的那頂帽子，現在還在嗎？"),
            say("su", "還在，還沒有人來領。……我們先看稿子吧。"),
        ]),
        dict(do="branch", when=all_of(negate(heard_earlier), flag("ch4_voice_demo_read")), steps=[
            say("rin", "名字要問過本人才可以念，對不對？"),
        ]),
    ), when=all_of(powered, met, negate(rehearsed)), mode="animated")
    source.add("ch6_t_trial_monitor_ready", "6.03", (
        ("label", "試音完成了。姓名、復原費和付錢的人，每一欄都問過本人。"),
        ("label", "這是試音的錄音。對外播出要到控制室。"),
    ), when=rehearsed, mode="animated")

    dispatch[BOOTH_SU] = ["ch6_t_trial_monitor_ready", CHECK, CHECK_BLANK]
    source.add(CHECK, "6.03", steps=(
        say("su", "有些人叫我念金額就好。念到那幾行的時候我會停一下，妳要先試一次嗎？"),
    ), when=all_of(ready, original), options=(
        Option("check_line", "開始試音", TAKE, "只在室內，不會播出去。"),
        Option("leave", "先等一下", None, "可以回來試音。"),
    ), cancel_choice_on_back=True)
    source.add(CHECK_BLANK, "6.03", (
        ("su", "妳沒有把帳本帶來啊。那我們先念空白的稿子，試一下麥克風跟字幕就好。"),
    ), when=all_of(ready, negate(original)), options=(
        Option("check_line", "用空白稿試音", TAKE, "不念名字，也不念帳。"),
        Option("leave", "先等一下", None, "可以回來試音。"),
    ), cancel_choice_on_back=True)
    source.add(TAKE, "6.03", steps=(
        sfx("switch", -19),
        say("su", "現在試音。港區今晚有雨，明天也有雨。"),
        say("rin", "妳來念就好，我幫妳翻頁。"),
        say("label", "試音沒問題。對外播出還沒開始。"),
    ), when=ready, mode="animated", completion=(set_flag(TRIAL),), cancel_on_skip=True)

    source.quests.append(Quest(
        "ch6_studio_trial", "main", "在廣播站試音",
        "蘇在錄音室門口。先試音，確定麥克風跟字幕都沒問題。",
        "試音沒問題，可以聯絡控制室。", TRIAL,
        (QuestStep("到錄音室門外找蘇。", MET, YARD_SU),
         QuestStep("進錄音室試音。", TRIAL, BOOTH_SU)),
        visible_flags=(POWERED,), completion_requires_steps=True,
    ))
