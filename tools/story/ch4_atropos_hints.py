"""4.07～4.09 進清掃工作廊之前的三處提示、她回頭收尾時的一句話，與連輸三次後耳機裡的話（NE-609）。

提示都只是那個地方本來就有的東西：換班口喝茶的搬運工、裝卸帶切得很平的貨架、安全臺抄了三遍的點貨單。
沒有人說那是誰、會不會打起來、該怎麼做；沒看也打得過。位置在 tools/level/build_ch4.py 的 POINTS。
"""
from __future__ import annotations

from ch1_closure import all_of, flag, grant, negate, set_flag

HAND, SHELF, LIST = "loading_hand", "cut_shelf", "recount_list"
MET = "ch4_loading_hand_met"
PAPER = "ch4_recount_list"
TAKEN = "ch4_recount_list_taken"
LOSSES = "ch4_atropos_losses"           # 輸給裁幾次（章節的 cause_counters）
CAUSE = "atropos_"                      # 她每一種傷害的來源名稱都這樣開頭
THIRD = 3
UNFINISHED = "ch4_atropos_unfinished"   # data/bosses/atropos.json 的 hooks.unfinished_scene
FLAG_DEFAULTS = {LOSSES: 0}
WITH_EGRET, ALONE = "ch4_t_arena_third_loss", "ch4_t_arena_third_loss_alone"


def respawn(egret_gone, retreat) -> list:
    return [{"scene": scene, "min_deaths": THIRD, "counter": LOSSES, "when": all_of(state, negate(flag(retreat)))}
            for scene, state in ((WITH_EGRET, negate(flag(egret_gone))), (ALONE, flag(egret_gone)))]


def install(source, dispatch) -> None:
    source.speakers[HAND] = {"name": "搬運工", "name_en": "Loader", "name_ja": "荷役の人", "color": "#c9b48a",
                             "portrait": "res://art/portraits/night_worker.png"}
    source.add("ch4_t_loading_hand", "07", (
        (HAND, "我們那班有一個人，看到東西做一半就受不了。"),
        (HAND, "上次我剩半箱還沒搬，她都走到門口了，又自己跑回來弄。"),
        ("rin", "那不是很好嗎？有人幫你做完。"),
        (HAND, "好什麼。我的便當放在旁邊，也一起被她弄不見了。"),
    ), when=negate(flag(MET)), mode="animated", completion=(set_flag(MET),))
    source.add("ch4_t_loading_hand_revisit", "07", ((HAND, "妳如果要叫吃的，不要叫滷肉飯，今天的很鹹。"),), when=flag(MET), mode="animated")
    dispatch[HAND] = ["ch4_t_loading_hand", "ch4_t_loading_hand_revisit"]

    source.add("ch4_t_cut_shelf", "08", (
        ("label", "貨架從中間被切掉了，切口很平，只剩最後一截還站著。"),
        ("label", "地上有一排腳印走到門口，又走回來。"),
        ("rin", "……都要走了，還回來看它。"),
    ), mode="animated")
    dispatch[SHELF] = ["ch4_t_cut_shelf"]

    source.documents[PAPER] = {
        "name": "抄了三遍的點貨單", "description": "同一張單子抄了三遍，前兩遍都劃掉了。",
        "body": "第一遍少抄一行，整張劃掉。第二遍寫到一半，也劃掉。第三遍每一行都打了勾。最下面寫著：線裡面的都算，不用問是誰的。",
        "icon": "doc_stub", "source_actor": f"ch4_{LIST}",
    }
    source.add("ch4_t_recount_list", "09", (("rin", "同一張單子，抄了三遍……"),), when=negate(flag(TAKEN)), mode="animated",
               completion=(grant(PAPER), set_flag(TAKEN)))
    dispatch[LIST] = ["ch4_t_recount_list"]

    source.speakers["atropos"] = {"name": "裁", "name_en": "Atropos", "name_ja": "裁", "color": "#e4bd91",
                                  "portrait": "res://art/portraits/atropos.png"}
    source.add(UNFINISHED, "10", (("atropos", "……還剩一截。"),), mode="bubbles")

    source.add(WITH_EGRET, "10", (
        ("egret", "小鬼，先坐一下。帳本又不會長腳。"),
        ("egret", "棠以前切蘿蔔也是這樣，剩一小塊她就睡不著。"),
    ), mode="radio")
    source.add(ALONE, "11", (
        ("lamp", "妳先坐下來，把鞋子裡的水倒掉。我在這裡。"),
        ("rin", "……嗯。"),
    ), mode="radio")
