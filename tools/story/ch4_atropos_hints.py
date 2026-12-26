"""4.07～4.09 進清掃工作廊之前的三處提示、她回頭收尾時的一句話，與連輸三次後耳機裡的話（NE-609）。

提示都只是那個地方本來就有的東西：換班口喝茶的搬運工、裝卸帶切得很平的貨架、安全臺劃掉三次的點貨單。
沒有人說那是誰、會不會打起來、該怎麼做；沒看也打得過。位置在 tools/level/build_ch4.py 的 POINTS。
"""
from __future__ import annotations

from ch1_closure import all_of, flag, grant, negate, set_flag

HAND, SHELF, LIST = "loading_hand", "cut_shelf", "recount_list"
MATE = "loading_mate"
RADIO = "ward_radio"
PAPER = "ch4_recount_list"
TAKEN = "ch4_recount_list_taken"
LOSSES = "ch4_atropos_losses"           # 輸給裁幾次（章節的 cause_counters）
CAUSE = "atropos_"                      # 她每一種傷害的來源名稱都這樣開頭
THIRD = 3
UNFINISHED = "ch4_atropos_unfinished"   # data/bosses/atropos.json 的 hooks.unfinished_scene
DARK_TALK = "ch4_b_atropos_dark"   # data/bosses/atropos.json 第二階段 beat 的 talk
FLAG_DEFAULTS = {LOSSES: 0}
WITH_EGRET, ALONE = "ch4_t_arena_third_loss", "ch4_t_arena_third_loss_alone"


def respawn(egret_gone, retreat) -> list:
    return [{"scene": scene, "min_deaths": THIRD, "counter": LOSSES, "when": all_of(state, negate(flag(retreat)))}
            for scene, state in ((WITH_EGRET, negate(flag(egret_gone))), (ALONE, flag(egret_gone)))]


def install(source, dispatch) -> None:
    source.speakers[HAND] = {"name": "搬運工", "name_en": "Loader", "name_ja": "荷役の人", "color": "#c9b48a",
                             "portrait": "res://art/portraits/night_worker.png"}
    source.speakers[MATE] = {"name": "同事", "name_en": "Coworker", "name_ja": "同僚", "color": "#9fb0c8",
                             "portrait": "res://art/portraits/resident.png"}
    # 走過去就聽得到（ST-90 的 5-1）；動作寫在 data/street_acts/ch4_half_crate.json。
    source.add("ch4_b_half_crate", "07", (
        (HAND, "我上次剩半箱沒搬，想說明天再弄就好。"),
        (MATE, "後來呢？"),
        (HAND, "我們隊長半夜自己跑回來搬完了。"),
    ), mode="bubbles")
    source.add("ch4_b_half_crate_lunch", "07", ((HAND, "我的便當放在旁邊，也一起不見了。"),), mode="bubbles")
    source.add("ch4_t_loading_hand", "07", ((HAND, "妳如果要叫吃的，不要叫滷肉飯，今天的很鹹。"),), mode="animated")
    dispatch[HAND] = ["ch4_t_loading_hand"]

    # 病房床邊的收音機（ST-90 的 7-1）；動作寫在 data/street_acts/ch4_song_request.json。
    source.speakers[RADIO] = {"name": "電台", "name_en": "Radio", "name_ja": "ラジオ", "color": "#a9b4c8",
                              "portrait": "res://art/portraits/system.png"}
    source.add("ch4_b_song_request", "05", (
        (RADIO, "下一首《借傘謠》，守衛室點的。"),
        (RADIO, "他每個禮拜都點這首。"),
    ), mode="bubbles")

    source.add("ch4_t_cut_shelf", "08", (
        ("label", "貨架從中間被切掉了，切口很平，只剩最後一截還站著。"),
        ("label", "地上的腳印走到門口，又走回貨架前面，來回好幾趟。"),
        ("rin", "前面都切得好整齊，這邊怎麼只剩一半？"),
    ), mode="animated")
    dispatch[SHELF] = ["ch4_t_cut_shelf"]

    source.documents[PAPER] = {
        "name": "劃掉三次的點貨單", "description": "同一行寫了三次，也劃掉了三次。",
        "body": "三號貨架已經清完。（這行劃掉了）三號貨架已經清完。（這行劃掉了）三號貨架已經清完。（這行劃掉了）最後一格擦過好多遍，紙都快破了。最下面寫著：線裡面的都算，不用問是誰的。",
        "icon": "doc_recount", "source_actor": f"ch4_{LIST}",
    }
    source.add("ch4_t_recount_list", "09", (("rin", "所以到底是清完了沒？"),), when=negate(flag(TAKEN)), mode="animated",
               completion=(grant(PAPER), set_flag(TAKEN)))
    dispatch[LIST] = ["ch4_t_recount_list"]

    source.speakers["atropos"] = {"name": "裁", "name_en": "Atropos", "name_ja": "裁", "color": "#e4bd91",
                                  "portrait": "res://art/portraits/atropos.png"}
    source.add(UNFINISHED, "10", (("atropos", "那邊還有一半沒清完。"),), mode="bubbles")
    # 停電那一段說的話（ST-98）。
    source.add(DARK_TALK, "10", (
        ("rin", "她就死在妳面前，妳連看都不看一眼。"),
        ("atropos", "那一份已經做完了。"),
        ("rin", "她叫鷺。"),
        ("atropos", "名單上只有編號。……還剩一份。")), mode="bubbles")

    source.add(WITH_EGRET, "10", (
        ("egret", "小鬼，妳先坐一下，喘口氣再上去。"),
        ("egret", "棠以前切蘿蔔，剩一小塊沒切完，她半夜還會爬起來切。"),
    ), mode="radio")
    source.add(ALONE, "11", (
        ("lamp", "妳先坐一下，不要急著站起來。"),
        ("lamp", "鷺姐早上傳了一句話給我，只打到一半。……我本來想等她回來再問的。"),
    ), mode="radio")
