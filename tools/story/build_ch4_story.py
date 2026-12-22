#!/usr/bin/env python3
"""Compile the Hollow Shell opening, including location-linked investigation steps."""
import json
from pathlib import Path
import sys

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/level"))

from build_ch4 import CHAPTER, POINTS  # noqa: E402
import ch4_roof_story  # noqa: E402
from ch4_office_evidence import add_office_evidence  # noqa: E402
from ch4_pawnshop_return import STAGE as RETURN_STAGE, add_pawnshop_return  # noqa: E402
import ch4_counter_note  # noqa: E402
import ch4_ledger_page  # noqa: E402
import ch4_rail_handoff  # noqa: E402
import ch4_bedside_tap  # noqa: E402
from ch4_factory_recording import add_factory_recording  # noqa: E402
from ch1_closure import Binding, Option, ProductionSource, Quest, QuestStep, all_of, flag, grant, negate, say, set_flag  # noqa: E402
from build_ch1_story import sfx, wait  # noqa: E402
from ch4_ward_letter import WARD_SCARF, add_ward_letter  # noqa: E402
import restoration_states  # noqa: E402
from chapter_compiler import ChapterSpec, route_back_to_choices, write_chapter, write_documents  # noqa: E402

CHAPTER_INFO = {
    "id": CHAPTER,
    "title": "第四章　空殼",
    "subtitle": "夾層安養病房",
    "end_title": "第四章　空殼　完",
    "teaser": "付錢的人，名字被塗掉了。那本帳，凜家裡也有一本。",
}
DOCUMENT = "ch4_ward_collection_slip"
WRAPPED = "ch4_documents_wrapped"
SIGNED = "ch4_visit_signed"
CONSENT = "ch4_linden_visit_confirmed"
DESK = "ch4_desk_demo_read"
VOICE = "ch4_voice_demo_read"
COLLECTED = "ch4_collection_slip_saved"
INNER = "ch4_inner_exit_open"
TIP = "ch4_shift_tip_known"
MATCHED = "ch4_factory_batch_matched"
RAIL = "ch4_loader_rail_released"
FLOOR = "ch4_fixed_ground_marked"
SWEEP = "ch4_demo_cover_cleared"
BRIEFED = "ch4_cleaning_briefing_read"
WORK_CROSSED = "ch4_factory_work_crossed"
ATROPOS_MID = "ch4_atropos_midpoint_ready"
ATROPOS_RETREAT = "ch4_atropos_retreat_ready"
EGRET_GONE = "ch4_egret_departed"
TERMINAL_DENIED = "ch4_terminal_revival_denied"
OFFICE = "ch4_office_access"
SHORTCUT = "ch4_safety_shortcut_open"


def _opening(source, dispatch):
    dispatch["old_k"] = ["ch4_t_wrap", "ch4_t_wrapped"]
    source.add("ch4_t_wrap", "01", (
        ("old_k", "袋口要折兩次。來，妳自己折。"),
        ("rin", "只是影本而已，又不是錢。"),
        ("old_k", "紙濕掉就變廢紙了。中午要回來吃飯喔，把鷺也叫來。"),
    ), when=negate(flag(WRAPPED)), completion=(set_flag(WRAPPED),))
    source.add("ch4_t_wrapped", "01", (
        ("old_k", "包好了就趕快去，沿著病房的牌子走。"),
    ), when=flag(WRAPPED), mode="animated")

    dispatch["egret"] = ["ch4_t_ward_intro", "ch4_t_reception_return"]
    dispatch["ward_history"] = ["ch4_t_traded_before", "ch4_t_sunday_before", "ch4_t_reception_sign"]
    dispatch["ward_sunday"] = ["ch4_t_sunday_before", "ch4_t_reception_sign"]
    source.add("ch4_t_ward_intro", "02", (
        ("egret", "棠在裡面，窗邊那床。她是我太太。"),
        ("rin", "……妳沒有跟我講過妳結婚了。"),
        ("egret", "妳又沒有問我。……她會問妳是誰，妳就跟她說。她問幾次，妳就說幾次。"),
    ), when=negate(flag(SIGNED)), mode="animated", next_scene="ch4_dispatch_ward_history")
    source.add("ch4_t_traded_before", "02", (
        ("egret", "妳上禮拜講的那件事，我沒跟別人說。今天弄完，我陪妳回去問那老頭。"),
    ), when=flag("ch3_told_egret_trade"), mode="animated", next_scene="ch4_dispatch_ward_sunday")
    source.add("ch4_t_sunday_before", "02", (
        ("egret", "妳不是問我禮拜天都去哪裡嗎？就是這裡。"),
    ), when=flag("sq2_sunday_heard"), mode="animated", next_scene="ch4_t_reception_sign")
    source.add("ch4_t_reception_sign", "02", (
        ("egret", "簽完名就可以進去了。寫漂亮一點，她會看。"),
    ), options=(
        Option("sign", "簽訪客簿，準備進病房。", "ch4_t_signed", "簽好後，病房的內門會打開。"),
        Option("leave", "我想先在外面等一下。", None, "之後可以再來簽名。"),
    ), cancel_choice_on_back=True)
    source.add("ch4_t_signed", "02", (
        ("rin", "我簽好了。……我的字就長這樣。"),
    ), when=negate(flag(SIGNED)), mode="animated", completion=(set_flag(SIGNED),))
    source.add("ch4_t_reception_return", "02", (
        ("egret", "進去啊，窗邊摺毛巾的那個就是她。"),
    ), when=flag(SIGNED), mode="animated")


def _living(source, dispatch):
    """ST-63：當舖、病房外櫃檯與復原館之間可以看、可以讀、可以不理的東西。不寫旗標、不給物品。"""
    dispatch["counter_note"] = ["ch4_t_counter_note"]
    note_lines = ("櫃台上壓著一張便條，是老K的字：「今天下雨，帶傘了嗎？」",
                  "同一張紙的下面，又寫了一次同樣的話，字比較歪。")
    source.add("ch4_t_counter_note", "01", tuple(("label", line) for line in note_lines), mode="animated")
    # CH4-1 留言條（ST-70）：一進當舖的開場，便條特寫自己說話、凜只認出字跡，加上鷺的來電；回訪時櫃台上的便條照舊可以再讀
    source.add("ch4_t_note_open", "01", steps=ch4_counter_note.note_steps(), mode="animated", silence_music=True)
    dispatch["shift_nurse"] = ["ch4_t_nurse_first", "ch4_t_nurse_signed"]
    source.add("ch4_t_nurse_first", "02", (
        ("shift_nurse", "我今天早到二十分鐘！電梯沒泡水，好感動。"),
        ("shift_nurse", "床頭燈黃黃的那幾床可以探訪，白的先不要過去喔。"),
        ("rin", "她要是不想理我呢？"),
        ("shift_nurse", "那就在門邊站一下。她想理妳的時候，就會看妳。"),
    ), when=negate(flag(SIGNED)), mode="animated")
    source.add("ch4_t_nurse_signed", "02", (
        ("shift_nurse", "進去吧。她要是沒回答，妳就再等一下。"),
    ), when=flag(SIGNED), mode="animated")
    # 接線廊限時挑戰完成時燈的一句（ST-64）。
    source.add("ch4_c_timed_done", "08", (("lamp", "差幾秒而已欸！拜託妳下次不要這樣。"),), mode="radio")
    dispatch["lost_box"] = ["ch4_t_lost_box"]
    source.add("ch4_t_lost_box", "07", (
        ("label", "失物招領箱裡有一隻左手手套、一副耳機，還有一張寫著「明天見」的電影票根。"),
        ("label", "箱子側面貼著一行字：復原完的人常常忘了自己帶了什麼來，請慢慢找。"),
    ), mode="animated")


def _ward(source, dispatch):
    dispatch["linden"] = ["ch4_t_linden_meet", "ch4_t_linden_revisit"]
    # CH4-2 你好，我是鷺（ST-70）：病房舞台演出，原本三句台詞與完成旗標不變
    ch4_bedside_tap.add_bedside(source, when=negate(flag(CONSENT)), completion=(set_flag(CONSENT),))
    source.add("ch4_t_linden_revisit", "03", (
        ("linden", "妳拿下層的就好。上層有一封信，不知道是誰放的。"),
    ), when=flag(CONSENT), mode="animated")
    source.add("ch4_t_visit_first", "03", (
        ("rin", "我先問她一聲。她在窗邊。"),
    ), when=negate(flag(CONSENT)), mode="animated")

    taps = (sfx("step_wood", -15), wait(0.18), sfx("step_wood", -15), wait(0.18), sfx("step_wood", -15))
    for binding, section, result, instruction, audio in (
        ("desk_demo", "04", DESK, "先敲靠床的桌緣三下，再等提示燈亮。", taps),
        ("voice_demo", "05", VOICE, "等桌緣燈亮，再對著收音鍵哼一小段。", (sfx("beep", -19),)),
    ):
        scene = f"ch4_t_{binding}"
        replay = f"{scene}_replay"
        steps = (*audio, say("ward_demo", instruction))
        dispatch[binding] = ["ch4_t_visit_first", replay, scene]
        source.add(replay, section, steps=steps, when=flag(result), mode="animated")
        source.add(scene, section, steps=steps, when=all_of(flag(CONSENT), negate(flag(result))),
                   mode="animated", completion=(set_flag(result),), cancel_on_skip=True)

    dispatch["cabinet"] = ["ch4_t_visit_first", "ch4_t_read_slip_again", "ch4_t_missing_desk", "ch4_t_missing_voice", "ch4_t_open_cabinet"]
    source.add("ch4_t_missing_desk", "06", (
        ("rin", "走廊那個螢幕我還沒有看。"),
    ), when=negate(flag(DESK)), mode="animated")
    source.add("ch4_t_missing_voice", "06", (
        ("rin", "窗邊上面那一段我還沒有看。"),
    ), when=negate(flag(VOICE)), mode="animated")
    available = all_of(flag(CONSENT), flag(DESK), flag(VOICE), negate(flag(COLLECTED)))
    source.add("ch4_t_open_cabinet", "06", (
        ("rin", "要敲桌子，還要出聲音。哪一個要先做？"),
    ), when=available, options=(
        Option("sequence", "先敲三下，燈亮後再按收音鍵。", "ch4_t_take_slip", "照兩段示範的順序。"),
        Option("voice_first", "先按收音鍵，再敲桌緣。", "ch4_t_wrong_order", "先出聲音，再敲。"),
        Option("single_tap", "敲一下，再按收音鍵。", "ch4_t_wrong_order", "只敲一下。"),
        Option("leave", "先不動櫃子。", None, "兩段示範都能重看。"),
    ), cancel_choice_on_back=True)
    source.add("ch4_t_wrong_order", "06", (
        ("rin", "燈滅掉了。我再來一次。"),
    ), mode="animated", next_scene="ch4_t_open_cabinet")
    source.add("ch4_t_take_slip", "06", (
        ("rin", "先敲三下，等燈亮了再哼。嗯嗯嗯。"),
        ("linden", "開了！妳哼得好難聽喔。……那張妳拿去吧。"),
        ("rin", "舊廠代收。……連名字都沒有寫。"),
    ), when=available, mode="animated", completion=(grant(DOCUMENT), set_flag(COLLECTED)))
    source.add("ch4_t_read_slip_again", "06", (
        ("rin", "拿到了。……上面還有一封信。"),
    ), when=flag(COLLECTED), options=(
        Option("ask_letter", "問棠能不能讀上層的信。", "ch4_t_ask_linden_letter", "先問過她。", when=flag(CONSENT)),
        Option("leave", "先把床頭櫃關上。", None, "回病房時可以再看。"),
    ), cancel_choice_on_back=True)

    dispatch["staff_switch"] = ["ch4_t_open_staff", "ch4_t_staff_open"]
    source.add("ch4_t_open_staff", "06", (
        ("label", "內廊的門開了，可以從這裡走回外櫃檯。"),
    ), when=negate(flag(INNER)), mode="animated", completion=(set_flag(INNER),))
    source.add("ch4_t_staff_open", "06", (
        ("label", "內廊的門開著，可以從外櫃檯走回來。"),
    ), when=flag(INNER), mode="animated")


def _factory_approach(source, dispatch):
    dispatch["ali"] = ["ch4_t_tip_known", "ch4_t_shift_tip"]
    source.add("ch4_t_shift_tip", "07", (
        ("ali", "我剛剛聽客人講，天穹換班才會去舊廠點箱子。停掉的那個鐘，旁邊的側門沒鎖。"),
        ("rin", "這上面沒寫是誰收的。"),
        ("ali", "側門牆上有班表，對號碼就知道了。……鷺姐呢？妳們吃飯沒？"),
    ), when=all_of(flag(COLLECTED), negate(flag(TIP))), completion=(set_flag(TIP),))
    source.add("ch4_t_tip_known", "07", (
        ("ali", "停掉的那個鐘旁邊，牆上有班表。妳小心一點。"),
    ), when=flag(TIP), mode="animated")

    dispatch["shift_board"] = ["ch4_t_manifest_revisit", "ch4_t_match_manifest"]
    ready = all_of(flag(TIP), flag(COLLECTED), negate(flag(MATCHED)))
    source.add("ch4_t_match_manifest", "07", (
        ("rin", "這裡有兩批。哪一批是病房的？"),
    ), when=ready, options=(
        Option("nineteen", "十九批次，倉庫例行送件。", "ch4_t_wrong_manifest", "班表上寫的是一般倉庫。"),
        Option("seventeen", "月報十七，轉介批次。", "ch4_t_manifest_matched", "取件聯上寫的是這一批。"),
        Option("leave", "先收起手上的紙。", None, "之後可以再回來對。"),
    ), reference_items=(DOCUMENT,), cancel_choice_on_back=True)
    source.add("ch4_t_wrong_manifest", "07", (
        ("rin", "不對，那批是一般倉庫的。"),
    ), mode="animated", next_scene="ch4_t_match_manifest")
    source.add("ch4_t_manifest_matched", "07", (
        ("rin", "第十七批。就是這個門。"),
    ), when=ready, mode="animated", completion=(set_flag(MATCHED),))
    source.add("ch4_t_manifest_revisit", "07", (
        ("rin", "已經對過了，從貨門走。"),
    ), when=flag(MATCHED), mode="animated")

    dispatch["rail_release"] = ["ch4_t_release_rail", "ch4_t_rail_open"]
    source.add("ch4_t_release_rail", "08", (
        ("label", "維修棘輪鬆開了，走這條高架可以回到外廊。"),
    ), when=negate(flag(RAIL)), mode="animated", completion=(set_flag(RAIL),))
    source.add("ch4_t_rail_open", "08", (
        ("label", "棘輪還鬆著，這條高架可以通到外廊。"),
    ), when=flag(RAIL), mode="animated")


    dispatch["workbench"] = ["ch4_t_workbench_return", "ch4_t_survey_floor"]
    source.add("ch4_t_survey_floor", "08", (
        ("rin", "牌子外面的地板不會動。"),
        ("lamp", "前面就是清掃線了。它掃過去之後，東西真的會不見。"),
        ("rin", "這張桌子旁邊可以躲。"),
    ), when=negate(flag(FLOOR)), completion=(set_flag(FLOOR),))
    source.add("ch4_t_workbench_return", "08", (
        ("rin", "維修道可以走回外面。"),
    ), when=flag(FLOOR), mode="animated")


def _sweep_demo(source, dispatch):
    dispatch["sweep_console"] = ["ch4_t_sweep_return", "ch4_t_demo_sweep", "ch4_t_sweep_unready"]
    source.add("ch4_t_sweep_unready", "08", (
        ("rin", "要先看清楚哪一塊地板會動。去工作臺那邊看。"),
    ), when=negate(flag(FLOOR)), mode="animated")
    source.add("ch4_t_demo_sweep", "08", steps=(
        sfx("telegraph", -12),
        wait(1.2),
        say("lamp", "框框裡的箱子會被清掉。妳站在牌子外面就沒事。"),
    ), when=all_of(flag(FLOOR), negate(flag(SWEEP))), mode="animated", completion=(set_flag(SWEEP),))
    source.add("ch4_t_sweep_return", "08", (
        ("rin", "箱子不見了。……地板還在。"),
    ), when=flag(SWEEP), mode="animated")


def _factory_safety(source, dispatch):
    # 第一次撿到磁軌槍時播一次（清理線安全臺；玩法線的武器取得資料指到這個場景）
    source.add("ch4_railgun_pickup", "09", (("rin", "這個打得穿牆。"),), mode="bubbles")
    dispatch["safety_instruction"] = ["ch4_t_safety_instruction", "ch4_t_safety_replay"]
    source.add("ch4_t_safety_instruction", "09", (
        ("factory_pa", "這一班的原帳要留在辦公室。所有人退到黃線外，清理程序已經開始。"),
        ("egret", "那本有寫日期吧。我想知道棠是哪一天忘了我的。"),
        ("rin", "……知道了又怎樣？"),
        ("egret", "我想看看我那天在幹嘛。"),
        ("egret", "我上去幫妳看。小鬼，我說跑，妳就要趕快跑。"),
        ("rin", "上面又沒有地方可以躲。……等那個隊長走開再說。"),
    ), when=negate(flag(BRIEFED)), mode="animated", completion=(set_flag(BRIEFED),))
    source.add("ch4_t_safety_replay", "09", (
        ("lamp", "黃線裡面就是工作帶了。想回頭的話，可以走員工門回裝卸帶。"),
    ), when=flag(BRIEFED), mode="animated")
    dispatch["safety_catch"] = ["ch4_t_safety_catch", "ch4_t_safety_open"]
    source.add("ch4_t_safety_catch", "09", (
        ("rin", "門開了。回去的時候不用再繞了。"),
    ), when=negate(flag(SHORTCUT)), mode="animated", completion=(set_flag(SHORTCUT),))
    source.add("ch4_t_safety_open", "09", (
        ("rin", "從這邊可以回裝卸帶。"),
    ), when=flag(SHORTCUT), mode="animated")


def _work_lane(source, dispatch):
    dispatch["work_observation"] = ["ch4_t_work_observation", "ch4_t_work_crossed"]
    source.add("ch4_t_work_observation", "09", (
        ("lamp", "它先掃下面，再掃上面。看到白框就換一層！"),
        ("rin", "原帳在樓上的辦公室。前面那條走廊。"),
    ), when=negate(flag(WORK_CROSSED)), mode="animated", completion=(set_flag(WORK_CROSSED),))
    source.add("ch4_t_work_crossed", "09", (
        ("rin", "我過來了。……還好腳還在。"),
    ), when=flag(WORK_CROSSED), mode="animated")


def _cleanup_battle(source, dispatch):
    # CH4-3 前半：欄杆旁的舞台演出（ST-70）；觸發、完成旗標與靜音和原本的疊加對話相同
    ch4_rail_handoff.add_rail_handoff(source, dispatch, when=all_of(flag(ATROPOS_MID), negate(flag(EGRET_GONE))),
                                      completion=(set_flag(TERMINAL_DENIED), set_flag(EGRET_GONE)))
    dispatch["office_release"] = ["ch4_t_work_retreat"]
    source.add("ch4_t_work_retreat", "11", (
        ("lamp", "……他們退了。門開著。"),
        ("rin", "……在樓上。她說在樓上。"),
    ), when=all_of(flag(ATROPOS_RETREAT), flag(EGRET_GONE), negate(flag(OFFICE))), mode="animated",
        completion=(set_flag(OFFICE),))


def build_spec():
    source = ProductionSource(flag_defaults={})
    source.speakers = {
        "factory_terminal": {"name": "復原終端", "name_ja": "復元端末", "name_en": "Restoration terminal",
                             "color": "#cad8dd", "portrait": "res://art/portraits/system.png"},
        "factory_pa": {"name": "廠內廣播", "name_ja": "工場内放送", "name_en": "Factory PA",
                       "color": "#e4bd91", "portrait": "res://art/portraits/atropos.png"},
        "linden": {"name": "棠", "name_ja": "棠", "name_en": "Linden",
                   "color": "#c0d3c8", "portrait": "res://art/portraits/linden.png"},
        "ward_demo": {"name": "護理示範", "name_ja": "看護手順", "name_en": "Ward demonstration",
                      "color": "#c3d7e5", "portrait": "res://art/portraits/system.png"},
        "shift_nurse": {"name": "早班護理員", "name_ja": "早番の看護師", "name_en": "Morning-Shift Nurse",
                        "color": "#a8d0c8", "portrait": "res://art/portraits/nurse.png"},
    }
    source.documents[DOCUMENT] = {
        "name": "病房公用取件聯", "icon": "doc_stub",
        "description": "月報十七那一批東西是舊廠代收的。單子上沒有病人的資料。",
        "body": "月報十七那一批轉走的東西，由舊廠代收。要對過取件聯和外門的班表才能放行。這張單子只寫批次和送到哪裡。",
    }
    dispatch = {}
    _opening(source, dispatch)
    _living(source, dispatch)
    _ward(source, dispatch)
    _factory_approach(source, dispatch)
    _sweep_demo(source, dispatch)
    _factory_safety(source, dispatch)
    _work_lane(source, dispatch)
    _cleanup_battle(source, dispatch)
    add_office_evidence(source, dispatch)
    add_factory_recording(source, dispatch)
    add_ward_letter(source, dispatch, CONSENT, COLLECTED)
    ch4_roof_story.install(source, dispatch)
    add_pawnshop_return(source, dispatch)
    route_back_to_choices(source, dispatch, "ch4")
    source.bindings.update({
        binding: Binding("npc" if binding in ("old_k", "egret", "ali", "egret_at_rail", "shift_nurse") else "object", CHAPTER,
                         f"res://data/npcs/ch4_{binding}.tres")
        for binding in POINTS
    })
    source.quests.append(Quest(
        "ch4_ward_visit", "main", "帶回執去安養病房探訪棠",
        "鷺在夾層病房外等凜，兩人約好先核對回執。",
        "訪客可以進入安養病房。", CONSENT,
        (QuestStep("請老K把回執裝進防水袋。", WRAPPED, "old_k"),
         QuestStep("去外櫃檯找鷺簽訪客簿。", SIGNED, "egret"),
         QuestStep("到雨窗旁問棠能不能借取件聯。", CONSENT, "linden")),
    ))
    source.quests.append(Quest(
        "ch4_ward_investigation", "main", "解開床頭櫃並取得公用取件聯",
        "棠同意借出公用的取件聯，護士留下了兩段開櫃示範。",
        "取件聯會指向月報十七批次的轉介去向。", COLLECTED,
        (QuestStep("看走廊的桌緣示範。", DESK, "desk_demo"),
         QuestStep("到窗邊上層看收音示範。", VOICE, "voice_demo"),
         QuestStep("回床頭櫃輸入兩個訊號。", COLLECTED, "cabinet")),
        visible_flags=(CONSENT,), completion_requires_steps=True,
    ))
    source.quests.append(Quest(
        "ch4_factory_entry", "main", "帶取件聯找舊廠的貨門",
        "取件聯寫著舊廠代收，阿梨知道換班時用哪個入口。",
        "找到廠房內可以安全停留的工作臺。", FLOOR,
        (QuestStep("到復原館找阿梨問換班紀錄。", TIP, "ali"),
         QuestStep("在舊廠外門核對公用取件聯。", MATCHED, "shift_board"),
         QuestStep("到裝卸帶確認清掃範圍的邊界。", FLOOR, "workbench")),
        visible_flags=(COLLECTED,), completion_requires_steps=True,
    ))
    source.quests.append(Quest(
        "ch4_sweep_demonstration", "main", "在固定地面試一次清掃線",
        "舊廠的清掃裝置會讓標記的掩體消失。",
        "知道警示框和固定地面的位置。", SWEEP,
        (QuestStep("在裝卸帶試一次清掃線。", SWEEP, "sweep_console"),),
        visible_flags=(FLOOR,),
    ))

    source.quests.append(Quest(
        "ch4_safety_approach", "main", "穿過接線廊抵達安全臺",
        "工作帶前有一道黃線，可以在外側停下做準備。",
        "確認黃色邊界，聽清楚隊長的廣播。", BRIEFED,
        (QuestStep("穿過接線廊，在安全臺聽廣播。", BRIEFED, "safety_instruction"),),
        visible_flags=(SWEEP,),
    ))

    source.quests.append(Quest(
        "ch4_factory_work", "main", "通過清理工作帶",
        "白線會掃過測試箱和高架。可以在固定的工作臺旁等待，也可以換到另一層。",
        "在工作帶另一端查到通往原帳的路徑。", WORK_CROSSED,
        (QuestStep("避開白框，去工作帶另一端核對讀數。", WORK_CROSSED, "work_observation"),),
        visible_flags=(BRIEFED,),
    ))

    source.quests.append(Quest(
        "ch4_cleanup_battle", "main", "打開原帳辦公室",
        "清理隊長守在前方的工作廊。鷺會在高處看著固定欄杆和清掃線。",
        "清理隊長撤離後，辦公室的門會打開。", OFFICE,
        (QuestStep("通過清掃工作廊，打開辦公室。", OFFICE, "office_release"),),
        visible_flags=(WORK_CROSSED,),
    ))
    return ChapterSpec(CHAPTER_INFO, source, "ch4", dispatch, POINTS,
        dismissible_radio={WARD_SCARF},
        death_sequences=restoration_states.CH4_SEQUENCES, restoration_states=restoration_states.STATES,
        flag_defaults={**restoration_states.FLAG_DEFAULTS, "ch4_work_cover_erased": False, "ch4_arena_cover_erased": False, ATROPOS_MID: False, ATROPOS_RETREAT: False})


def main():
    spec = build_spec()
    write_documents(spec.source, CHAPTER, ROOT / "data/story_items", 400)
    missing = write_chapter(spec, ROOT / f"data/story/{CHAPTER}.json")
    for stage in (ch4_counter_note.STAGE, RETURN_STAGE, ch4_bedside_tap.STAGE, ch4_rail_handoff.STAGE, ch4_ledger_page.OFFICE, ch4_ledger_page.INSERT):
        write_stage(stage)
    return int(bool(missing))


def write_stage(stage):
    """本章自己的過場舞台；格式同第二章（縮排 1、結尾換行）。"""
    path = ROOT / f"data/cutscene/stages/{stage.ident}.json"
    path.write_text(json.dumps(stage.definition(), ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    raise SystemExit(main())
