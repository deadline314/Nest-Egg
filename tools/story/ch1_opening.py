"""開場後第一圈的台詞（NE-637；稿子的由來見 design/28-opening-and-unlocks 第 3、4 節）：巷底撿到湯票，回當舖選還、當、留，老K換鞋底的電池。

什麼時候播、選完寫什麼旗標在 game/level/opening_errand.gd，這裡只有台詞與接續；當舖兩段的走位在 shop_staging.py。
日文與英文在 tools/story/i18n/ch1_kasa.json。湯票沒被撿到就不會有任何一段播出來。
"""
from __future__ import annotations

import shop_staging
from build_ch1_story import fade, say, wait

SPEAKERS = {
    "blade_collector": {"name": "拿刀的收帳人", "color": "#d9b23c", "portrait": "res://art/portraits/system.png"},
    "courier": {"name": "送件的人", "color": "#a9c7b0", "portrait": "res://art/portraits/system.png"},
}
# 和 data/story_items/ch1_soup_ticket.tres 的當價同一個數字（OpeningErrandSuite 會比對程式）。
PAWN_CREDITS = 20
BATTERY = "ch1_o_battery"
# opening_errand.gd 與街道、倉庫的機關寫入；ability_dash、ability_block 由功能開放表（data/unlocks.json）宣告。
FLAGS = ("ch1_ticket_returning", "ch1_ticket_pawned", "ch1_ticket_kept", "ch1_ticket_returned", "ch1_opening_done",
         "ch1_ticket_found", "ch1_street_checked")
# 換好電池，或從舊進度走進來的人，都可以出門與去後院。
DERIVED = {"ch1_shop_open": {"any": [{"flag": name, "equals": True} for name in
                                     ("ch1_opening_done", "ch1_prologue_done", "ch1_prologue_skipped", "ch1_dinner_done")]}}


def _after(*flags) -> dict:
    return {"all": [{"flag": name, "equals": True} for name in flags]}


# 換了順序之後，這些場景要等前面的事發生過才播。
WHEN = {
    "ch1_o_blocked": {"not": {"flag": "ch1_heard_brief", "equals": True}},
    "ch1_b_dinner": _after("ch1_prologue_exit"),
    "ch1_g06_lamp": _after("ch1_heard_brief"),
    "ch1_g06_tip_slide": _after("ch1_heard_brief"),
    "ch1_g06_tip_blade": _after("ch1_heard_brief", "weapon_blade_taken"),
}

BUBBLES = {
    "ch1_o_gap": (("rin", "他剛剛就是從這裡摔下去的。牆邊那麼濕，難怪他抓不住。"),),
    "ch1_o_lamp": (("rin", "箱子都掉到水裡了，他們還在上面找。"),),
    "ch1_o_ticket": (("rin", "其他傳單都泡爛了。這張有包塑膠袋，還是乾的。"),),
    # 後院練習場的入口，路過才說，不用去也走得完（NE-637）。
    "ch1_o_yard": (("old_k", "後面剛收了一批靶，妳有空再幫我試一下。"),),
    "ch1_o_blocked": (("rin", "路口整個封死了，菜車開不進來。先回去跟老K說。"),),
    "ch1_o_blade": (("blade_collector", "欸，那把刀我還在分期！"),),
    "ch1_t_courier": (("courier", "妳有沒有看到我的箱子？我知道我要送東西，送去哪裡我忘了。"),),
}
TALKS = {
    "ch1_o_battery_lit": (
        ("rin", "比之前還亮欸。這顆電池是哪裡來的？"),
        ("old_k", "我那支手電筒的啊。"),
        ("rin", "那你晚上要用怎麼辦？"),
        ("old_k", "晚上我都在睡覺啊。菜車到現在還沒來，妳去街上幫我看一下。"),
        ("old_k", "電話亭要走進去按才算數，路過的不算，妳每次都忘記。")),
    # 換好電池還沒滑：去推門或找他說話都是這一句。滑過以後找他說話是下一句。
    "ch1_o_try_first": (("old_k", "妳先滑一下我看看。"),),
    "ch1_o_ask_cart": (("old_k", "菜車還沒來，妳去街上幫我看一下。"),),
    # 後三句是鷺原本在後院打來的那通電話（prologue_source 的 ch1_p06_call），一字不改。
    "ch1_o_call": (
        ("rin", "收帳的把路口封起來了，菜車開不進來。"),
        ("old_k", "沒關係啦，冰箱裡還有菜。"),
        ("egret", "小鬼，我在妳家屋頂。有個工作給妳做，吃飽之後再上來。"),
        ("rin", "妳就不能走一次正門？"),
        ("old_k", "妳叫她也下來一起吃啦，我飯煮太多了喔。")),
    "ch1_o_guard_note": (("note", "護板用完掛回來，下一班還要戴。"),),
    "ch1_t_tk_flyer_return": (
        ("flyer", "妳有看到一個送件的嗎？他說晚上會再拿一箱傳單來，我等到現在。"),
        ("rin", "送件的摔到水裡了。傳單都泡爛了，我只撿到這張。"),
        ("flyer", "有這張就好啦。我就跟他們說傳單發完了，他們又不會去數。")),
    "ch1_t_tk_worker_pawned": (("dock_worker", "老K給了我一張湯票，妳要不要也喝一口？"),),
    "ch1_t_tk_flyer_kept": (
        ("flyer", "妳有看到一個送件的嗎？他說晚上會再拿一箱傳單來，我等到現在。"),
        ("rin", "他摔到水裡，箱子也泡爛了。"),
        ("flyer", "人沒事就好。那我今天先不等了。")),
}
# 選完在櫃台說的話，最後一行是老K記的帳（付錢的欄位照樣空著）。
ANSWERS = {
    "ch1_o_return": (
        ("rin", "她應該還站在街上，我拿去給她。"),
        ("old_k", "她在雨棚那邊。妳跟她說箱子掉到水裡了，叫她不要一直等喔。"),
        ("shop_ledger", "湯票一張　凜拿去還　沒收錢")),
    "ch1_o_pawn": (
        ("rin", "這張你收不收？"),
        ("old_k", "收啊，二十給妳。這張票只能用到今天，她沒有來拿的話，我就先給別人去喝喔。"),
        ("shop_ledger", f"湯票一張　凜拿來的　給她 {PAWN_CREDITS}")),
    "ch1_o_keep": (
        ("rin", "我先留著，晚一點自己去換湯喝。"),
        ("old_k", "那是人家的晚餐喔。"),
        ("rin", "……她又不知道在我這裡。"),
        ("shop_ledger", "湯票一張　凜留著　是發傳單那個太太的")),
}
OPTIONS = (("return", "拿去還她"), ("pawn", "當給老K"), ("keep", "先留著"))


def scenes() -> dict[str, dict]:
    built = {ident: {"mode": "bubbles", "lines": _lines(lines)} for ident, lines in BUBBLES.items()}
    for ident, lines in TALKS.items():
        if len(lines) > 1:
            built[ident] = {"mode": "dialogue", "map_interaction": True, "lines": _lines(lines)}
        else:
            built[ident] = {"mode": "animated", "overlay": True, "steps": [say(*lines[0])]}
    # 開場動畫（ST-89）：整支畫好的影片，鏡頭和字幕在 data/films/opening.json；屋頂那一關把它設成 intro_scene。
    # 影片有自己的聲音：配樂先停，環境音只留一個關卡裡不會有的音，底下那一區的雨聲就不會疊進來。
    built["ch1_o_film"] = {"mode": "animated", "budget": 100.0, "silence_music": True, "ambience_only": "amb_kitchen_night", "steps": [{"do": "film", "id": "opening"}]}
    built["ch1_o_counter"] = _staged([
        *shop_staging.opening_counter(say, wait),
        {"do": "choice", "text": "這張湯票要怎麼辦？", "default": "keep", "options": [
            {"id": ident, "text": text, "target": f"ch1_o_{ident}"} for ident, text in OPTIONS]}])
    for ident, lines in ANSWERS.items():
        built[ident] = {**_staged([*shop_staging.opening_answer(ident.removeprefix("ch1_o_"), [say(*line) for line in lines], wait)]),
                        "then": BATTERY, "skip_then": "play"}
    built[BATTERY] = _staged(shop_staging.opening_battery(say, wait, fade))
    return built


def _staged(steps) -> dict:
    return {"mode": "animated", "pose_policy": "supported", "budget": 40.0, "steps": list(steps)}


def _lines(pairs) -> list[dict]:
    return [{"speaker": who, "text": text} for who, text in pairs]


def quests() -> list[dict]:
    """第一章最前面的兩個任務：巷底的箱子、菜車還沒來；接著是原本的「鷺在屋頂等」。"""
    def step(title, flag, level, x, y):
        return {"title": title, "complete_flag": flag, "location": {"level": f"res://data/levels/{level}.tres", "cell": [x, y]}}
    return [{"id": "ch1_opening_box", "kind": "main", "title": "巷底的箱子", "background": "送件的人從屋頂摔下去，箱子掉在巷子裡。", "reward": "",
             "complete_flag": "ch1_shop_open",
             "steps": [step("去巷底看箱子裡還剩什麼", "ch1_ticket_found", "ch1_opening_roof", 128, 41),
                       step("回當舖找老K", "ability_dash", "ch1_pawnshop", 53, 19),
                       step("滑一次給老K看", "ch1_opening_done", "ch1_pawnshop", 56, 19)]},
            # 選了還給她的人才有這一項；她站在往路口的路上，走近就會先開口。
            {"id": "ch1_opening_ticket", "kind": "main", "title": "把湯票拿給發傳單的太太", "background": "湯票是發傳單的太太的，妳答應拿去還她。", "reward": "",
             "visible_flags": ["ch1_opening_done", "ch1_ticket_returning"], "complete_flag": "ch1_ticket_returned",
             "steps": [step("把湯票拿給發傳單的太太", "ch1_ticket_returned", "ch1_street", 36, 51)]},
            {"id": "ch1_opening_cart", "kind": "main", "title": "菜車還沒來", "background": "老K在等菜車，請你上街看一下。", "reward": "",
             "visible_flags": ["ch1_opening_done"], "complete_flag": "ch1_prologue_exit",
             "steps": [step("上街看菜車為什麼沒來", "ch1_street_checked", "ch1_street", 77, 31),
                       step("回店裡跟老K說", "ch1_prologue_exit", "ch1_pawnshop", 53, 19)]}]
