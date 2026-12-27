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
import ch4_atropos_hints  # noqa: E402
import ch4_ward_list  # noqa: E402
from ch4_office_evidence import add_office_evidence  # noqa: E402
from ch4_pawnshop_return import STAGE as RETURN_STAGE, add_pawnshop_return  # noqa: E402
import ch4_counter_note  # noqa: E402
import dinner_staging  # noqa: E402
import ch4_ledger_page  # noqa: E402
import ch4_rail_handoff  # noqa: E402
import ch4_bedside_tap  # noqa: E402
from ch4_factory_recording import add_factory_recording  # noqa: E402
from ch1_closure import Binding, Option, ProductionSource, Quest, QuestStep, all_of, flag, grant, negate, say, set_flag  # noqa: E402
from build_ch1_story import sfx, wait  # noqa: E402
from ch4_ward_letter import add_ward_letter  # noqa: E402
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
        ("old_k", "袋口要折兩次才不會進水。來，妳自己折折看。"),
        ("rin", "裡面裝的只是影本，又不是錢。"),
        ("old_k", "影本濕掉也是沒辦法看啊。中午記得回來吃飯喔，叫鷺也一起來。"),
    ), when=negate(flag(WRAPPED)), completion=(set_flag(WRAPPED),))
    source.add("ch4_t_wrapped", "01", (
        ("old_k", "包好了就快去吧。病房那邊都有牌子，妳跟著走就會到喔。"),
    ), when=flag(WRAPPED), mode="animated")

    dispatch["egret"] = ["ch4_t_ward_intro", "ch4_t_reception_return"]
    dispatch["ward_history"] = ["ch4_t_traded_before", "ch4_t_sunday_before", "ch4_t_reception_sign"]
    dispatch["ward_sunday"] = ["ch4_t_sunday_before", "ch4_t_reception_sign"]
    source.add("ch4_t_ward_intro", "02", (
        ("egret", "棠在裡面，窗邊那床。她是我太太。"),
        ("rin", "妳沒有跟我講過妳結婚了。"),
        ("egret", "妳又沒有問我。她等一下會問妳是誰，妳就告訴她。她很快就會忘記，再問妳的話，妳就再說一次。"),
    ), when=negate(flag(SIGNED)), mode="animated", next_scene="ch4_dispatch_ward_history")
    source.add("ch4_t_traded_before", "02", (
        ("egret", "老頭子的那件事，我沒有跟別人說。等今天忙完，我陪妳回去問他。"),
    ), when=flag("ch3_told_egret_trade"), mode="animated", next_scene="ch4_dispatch_ward_sunday")
    source.add("ch4_t_sunday_before", "02", (
        ("egret", "妳不是問我禮拜天都去哪裡嗎？就是這裡。"),
    ), when=flag("sq2_sunday_heard"), mode="animated", next_scene="ch4_t_reception_sign")
    source.add("ch4_t_reception_sign", "02", (
        ("egret", "妳在這邊簽個名，我們就可以進去了。寫漂亮一點，她都會拿來看。"),
    ), options=(
        Option("sign", "簽訪客簿，準備進病房。", "ch4_t_signed", "簽好後，病房的內門會打開。"),
        Option("leave", "我想先在外面等一下。", None, "之後可以再來簽名。"),
    ), cancel_choice_on_back=True)
    source.add("ch4_t_signed", "02", (
        ("rin", "我簽好了。我寫字就是這樣，沒辦法再漂亮了。"),
        ("egret", "護士說，月報十七那一批的取件聯放在她的床頭櫃裡。妳自己跟她借。"),
    ), when=negate(flag(SIGNED)), mode="animated", completion=(set_flag(SIGNED),))
    source.add("ch4_t_reception_return", "02", (
        ("egret", "進去吧，坐在窗邊摺毛巾的那個就是她。"),
    ), when=flag(SIGNED), mode="animated")


def _living(source, dispatch):
    """ST-63：當舖、病房外櫃檯與復原館之間可以看、可以讀、可以不理的東西。不寫旗標、不給物品（留飯除外）。"""
    # 老K說先吃飯，之後桌上那份可以坐下來吃（NE-683）；吃完生命補滿，一章一次。
    dispatch["home_meal"] = ["ch4_t_home_meal"]
    source.add("ch4_t_home_meal", "CH4-4", steps=dinner_staging.later_meal(dinner_staging.CH4_ALONE), mode="animated",
        when=all_of(flag("ch4_pawnshop_homecoming_seen"), negate(flag("ch4_kept_plate_finished"))), completion=(set_flag("ch4_kept_plate_finished"),))
    dispatch["counter_note"] = ["ch4_t_counter_note"]
    note_lines = ("櫃台上壓著一張便條，是老K的字：「今天下雨，帶傘了嗎？」",
                  "同一張紙的下面，又寫了一次同樣的話，字比較歪。")
    source.add("ch4_t_counter_note", "01", tuple(("label", line) for line in note_lines), mode="animated")
    # CH4-1 留言條（ST-70）：一進當舖的開場，便條特寫自己說話、凜只認出字跡，加上鷺的來電；回訪時櫃台上的便條照舊可以再讀
    source.add("ch4_t_note_open", "01", steps=ch4_counter_note.note_steps(), mode="animated", silence_music=True)
    dispatch["shift_nurse"] = ["ch4_t_nurse_first", "ch4_t_nurse_egret_gone", "ch4_t_nurse_signed"]
    source.add("ch4_t_nurse_first", "02", (
        ("shift_nurse", "我今天早到了二十分鐘！電梯沒有泡水，我真的好感動。"),
        ("shift_nurse", "妳看床頭的燈，黃色的就可以過去探病，白色的先不要去吵他們。"),
        ("rin", "如果她不想理我怎麼辦？"),
        ("shift_nurse", "那妳就先在門邊站一下。等她想跟妳講話，她就會看妳了。"),
    ), when=negate(flag(SIGNED)), mode="animated")
    source.add("ch4_t_nurse_signed", "02", (
        ("shift_nurse", "妳可以進去了。她如果沒有馬上回答，妳就再等她一下。"),
    ), when=flag(SIGNED), mode="animated")
    source.add("ch4_t_nurse_egret_gone", "02", (
        ("shift_nurse", "鷺今天怎麼還沒有簽退？妳等一下看到她，幫我跟她講一聲。"),
    ), when=all_of(flag(SIGNED), flag(EGRET_GONE)), mode="animated")
    # 第三章的便當盒後來怎麼了（NE-614）：放回去、當掉、還帶在身上，各說一次；條件在關卡的人物資料裡。
    source.add("ch4_t_lunchbox_nurse_returned", "02", (
        ("shift_nurse", "老賈這禮拜十二點都自己坐下來吃飯欸，我們全部看傻了。"),), mode="animated")
    source.add("ch4_t_lunchbox_nurse_pawned", "02", (
        ("shift_nurse", "老賈中午一直去摸那個架子，問他找什麼，他說他也不知道。"),
        ("rin", "架子上本來放什麼？"),
        ("shift_nurse", "一個便當盒吧？我剛來的時候就在那裡了。")), mode="animated")
    source.add("ch4_t_lunchbox_nurse_kept", "02", (
        ("shift_nurse", "那個便當盒還在妳那裡喔？老賈最近都用湯碗，灑得到處都是。"),), mode="animated")
    # 從輸送帶上拿到病房的單子（NE-613）；拿到以後怎麼處理由 NE-614 接。
    source.add("ch4_t_list_pickup", "08", (("rin", "這是病房的單子，怎麼會丟在這裡？"),), mode="animated")
    dispatch["lost_box"] = ["ch4_t_lost_box"]
    source.add("ch4_t_lost_box", "07", (
        ("label", "失物招領箱裡有一隻左手手套、一副耳機，還有一張寫著「明天見」的電影票根。"),
        ("label", "箱子側面貼著一行字：復原完的人常常忘了自己帶了什麼來，請慢慢找。"),
    ), mode="animated")


def _ward(source, dispatch):
    dispatch["linden"] = ["ch4_t_linden_meet", "ch4_t_linden_egret_gone", "ch4_t_linden_slip_taken", "ch4_t_linden_revisit"]
    # CH4-2 你好，我是鷺（ST-70）：病房舞台演出，原本三句台詞與完成旗標不變
    ch4_bedside_tap.add_bedside(source, when=negate(flag(CONSENT)), completion=(set_flag(CONSENT),))
    source.add("ch4_t_linden_revisit", "03", (
        ("linden", "妳要的在下層，妳直接拿就好。上層那封信，我不知道是誰放的。"),
    ), when=flag(CONSENT), mode="animated")
    source.add("ch4_t_linden_slip_taken", "03", (
        ("linden", "妳拿到了喔？那就好。妳要不要坐一下？毛巾我快摺完了。"),
    ), when=all_of(flag(CONSENT), flag(COLLECTED)), mode="animated")
    source.add("ch4_t_linden_egret_gone", "03", (
        ("linden", "剛剛有一個人講笑話給我聽，妳有看到她嗎？我想再聽一次。"),
    ), when=all_of(flag(CONSENT), flag(EGRET_GONE)), mode="animated")
    source.add("ch4_t_visit_first", "03", (
        ("rin", "她在窗邊，我先去問她一下。"),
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
        ("rin", "走廊那邊的教學我還沒有看。"),
    ), when=negate(flag(DESK)), mode="animated")
    source.add("ch4_t_missing_voice", "06", (
        ("rin", "窗邊那邊的教學我還沒有看。"),
    ), when=negate(flag(VOICE)), mode="animated")
    available = all_of(flag(CONSENT), flag(DESK), flag(VOICE), negate(flag(COLLECTED)))
    source.add("ch4_t_open_cabinet", "06", (
        ("rin", "要敲桌子，還要哼歌。是哪一個要先？"),
    ), when=available, options=(
        Option("sequence", "先敲三下，燈亮後再按收音鍵。", "ch4_t_take_slip", "照兩段示範的順序。"),
        Option("voice_first", "先按收音鍵，再敲桌緣。", "ch4_t_wrong_order", "先出聲音，再敲。"),
        Option("single_tap", "敲一下，再按收音鍵。", "ch4_t_wrong_order", "只敲一下。"),
        Option("leave", "先不動櫃子。", None, "兩段示範都能重看。"),
    ), cancel_choice_on_back=True)
    source.add("ch4_t_wrong_order", "06", (
        ("rin", "燈又暗掉了，我再試一次。"),
    ), mode="animated", next_scene="ch4_t_open_cabinet")
    source.add("ch4_t_take_slip", "06", (
        ("rin", "先敲三下，等燈亮了再哼。嗯嗯嗯。"),
        ("linden", "打開了！可是妳唱得好難聽喔。那張妳就拿去吧。"),
        ("rin", "是舊廠代收的。上面連是誰收的都沒有寫。"),
    ), when=available, mode="animated", completion=(grant(DOCUMENT), set_flag(COLLECTED)))
    source.add("ch4_t_read_slip_again", "06", (
        ("rin", "取件聯拿到了。可是上層那封信她好像還沒看。"),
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
    dispatch["ali"] = ["ch4_t_ali_egret_gone", "ch4_t_tip_known", "ch4_t_shift_tip"]
    source.add("ch4_t_shift_tip", "07", (
        ("ali", "我剛剛聽客人說，天穹的人換班的時候才會去舊廠點箱子。那邊有一個時鐘不會動，旁邊的側門沒有鎖。"),
        ("rin", "可是這張沒有寫是誰收的。"),
        ("ali", "側門的牆上有貼班表，妳去對一下號碼就知道了。鷺姐呢？妳們兩個有沒有吃飯？"),
    ), when=all_of(flag(COLLECTED), negate(flag(TIP))), completion=(set_flag(TIP),))
    source.add("ch4_t_tip_known", "07", (
        ("ali", "班表就貼在牆上，旁邊有一個不會動的時鐘。妳自己要小心一點。"),
    ), when=flag(TIP), mode="animated")
    source.add("ch4_t_ali_egret_gone", "07", (
        ("ali", "妳怎麼一個人回來？妳……，妳先坐，我去幫妳盛湯。"),
    ), when=all_of(flag(TIP), flag(EGRET_GONE)), mode="animated")

    dispatch["shift_board"] = ["ch4_t_manifest_revisit", "ch4_t_match_manifest"]
    ready = all_of(flag(TIP), flag(COLLECTED), negate(flag(MATCHED)))
    source.add("ch4_t_match_manifest", "07", (
        ("rin", "班表上有兩批，哪一批才是病房的？"),
    ), when=ready, options=(
        Option("nineteen", "十九批次，倉庫例行送件。", "ch4_t_wrong_manifest", "班表上寫的是一般倉庫。"),
        Option("seventeen", "月報十七，轉介批次。", "ch4_t_manifest_matched", "取件聯上寫的是這一批。"),
        Option("leave", "先收起手上的紙。", None, "之後可以再回來對。"),
    ), reference_items=(DOCUMENT,), cancel_choice_on_back=True)
    source.add("ch4_t_wrong_manifest", "07", (
        ("rin", "不對，這批是送去一般倉庫的。"),
    ), mode="animated", next_scene="ch4_t_match_manifest")
    source.add("ch4_t_manifest_matched", "07", (
        ("rin", "是第十七批，就是從這個門送進去的。"),
    ), when=ready, mode="animated", completion=(set_flag(MATCHED),))
    source.add("ch4_t_manifest_revisit", "07", (
        ("rin", "我已經對過了，從貨門進去就好。"),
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
        ("rin", "牌子外面這邊的地板不會動。"),
        ("lamp", "前面就是清掃線了。妳不要靠太近，被它掃到的東西都會不見。"),
        ("rin", "這張桌子旁邊掃不到，可以躲。"),
    ), when=negate(flag(FLOOR)), completion=(set_flag(FLOOR),))
    source.add("ch4_t_workbench_return", "08", (
        ("rin", "從維修道可以走回外面。"),
    ), when=flag(FLOOR), mode="animated")


def _sweep_demo(source, dispatch):
    dispatch["sweep_console"] = ["ch4_t_sweep_return", "ch4_t_demo_sweep", "ch4_t_sweep_unready"]
    source.add("ch4_t_sweep_unready", "08", (
        ("rin", "我還不知道哪一塊地板會動，先去工作臺那邊看清楚。"),
    ), when=negate(flag(FLOOR)), mode="animated")
    source.add("ch4_t_demo_sweep", "08", steps=(
        sfx("telegraph", -12),
        wait(1.2),
        say("lamp", "妳看，燈照到的箱子等一下會被清掉。妳站在牌子外面就沒事。"),
    ), when=all_of(flag(FLOOR), negate(flag(SWEEP))), mode="animated", completion=(set_flag(SWEEP),))
    source.add("ch4_t_sweep_return", "08", (
        ("rin", "箱子不見了，可是地板還在。"),
    ), when=flag(SWEEP), mode="animated")


def _factory_safety(source, dispatch):
    # 第一次撿到磁軌槍時播一次（清理線安全臺；玩法線的武器取得資料指到這個場景）
    source.add("ch4_railgun_pickup", "09", (("rin", "這把連牆都打得穿。"),), mode="bubbles")
    dispatch["safety_instruction"] = ["ch4_t_safety_instruction", "ch4_t_safety_replay"]
    source.add("ch4_t_safety_instruction", "09", (
        ("factory_pa", "這一班的原帳要留在辦公室。所有人退到黃線外，清理程序已經開始。"),
        ("egret", "那本帳應該有寫日期吧？我想知道棠是哪一天忘記我的。"),
        ("rin", "就算知道是哪一天又能怎麼樣？"),
        ("egret", "我想知道，那天我在做什麼。"),
        ("egret", "我先上去幫妳看。小鬼，我叫妳跑，妳就要趕快跑。"),
        ("rin", "可是上面沒有地方可以躲。我們等那個隊長走開再上去吧。"),
    ), when=negate(flag(BRIEFED)), mode="animated", completion=(set_flag(BRIEFED),))
    source.add("ch4_t_safety_replay", "09", (
        ("lamp", "過了黃線就是工作帶了。妳要是想先回去，可以從員工門走回裝卸帶。"),
    ), when=flag(BRIEFED), mode="animated")
    dispatch["safety_catch"] = ["ch4_t_safety_catch", "ch4_t_safety_open"]
    source.add("ch4_t_safety_catch", "09", (
        ("rin", "門打開了，回去的時候就不用再繞路了。"),
    ), when=negate(flag(SHORTCUT)), mode="animated", completion=(set_flag(SHORTCUT),))
    source.add("ch4_t_safety_open", "09", (
        ("rin", "從這邊可以走回裝卸帶。"),
    ), when=flag(SHORTCUT), mode="animated")


def _work_lane(source, dispatch):
    dispatch["work_observation"] = ["ch4_t_work_observation", "ch4_t_work_crossed"]
    source.add("ch4_t_work_observation", "09", (
        ("lamp", "它會先掃下面，再掃上面。妳看到白框，就趕快換一層！"),
        ("rin", "原帳在樓上的辦公室，要從前面那條走廊過去。"),
    ), when=negate(flag(WORK_CROSSED)), mode="animated", completion=(set_flag(WORK_CROSSED),))
    source.add("ch4_t_work_crossed", "09", (
        ("rin", "我過來了。還好腳沒有被它掃掉。"),
    ), when=flag(WORK_CROSSED), mode="animated")


def _cleanup_battle(source, dispatch):
    # CH4-3 前半：欄杆旁的舞台演出（ST-70）；觸發、完成旗標與靜音和原本的疊加對話相同
    ch4_rail_handoff.add_rail_handoff(source, dispatch, when=all_of(flag(ATROPOS_MID), negate(flag(EGRET_GONE))),
                                      completion=(set_flag(TERMINAL_DENIED), set_flag(EGRET_GONE)))
    dispatch["office_release"] = ["ch4_t_work_retreat"]
    source.add("ch4_t_work_retreat", "11", (
        ("lamp", "他們都走了。門是開著的。"),
        ("rin", "她說……，她說在樓上。我要去樓上。"),
    ), when=all_of(flag(ATROPOS_RETREAT), flag(EGRET_GONE), negate(flag(OFFICE))), mode="animated",
        completion=(set_flag(OFFICE),))


def build_spec():
    source = ProductionSource(flag_defaults={})
    source.speakers = {
        "factory_terminal": {"name": "復原終端", "name_ja": "復元端末", "name_en": "Restoration Terminal",
                             "color": "#cad8dd", "portrait": "res://art/portraits/system.png"},
        "factory_pa": {"name": "廠內廣播", "name_ja": "工場の放送", "name_en": "Factory PA",
                       "color": "#e4bd91", "portrait": "res://art/portraits/atropos.png"},
        "linden": {"name": "棠", "name_ja": "棠", "name_en": "Linden",
                   "color": "#c0d3c8", "portrait": "res://art/portraits/linden.png"},
        "ward_demo": {"name": "護理示範", "name_ja": "看護のお手本", "name_en": "Nurse's Demonstration",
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
    ch4_atropos_hints.install(source, dispatch)
    ch4_ward_list.install(source)
    add_pawnshop_return(source, dispatch)
    route_back_to_choices(source, dispatch, "ch4")
    source.bindings.update({
        binding: Binding("npc" if binding in ("old_k", "egret", "ali", "egret_at_rail", "shift_nurse", ch4_atropos_hints.HAND) else "object", CHAPTER,
                         f"res://data/npcs/ch4_{binding}.tres")
        for binding in POINTS
    })
    source.quests.append(Quest(
        "ch4_ward_visit", "main", "帶回執去病房找鷺",
        "約好的禮拜天到了。鷺在夾層病房外面的櫃檯等你。",
        "", CONSENT,
        (QuestStep("請老K把回執裝進防水袋。", WRAPPED, "old_k"),
         QuestStep("去外櫃檯找鷺簽訪客簿。", SIGNED, "egret"),
         QuestStep("到雨窗旁問棠能不能借取件聯。", CONSENT, "linden")),
    ))
    source.quests.append(Quest(
        "ch4_ward_investigation", "main", "打開床頭櫃，拿公用取件聯",
        "棠答應借取件聯。櫃子怎麼開，護士留了兩段示範。",
        "", COLLECTED,
        (QuestStep("看走廊桌邊的示範。", DESK, "desk_demo"),
         QuestStep("到窗邊上層看收音機的示範。", VOICE, "voice_demo"),
         QuestStep("回床頭櫃，照兩段示範打開櫃子。", COLLECTED, "cabinet")),
        visible_flags=(CONSENT,), completion_requires_steps=True,
    ))
    source.quests.append(Quest(
        "ch4_factory_entry", "main", "帶取件聯去找舊廠的貨門",
        "取件聯上寫著舊廠代收。阿梨知道換班的人從哪裡進去。",
        "", FLOOR,
        (QuestStep("到復原館問阿梨換班的事。", TIP, "ali"),
         QuestStep("到舊廠外門，拿取件聯對班表。", MATCHED, "shift_board"),
         QuestStep("到裝卸帶看清掃會掃到哪裡。", FLOOR, "workbench")),
        visible_flags=(COLLECTED,), completion_requires_steps=True,
    ))
    source.quests.append(Quest(
        "ch4_sweep_demonstration", "main", "先試一次清掃線",
        "清掃線掃過去，東西就不見了。先拿一個箱子試試看。",
        "", SWEEP,
        (QuestStep("在裝卸帶試一次清掃線。", SWEEP, "sweep_console"),),
        visible_flags=(FLOOR,),
    ))

    source.quests.append(Quest(
        "ch4_safety_approach", "main", "穿過接線廊，到安全臺",
        "工作帶前面有一條黃線，在黃線外面可以先準備。",
        "", BRIEFED,
        (QuestStep("穿過接線廊，在安全臺聽廣播。", BRIEFED, "safety_instruction"),),
        visible_flags=(SWEEP,),
    ))

    source.quests.append(Quest(
        "ch4_factory_work", "main", "通過清理工作帶",
        "原帳辦公室在工作帶的另一頭。白線會掃過上面的高架，可以躲在工作臺旁邊，也可以換一層走。",
        "", WORK_CROSSED,
        (QuestStep("避開白框，到工作帶另一頭看讀數。", WORK_CROSSED, "work_observation"),),
        visible_flags=(BRIEFED,),
    ))

    source.quests.append(Quest(
        "ch4_cleanup_battle", "main", "打開原帳辦公室",
        "清理隊長守在前面的工作廊。鷺會在高處幫你看著。",
        "", OFFICE,
        (QuestStep("通過清掃工作廊，打開辦公室。", OFFICE, "office_release"),),
        visible_flags=(WORK_CROSSED,),
    ))
    return ChapterSpec(CHAPTER_INFO, source, "ch4", dispatch, POINTS,
        death_sequences=restoration_states.CH4_SEQUENCES, restoration_states=restoration_states.STATES,
        respawn_scenes=ch4_atropos_hints.respawn(EGRET_GONE, ATROPOS_RETREAT), cause_counters={ch4_atropos_hints.CAUSE: ch4_atropos_hints.LOSSES},
        flag_defaults={**restoration_states.FLAG_DEFAULTS, **ch4_atropos_hints.FLAG_DEFAULTS, **ch4_ward_list.FLAG_DEFAULTS, "ch4_work_cover_erased": False, "ch4_arena_cover_erased": False, ATROPOS_MID: False, ATROPOS_RETREAT: False})


def main():
    spec = build_spec()
    write_documents(spec.source, CHAPTER, ROOT / "data/story_items", 400)
    missing = write_chapter(spec, ROOT / f"data/story/{CHAPTER}.json")
    for stage in (ch4_counter_note.STAGE, RETURN_STAGE, dinner_staging.CH4_ALONE, ch4_bedside_tap.STAGE, ch4_rail_handoff.STAGE, ch4_ledger_page.OFFICE, ch4_ledger_page.INSERT):
        write_stage(stage)
    return int(bool(missing))


def write_stage(stage):
    """本章自己的過場舞台；格式同第二章（縮排 1、結尾換行）。"""
    path = ROOT / f"data/cutscene/stages/{stage.ident}.json"
    path.write_text(json.dumps(stage.definition(), ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    raise SystemExit(main())
