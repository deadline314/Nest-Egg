"""病房的寄放清單（NE-614 第四章）：在安全臺的工作檯上用鉛筆塗出字，決定拿回去、投進回收櫃還是帶著。

台詞由故事線寫（story-NE-614-ch4）。東西換手、旗標與塗字的玩法在 game/level/ward_list_loop.gd；沒拿也走得完主線。
撿起來那一句（ch4_t_list_pickup）在 build_ch4_story.py。
"""
from __future__ import annotations

from ch1_closure import flag, item, set_flag

LIST = "ch4_ward_list"
RETURNING = "ch4_ward_list_returning"   # 說好要拿回去給護理員
FLAG_DEFAULTS = {"ch4_ward_list_choice": "unset", RETURNING: False, "ch4_ward_list_returned": False, "ch4_ward_list_sold": False,
                 "ch4_umbrella_rack_seen": False, "ch4_staff_stairs_open": False}
RECYCLER = "recycler"


def install(source) -> None:
    source.speakers[RECYCLER] = {"name": "天穹回收櫃", "name_ja": "天穹回収ボックス", "name_en": "Skydome Return Box",
                                 "color": "#a9c4d8", "portrait": "res://art/portraits/system.png"}
    # 前三段在工作檯近看的畫面裡說（game/minigames/counter/ward_list_counter.gd）：字塗出來了才讀得到。
    source.add("ch4_t_list_look", "09", (
        ("label", "病房寄放物品清單。前面三格被擦掉了，只剩圍巾、手套、電影票根幾個字的痕跡。"),
        ("label", "最後一格擦了三次，還看得到字：禮拜天的訪客，傘一把，走的時候拿。"),
        ("rin", "這把是妳的吧？"),
        ("egret", "對啊，我每個禮拜天都放在那邊，今天也是。"),
        ("rin", "那妳等一下回去不要忘記拿。")), mode="animated")
    source.add("ch4_t_list_choice", "09", steps=({"do": "choice", "text": "這張清單要怎麼辦？", "default": "keep", "options": [
        {"id": "return", "text": "拿回去給護理員", "target": "ch4_t_list_return"},
        {"id": "sell", "text": "投進天穹的回收櫃"},
        {"id": "keep", "text": "先帶在身上", "target": "ch4_t_list_keep"}]},), mode="animated")
    source.add("ch4_t_list_return", "09", (
        ("rin", "我等一下拿回去給她們。"),
        ("egret", "那妳順便幫我看一下，傘還在不在。")), mode="animated", completion=(set_flag(RETURNING),))
    source.add("ch4_t_list_keep", "09", (
        ("rin", "他們是從上面一格一格擦下來的。"),
        ("egret", "那下一個就輪到我的傘了。")), mode="animated")
    source.add("ch4_t_list_sell", "09", (
        (RECYCLER, "收到清單一張，酬金已發放，謝謝您的配合。"),
        ("egret", "喂，我的傘還寫在上面欸。"),
        ("rin", "傘在病房，又不會跟著不見。")), mode="animated")
    source.add("ch4_t_list_nurse", "02", (
        ("shift_nurse", "妳在哪裡找到的？這張我們補寫了三次，每次都被擦掉。"),
        ("rin", "誰擦的？"),
        ("shift_nurse", "清理隊的隊長啊。有一次沒擦乾淨，人都走到電梯口了，又跑回來擦。"),
        ("shift_nurse", "妳要回舊廠的話，走員工梯比較近，鑰匙給妳。")), when=item(LIST), mode="animated")
    source.add("ch4_b_list_next", "09", (("rin", "單子上這一格，字變淡了。"),), mode="bubbles")
    source.add("ch4_t_list_rack_returned", "11", (
        ("shift_nurse", "禮拜天那把傘還在架子上，妳要幫她拿回去嗎？"),
        ("rin", "先放著吧……")), when=flag("ch4_ward_list_returned"), mode="animated")
    source.add("ch4_t_list_rack_sold", "11", (
        ("shift_nurse", "架子上有一把傘，斷了兩根骨頭，單子上找不到。妳知道是誰的嗎？"),
        ("rin", "知道……")), when=flag("ch4_ward_list_sold"), mode="animated")
    source.add("ch4_t_list_rack_kept", "11", (
        ("label", "傘架上只有一把傘，斷了兩根傘骨，傘面還是濕的。"),
        ("rin", "走的時候拿……")), when=item(LIST), mode="animated")
