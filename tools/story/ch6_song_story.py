"""6.05～6.06 上屋頂之前的三處提示、排進節目的那首歌，與連輸三次後耳機裡的話（NE-605）。

提示都只是那個地方本來就有的東西：前庭放倒的梯子、門邊掛鉤上的橡膠靴、錄音室的點歌簿。沒有人說屋頂上該怎麼做，沒看也打得過。
點歌單夾到播放台上只是排進節目，當下沒有歌；停電以後站裡的喇叭才放（game/enemies/boss/thorn_dark.gd）。
位置與出現條件在 tools/level/ch6_thorn_hints.py；台詞由故事線寫（story-NE-605）。
"""
from __future__ import annotations

from ch1_closure import all_of, flag, grant, negate, set_flag, transfer
from ch6_broadcast_result import ROOF
from ch6_control_station_story import RELAYED

RIGGER, BOOTS, BOOK, CONSOLE, CONSOLE_PLACE = "yard_rigger", "stair_boots", "request_book", "song_console", "song_console_place"
MET = "ch6_yard_rigger_met"
SLIP = "ch6_song_request"
TAKEN = "ch6_song_slip_taken"
SONG = "ch6_roof_song"                  # 點歌單夾上去了
IN_HAND = "ch6_song_slip_in_hand"       # 推得：拿了還沒夾
LOSSES = "ch6_thorn_losses"             # 輸給棘幾次（章節的 cause_counters）
CAUSE = "thorn_"                        # 他每一種傷害的來源名稱都這樣開頭
THIRD = 3

FLAG_DEFAULTS = {LOSSES: 0}
DERIVED = {IN_HAND: all_of(flag(TAKEN), negate(flag(SONG)))}
KEPT, FORWARDED = "ch6_t_roof_third_loss_kept", "ch6_t_roof_third_loss_forwarded"
RESPAWN = [
    {"scene": scene, "min_deaths": THIRD, "counter": LOSSES, "when": all_of(state, negate(flag(ROOF)))}
    for scene, state in ((KEPT, negate(flag(RELAYED))), (FORWARDED, flag(RELAYED)))
]


def add_thorn_hints(source, dispatch) -> None:
    source.speakers[RIGGER] = {"name": "天線師傅", "name_en": "Antenna Rigger", "name_ja": "アンテナの作業員", "color": "#c9b48a",
                               "portrait": "res://art/portraits/night_worker.png"}
    source.add("ch6_t_yard_rigger", "6.05", (
        (RIGGER, "一打雷就要收，我這個禮拜都還沒爬上去過。"),
        (RIGGER, "上次新來的忘了放，人跑去吃飯，回來梯子只剩半支。"),
        ("rin", "他有賠嗎？"),
        (RIGGER, "他說要分三個月還。那半支還在那邊，都沒有人要搬。"),
    ), when=negate(flag(MET)), mode="animated", completion=(set_flag(MET),))
    source.add("ch6_t_yard_rigger_revisit", "6.05", ((RIGGER, "妳有看到我的便當嗎？我剛剛明明放在這裡。"),), when=flag(MET), mode="animated")
    # 走進前庭就看得到他把梯子放倒（ST-90 的 7-2）；動作寫在 data/street_acts/ch6_ladder_down.json。
    source.add("ch6_b_ladder_down", "6.05", ((RIGGER, "好啦，今天又不用做了。"),), mode="bubbles")
    dispatch[RIGGER] = ["ch6_t_yard_rigger", "ch6_t_yard_rigger_revisit"]

    source.add("ch6_t_stair_boots", "6.05", (
        ("label", "兩個掛鉤，一個空著，另一個掛著一雙橡膠靴。鞋底剛補過，膠水還沒乾。"),
        ("label", "靴子和旁邊的厚手套上都印著 20kV。"),
        ("rin", "……好大一雙。"),
    ), mode="animated")
    dispatch[BOOTS] = ["ch6_t_stair_boots"]

    source.documents[SLIP] = {
        "name": "點歌單", "description": "夾在點歌簿裡的單子，歌名是《借傘謠》。",
        "body": "點歌人寫的是守衛室，點的是《借傘謠》，希望電台在禮拜五晚上九點播。想說的話那一欄寫了又塗掉，只看得出一個「媽」字。",
        "icon": "doc_stub", "source_actor": f"ch6_{BOOK}",
    }
    source.add("ch6_t_request_book", "6.05", (("label", "點歌簿翻在這個月。每個禮拜五都有人點《借傘謠》，點歌人都寫守衛室。"),),
               when=negate(flag(TAKEN)), mode="animated", completion=(grant(SLIP), set_flag(TAKEN)))
    dispatch[BOOK] = ["ch6_t_request_book"]

    source.add("ch6_t_song_console_empty", "6.05", (("label", "播放台旁邊夾著三張點歌單，都還沒有放。"),), when=negate(flag(SONG)), mode="animated")
    source.add("ch6_t_song_console_revisit", "6.05", (("label", "點歌單夾在最下面，上面還有三張。"),), when=flag(SONG), mode="animated")
    dispatch[CONSOLE] = ["ch6_t_song_console_revisit", "ch6_t_song_console_empty"]
    source.add("ch6_t_song_console_placed", "6.05", (("rin", "前面還有三張，要排隊喔。"),),
               when=all_of(flag(TAKEN), negate(flag(SONG))), mode="animated", completion=(transfer(SLIP, f"ch6_{CONSOLE}"), set_flag(SONG)))
    dispatch[CONSOLE_PLACE] = ["ch6_t_song_console_placed"]

    source.add(KEPT, "6.06", (
        ("lamp", "妳先坐一下啦，喘口氣。"),
        ("lamp", "我媽的病房禮拜五晚上會放點歌節目，平常很吵，那時候都好安靜。"),
    ), mode="radio")
    source.add(FORWARDED, "6.06", (
        ("su", "前庭又進水了，我先把點歌的帶子搬到高一點的地方。"),
        ("su", "守衛室點的那首，每個禮拜五都要放。"),
    ), mode="radio")
