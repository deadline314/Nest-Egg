"""6.06 棘的兩條命（NE-567）：上屋頂的條件、開打前的三句、他自己按掉復原那一句、打完從檢修梯回站。

打的過程（NE-605 搶雷）在 data/bosses/thorn.json 與 game/enemies/thorn_boss.gd；頭目只寫 END（怎麼結束），存成一筆的是檢修梯這一場：
凜從內側打開檢修梯，結束方式、棘後續在場、母親被讀過沒有、檢修梯已開，連同 ROOF 一次寫入。中途離開什麼都不寫，梯子還在那裡等。
母親（南）坐在玻璃椅裡；梯子打開以後護理員從照護出口過來，斷了線就扶她進屋，棘自己按掉復原就只說門開著（game/enemies/boss/thorn_care.gd）。
"""
from __future__ import annotations

from build_ch1_story import sfx, wait
from ch1_closure import Quest, QuestStep, all_of, any_of, flag, negate, say, set_flag
from ch6_broadcast_result import ROOF
from ch6_control_station_story import DECIDED, RELAYED
from ch6_rain_route_story import ARRIVED

READY = "ch6_roof_ready"            # 推得的旗標：留線＝控制室決定之後；轉接＝雨巷的安全尾聲之後
END = "ch6_roof_end"                # 頭目寫的結束方式，空字串＝還沒打完
THORN = "ch6_thorn_present"         # 棘後續在場
READ = "ch6_mother_read"            # 母親這一場被讀走過一次
LADDER = "ch6_roof_ladder_open"
LATCH = "roof_latch"
MOTHER = "thorn_mother"             # 名牌照關係寫「棘的母親」，護理員叫她南姨
CARER = "station_carer"             # 廣播站的護理員，不是第四章那一位
CARE_SEEN = "ch6_roof_care_seen"    # 接她進屋（或把門留著）演完了，thorn_care.gd 寫
ARRIVE, OPENING, REFUSE = "ch6_t_roof_arrive", "ch6_t_roof_open", "ch6_t_roof_refuse"
ENDS = {"cut_before": False, "cut_after": True, "refused": True}    # 結束方式 → 母親被讀過沒有
DERIVED = {READY: any_of(flag(ARRIVED), all_of(flag(DECIDED), negate(flag(RELAYED))))}
FLAG_DEFAULTS = {ROOF: False, END: "", CARE_SEEN: False}


def add_roof(source, dispatch):
    source.speakers["thorn"] = {"name": "棘", "name_en": "Thorn", "name_ja": "棘", "color": "#e2a27c",
                                "portrait": "res://art/portraits/thorn.png", "formal": True}
    # 第一次走上屋頂先看這一支（ST-99，data/films/roof.json），看完就開打；打過了才回來的不補播。
    source.add(ARRIVE, "6.06", steps=[{"do": "film", "id": "roof"}], when=negate(flag(ROOF)), mode="animated", title="第六章　上屋頂", budget=40.0, silence_music=True, ambience_only="amb_kitchen_night")
    source.add(OPENING, "6.06", (
        ("thorn", "我是這裡的守衛長。請先離開樓梯，天線旁邊沒有欄杆，會掉下去。"),
        ("rin", "坐在椅子上的那位是誰？"),
        ("thorn", "她是我母親。請妳退到門外面去。"),
    ), mode="bubbles")
    # 他自己按掉復原：整段是畫好的動畫（ST-99，data/films/thorn.json）。別的結局不播。
    source.add(REFUSE, "6.06", steps=[{"do": "film", "id": "thorn"}], mode="animated", title="第六章　他自己來按", budget=50.0)
    source.speakers[MOTHER] = {"name": "棘的母親", "name_en": "Thorn's Mother", "name_ja": "棘の母", "color": "#d8c7b4",
                               "portrait": "res://art/portraits/thorn_mother.png"}
    for number, answer in enumerate((
        "你今天怎麼這麼早就回來了？肚子餓不餓？",
        "先生不好意思，我在等我兒子，他下班就會來接我了。",
        "請問你是哪位？是來修燈的嗎？",
    ), 1):
        source.add(f"ch6_t_roof_mother_{number}", "6.06", ((MOTHER, answer),), mode="bubbles")
    # 停電那一段，她還認得兒子的時候說的話；第 4 句接停電（thorn_boss.gd 的 KNOWS 決定順序）
    for number, words in enumerate((
        "你頭髮都濕了，等一下要記得擦乾。",
        "鍋子裡還有湯，你自己熱來喝。",
        "你那雙襪子我補好了，放在床上。",
        "怎麼那麼暗？你去看一下是不是又跳電了。",
        "你站一整天了，過來坐一下啦。",
    ), 1):
        source.add(f"ch6_b_mother_knows_{number}", "6.06", ((MOTHER, words),), mode="bubbles")
    # 換階段的話（ST-98，草稿）：對話夾在 data/bosses/thorn.json 的 beat 動作之間；被讀過以後她不認得他（thorn_boss.gd beat_talk）
    source.add("ch6_b_thorn_outside", "6.06", (
        ("rin", "一直在打雷，你怎麼讓你媽媽坐在外面？"),
        ("thorn", "她在病房裡會一直找我。坐在這裡，她抬頭就看得到。"),
        ("rin", "那你什麼時候要帶她回去？"),
        ("thorn", "我六點下班。請妳先退到門外面去。"),
    ), mode="bubbles")
    source.add("ch6_b_thorn_keys", "6.06", (
        (MOTHER, "你鑰匙有沒有帶？"),
        ("thorn", "有帶。媽妳先坐著，燈等一下就亮了。"),
    ), mode="bubbles")
    source.add("ch6_b_thorn_keys_forgot", "6.06", (
        (MOTHER, "先生，你那串鑰匙跟我兒子的好像。"),
        ("thorn", "……他等一下就會來接妳了。"),
    ), mode="bubbles")
    source.add("ch6_t_roof_mother_cut", "6.06", ((MOTHER, "你擋到門了，讓我看一下外面。我兒子應該快回來了。"),), mode="bubbles")
    source.speakers[CARER] = {"name": "護理員", "name_en": "Caregiver", "name_ja": "介護士", "color": "#b8a3c4",
                              "portrait": "res://art/portraits/station_carer.png"}
    # 一句一場：中間隔著蹲下、站起來、看一眼護欄邊的棘（thorn_care.gd）
    for number, (speaker, words) in enumerate((
        (CARER, "南姨，雨下大了，我扶妳進去。"),
        (MOTHER, "可是我兒子還沒來，他會找不到我。"),
        (CARER, "他找得到，他知道妳在哪裡。"),
    ), 1):
        source.add(f"ch6_t_roof_care_cut_{number}", "6.06", ((speaker, words),), mode="bubbles")
    source.add("ch6_t_roof_care_refused", "6.06", ((CARER, "南姨，門我先開著，你們坐夠了再進來。"),), mode="bubbles")
    dispatch[LATCH] = []
    for end, read in ENDS.items():
        scene = f"ch6_t_roof_ladder_{end}"
        source.add(scene, "6.06", steps=(
            say("rin", "梯子放下去了。你們快點上來一個人，這裡有一個阿姨要人幫忙。"), sfx("latch_bolt", -8.0), wait(0.6),
        ), mode="animated", when=all_of(flag(END, end), negate(flag(ROOF))), completion=(
            set_flag(END, end), set_flag(THORN), set_flag(READ, read), set_flag(LADDER), set_flag(ROOF),
        ), cancel_on_skip=True)
        dispatch[LATCH].append(scene)
    source.quests.append(Quest(
        "ch6_roof", "main", "上廣播站的屋頂",
        "屋頂上有腳步聲。檢修梯從上面鎖著，站裡的人上不去。", "", ROOF,
        (QuestStep("上屋頂，把檢修梯打開。", ROOF, LATCH),),
        visible_flags=(DECIDED,), requires_flags=(READY,),
        blocked_reason="轉給凜的那通電話還沒處理完。", suggestion="沿市集外街找到阿梨家的門廊。",
        completion_requires_steps=True,
    ))
