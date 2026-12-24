"""上屋頂之前看得到的三處東西與錄音室的播放台（NE-605）。都不擋路，也不說屋頂上會發生什麼事。

台詞與旗標在 tools/story/ch6_song_story.py。播放台是同一個位置的兩種提示：手上有點歌單時可以夾上去，其餘時候只能看看。
"""
RIGGER, BOOTS, BOOK, CONSOLE, CONSOLE_PLACE = "yard_rigger", "stair_boots", "request_book", "song_console", "song_console_place"
SLIP_TAKEN = "ch6_song_slip_taken"
SLIP_IN_HAND = "ch6_song_slip_in_hand"
ROOF_DONE = "ch6_roof_resolved"
CONSOLE_COL = 26

OBJECTS = (
    ("⚐", RIGGER, "天線師傅", "broadcast_outside", 17, 19,
     ("和天線師傅說話", "Talk to the antenna rigger", "アンテナの作業員と話す")),
    ("⚑", BOOTS, "門邊的掛鉤", "broadcast_outside", 9, 19,
     ("看門邊的掛鉤", "Look at the hooks by the door", "扉の横のフックを見る")),
    ("⚒", BOOK, "點歌簿", "recording_booth", 15, 19,
     ("翻點歌簿", "Look through the request book", "リクエスト帳を見る")),
    ("⚓", CONSOLE, "播放台", "recording_booth", CONSOLE_COL, 19,
     ("看看播放台", "Look at the console", "放送卓を見る")),
    ("♜", CONSOLE_PLACE, "播放台", "recording_booth", CONSOLE_COL + 1, 19,
     ("把點歌單夾上去", "Clip on the request slip", "リクエスト票を挟む")),
)
STATES = {
    RIGGER: dict(speaker="yard_rigger", rig="night_worker", kind=0, facing=-1, loop="yawn", spawn_unless_flag=ROOF_DONE),
    BOOK: dict(spawn_unless_flag=SLIP_TAKEN),
    CONSOLE: dict(spawn_unless_flag=SLIP_IN_HAND),
    CONSOLE_PLACE: dict(spawn_requires_flag=SLIP_IN_HAND),
}


def dress_yard(room) -> None:
    """門邊的兩個掛鉤與補膠罐；一打雷就放倒的梯子疊在水位尺後面，忘了放倒的那半支丟在天線腳下。"""
    room.prop("broadcast_outside__boot_hooks", 8, y=17, dx=4, support="wall")
    room.prop("broadcast_outside__glue_pot", 8, dx=10)
    room.prop("broadcast_outside__ladders_down", 21, y=19, dx=10, support="ground")
    room.prop("broadcast_outside__burnt_ladder", 14, y=19, dx=-6, support="ground")
    room.map_extra["street_acts"] = ["res://data/street_acts/ch6_ladder_down.json"]


def dress_booth(room) -> None:
    """點歌簿攤在調音台左邊的檔案櫃上，站著就能翻；夾好的點歌單在盤帶機上面。"""
    room.prop("factory_office__filing_cabinet", 14, dx=8)
    room.prop("recording_booth__request_book", 14, y=19, dx=9.75, dy=-42, support="prop",
              support_id="factory_office__filing_cabinet", support_x=14, support_dy=0)
    room.prop("recording_booth__request_slips", 26, dx=7, y=16, dy=-9.5, support_dy=2.5, support="prop",
              support_id="recording_booth__reel_recorder", support_x=26)
