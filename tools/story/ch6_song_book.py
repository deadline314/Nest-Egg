"""第六章的點歌簿（NE-614）：把簿子從檔案櫃拿到燈下翻，最後一頁夾著守衛室的點歌單；夾回去或先帶著。

台詞由故事線寫（story-NE-614-ch6）。翻頁在 game/minigames/counter/song_book_counter.gd，東西在誰那裡、歌排進去了沒有在 game/level/song_book_loop.gd。
沒翻也走得完主線，只是停電以後屋頂不會放歌。
"""
from __future__ import annotations

from ch1_closure import all_of, flag, negate, set_flag
from ch5_payer_line import FILLED
from ch6_control_station_story import RELAYED
from ch6_pawnshop_night import COUNTER_DONE

SLIP = "ch6_song_request"
TAKEN = "ch6_song_slip_taken"           # 看過那張單子了
RETURNED = "ch6_song_slip_returned"     # 夾回去、還給蘇了
SONG = "ch6_roof_song"                  # 歌排進節目了
FRIDAY = "ch6_friday_song_ready"        # 推得：那天晚上過後，歌也排進去了
FRIDAY_HEARD = "ch6_act_friday_song"
FLAG_DEFAULTS = {"ch6_song_request_choice": "unset", TAKEN: False, RETURNED: False, SONG: False, FRIDAY_HEARD: False,
                 **{f"ch6_act_visit_{who}": False for who in ("flyer", "banyan", "janus", "nurse", "bian")}, "ch6_towel_used": False}
DERIVED = {FRIDAY: all_of(flag(COUNTER_DONE), flag(SONG))}


def install(source) -> None:
    def choice(ident, back):
        source.add(ident, "6.05", steps=({"do": "choice", "text": "這張點歌單要怎麼辦？", "default": "keep", "options": [
            {"id": "return", "text": "夾回點歌簿", "target": back},
            {"id": "keep", "text": "先帶在身上", "target": "ch6_t_request_keep"}]},), mode="animated")

    source.add("ch6_t_request_look", "6.05", (
        ("label", "每個禮拜五都有人點《借傘謠》，點歌人都寫守衛室。點給誰那一欄，每次都寫了又塗掉。"),), mode="animated")
    source.add("ch6_t_request_ask", "6.05", (
        ("rin", "這首每個禮拜都有人點喔？"),
        ("su", "守衛室的人。他禮拜五都會先打來，問我今天放不放。"),
        ("rin", "他自己要聽的？"),
        ("su", "他說他在值班，聽不到。"),
        ("rin", "那是點給誰的？"),
        ("su", "那一欄他寫了又塗掉，我就沒有問了。")), mode="animated")
    choice("ch6_t_request_choice", "ch6_t_request_return")
    choice("ch6_t_request_choice_cut", "ch6_t_request_back")   # 電話轉給凜以後，蘇的線斷了
    source.add("ch6_t_request_return", "6.05", (
        ("su", "試音還缺一首歌，就放這首吧。先接屋頂那支喇叭。"),
        ("rin", "現在放？"),
        ("su", "帶子要先倒回去，妳先去忙。")), mode="animated")
    source.add("ch6_t_request_keep", "6.05", (
        ("rin", "這張先借我。"),
        ("su", "禮拜五以前要還我，那天晚上要放。")), mode="animated")
    source.add("ch6_t_request_back", "6.05", (
        ("su", "我這邊的線斷了，歌排不進去。控制室有空白的點歌單，妳幫我寫一張。"),), mode="animated")
    source.add("ch6_t_request_remind", "6.11", (
        ("su", "那張點歌單還在妳那裡嗎？禮拜五快到了。"),), mode="animated")
    # 屋頂停電以後（game/enemies/boss/thorn_dark.gd）：歌放出來，他停手，她記不記得他看椅子讀過她幾次。
    source.add("ch6_b_song_thorn", "6.06", (("thorn", "今天又不是禮拜五……"),), mode="bubbles")
    source.add("ch6_b_song_mother", "6.06", (("thorn_mother", "這首你小時候都要聽完才肯睡。"),), mode="bubbles")
    source.add("ch6_b_song_mother_late", "6.06", (("thorn_mother", "我兒子最喜歡這首了。你也會唱喔？"),), mode="bubbles")
    source.add("ch6_b_song_friday", "6.11", (
        ("su", "禮拜五晚上九點，守衛室點的《借傘謠》。"),
        ("su", "他說要給媽媽聽。")), mode="bubbles")
    # 凜在第五章補過「付錢的人」（game/level/payer_ledger.gd）：老K在帳本上看到自己的名字。
    source.add("ch6_t_ledger_payer", "6.11", (
        ("old_k", "這邊寫付錢的人是老K，老K是誰啊？"),
        ("rin", "就是你啊。"),
        ("old_k", "我哪有那麼多錢可以付……")), when=all_of(flag(COUNTER_DONE), flag(FILLED)), mode="animated")
    visitors(source)
    source.add("ch6_t_ledger_read", "6.11", (
        ("old_k", "這本是誰寫的啊？寫了好多東西喔。"),
        ("rin", "都是你收的。"),
        ("old_k", "這個凜每一頁都有，她很常來喔？"),
        ("rin", "嗯，她每天都來……")), when=flag(COUNTER_DONE), mode="animated")


def visitors(source) -> None:
    """看過帳本以後，還過東西的人拿著那樣東西來找老K（game/level/ledger_visitors.gd）。"""
    def say(ident, *lines):
        source.add("ch6_b_visit_" + ident, "6.11", lines, mode="bubbles")

    say("flyer_a", ("flyer", "老闆，這台的天線上次是你接的，我來跟你說謝謝。"),
        ("old_k", "紅色這台喔，帳本上有寫，我沒有收妳錢。"))
    say("flyer_b", ("flyer", "對啊。我兒子每天都拿它考他爸爸，最近都有答對了。"),
        ("old_k", "那就要出難一點的題目啊。"),
        ("flyer", "他就是這樣講的，害他爸爸這幾天都睡不好。"))
    say("banyan_a", ("banyan", "老K，你還記得我嗎？我是在市集賣茶的。"),
        ("old_k", "賣茶的喔，那你今天要當什麼？"))
    say("banyan_b", ("banyan", "沒有要當啦。你看，這張是你們家凜幫我拿回來的。"),
        ("old_k", "上面寫一個清，那你就沒有欠我錢了啊。"))
    say("banyan_c", ("banyan", "我本來就沒有欠你，我是來找你喝茶的。"),
        ("old_k", "可是我現在站不太起來欸。"),
        ("banyan", "沒關係，我明天泡好再拿過來給你。"))
    say("janus_a", ("janus", "不好意思，請問這裡是當舖嗎？"),
        ("old_k", "好像是喔。你要當那個便當盒嗎？"))
    say("janus_b", ("janus", "這個不當，裡面寫的都是我要記住的人。"),
        ("old_k", "我也有一本欸，就放在上面那個櫃台上。"),
        ("janus", "那我把您的名字也寫上去。請問您怎麼稱呼？"),
        ("old_k", "旁邊這個小朋友都叫我老K，你就寫老K吧。"))
    say("nurse_a", ("shift_nurse", "您好，我是病房的護理員。這張單子我們都補寫好了。"),
        ("old_k", "寫得很整齊欸。妳另外一隻手拿的是什麼？"))
    say("nurse_b", ("shift_nurse", "是一位訪客的傘。她很久沒有來拿，病房又要清架子了。"),
        ("old_k", "那就先放在我門口啊，她想到的話會自己來拿。"),
        ("shift_nurse", "好，那我幫您記在單子上。"))
    # 必安不說話：燈籠掛回去的話（第五章，ch5_lantern.py），他把毛巾放在櫃台上就走。
    say("bian_a", ("old_k", "你要來當東西嗎？"))
    say("bian_b", ("old_k", "不當喔？那這條毛巾要給誰？"))
    say("bian_c", ("rin", "是要給我的嗎……"))


def written(source, dispatch, place, ident) -> None:
    """單子已經還給蘇、線又斷了：在播放台補寫一張。"""
    source.add(ident, "6.05", (("rin", "前面還有三張，要排隊喔。"),),
               when=all_of(flag(RETURNED), negate(flag(SONG))), mode="animated", completion=(set_flag(SONG),))
    dispatch[place].insert(0, ident)
