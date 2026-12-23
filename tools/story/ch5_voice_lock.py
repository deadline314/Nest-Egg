"""The back-alley voice lock and its in-world replayable clue."""

from build_ch1_story import sfx, wait
from ch1_closure import Binding, Option, Quest, QuestStep, all_of, flag, negate, say, set_flag
from ch5_fee_layout import LEDGER_OPENED as FEE_COMPARED
from ch5_pear_testimony import DATES as DATES_CONFIRMED

OPEN = "ch5_basement_voice_unlocked"
SOURCE = "voice_lock"
REPLY = "下面本來就是水。"


def install(source, dispatch, chapter):
    source.bindings[SOURCE] = Binding("object", chapter, "res://data/npcs/ch5_voice_lock.tres")
    powered = all_of(flag(FEE_COMPARED), flag(DATES_CONFIRMED))
    ready = all_of(flag(FEE_COMPARED), flag(DATES_CONFIRMED), negate(flag(OPEN)))
    menu = "ch5_t_voice_lock_menu"

    dispatch[SOURCE] = [
        "ch5_t_voice_lock_open", "ch5_t_voice_lock_no_dates", menu,
    ]
    source.add(
        "ch5_t_voice_lock_open", "5.04",
        (("rin", "門沒有關，裡面有樓梯可以下去。"),), when=flag(OPEN),
        options=(
            Option("contact", "重聽燈的通訊。", "ch5_t_voice_lock_contact", "聽他說還有誰在找帳本。"),
            Option("leave", "先離開。", None, "之後可以再來。"),
        ), cancel_choice_on_back=True,
    )
    source.add(
        "ch5_t_voice_lock_no_dates", "5.04",
        (("rin", "我要先去找阿梨問日期。"),), when=negate(powered),
    )
    source.add(
        menu, "5.04",
        (("rin", "這個鎖裡面有錄音。……這不是我們家門口嗎？"),), when=ready,
        options=(
            Option("answer", "回答門鎖。", "ch5_t_voice_lock_reply", "選一句話對話筒說。"),
            Option("replay", "重聽門廊錄音。", "ch5_t_voice_lock_recording", "再聽一次老K怎麼問、你怎麼答。"),
            Option("hint", "請燈給提示。", "ch5_t_voice_lock_hint_first", "他會提醒你一下。"),
            Option("leave", "先離開。", None, "之後可以再來。"),
        ),
        cancel_choice_on_back=True,
    )
    source.add(
        "ch5_t_voice_lock_reply", "5.04",
        (("old_k", "帶傘了嗎？"),),
        when=ready,
        options=(
            Option("water", REPLY, "ch5_t_voice_lock_release", "對話筒回答。"),
            Option("umbrella", "我會帶把傘出門。", "ch5_t_voice_lock_try_again", "對話筒回答。"),
            Option("wait", "我等外面的雨停了再走。", "ch5_t_voice_lock_try_again", "對話筒回答。"),
            Option("leave", "先放下話筒。", None, "想好了再回答。"),
        ),
        cancel_choice_on_back=True,
    )
    source.add(
        "ch5_t_voice_lock_recording", "5.04",
        steps=(sfx("beep", -23), say("old_k", "帶傘了嗎？"), wait(0.25), say("rin", REPLY)),
        when=ready, mode="animated",
    )
    source.add(
        "ch5_t_voice_lock_hint_first", "5.04",
        (("lamp", "它是在等妳回答欸。妳每次出門他這樣問妳，妳都怎麼回他？"),),
        when=ready, options=(
            Option("more", "再給我一個提示。", "ch5_t_voice_lock_hint_second", "這次會講得更明白。"),
            Option("leave", "我先想一下。", None, "可以回門鎖再聽一次。"),
        ), cancel_choice_on_back=True,
    )
    source.add(
        "ch5_t_voice_lock_hint_second", "5.04",
        (("lamp", "就是他問妳有沒有帶傘，妳每次都隨便回他的那句啦。"),),
        when=ready, options=(
            Option("replay", "重聽門廊錄音。", "ch5_t_voice_lock_recording", "再聽一次老K怎麼問、你怎麼答。"),
            Option("leave", "我先想一下。", None, "可以回門鎖再聽一次。"),
        ), cancel_choice_on_back=True,
    )
    source.add(
        "ch5_t_voice_lock_try_again", "5.04",
        steps=(sfx("beep", -28), say("rin", "不是這一句，我再聽一次看看。")),
        when=ready, mode="animated",
    )
    source.add(
        "ch5_t_voice_lock_release", "5.04",
        steps=(say("rin", REPLY), sfx("switch", -20), say("rin", "……他把我這句話拿來當鑰匙。")),
        when=ready, mode="animated", completion=(set_flag(OPEN),),
    )
    source.add(
        "ch5_t_voice_lock_contact", "5.04",
        (("lamp", "對了，還有別人也在打聽這本帳，好像是一個在做廣播的女生。"),),
        when=flag(OPEN), mode="animated",
    )
    source.quests.append(Quest(
        "ch5_voice_lock", "main", "打開後巷的聲音鎖",
        "阿梨的日期查到當舖後巷。那裡的門鎖要聽聲音，裡面存著一段錄音。",
        "後巷的門打開，可以下地下室。", OPEN,
        (QuestStep("到後巷，用當年的那句話回答門鎖。", OPEN, SOURCE),),
        visible_flags=(DATES_CONFIRMED,),
    ))
