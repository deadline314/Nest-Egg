"""B10：廣播站外的電話亭（場地 BG-138；接線、試話與登記 NE-572，劇本 6.12）。

亭子本身是擺設。登記以前，亭前是一個可以試話的話筒；登記以後換成檢查點（撥號備份）和通往電話亭巷的出入口。
電話亭巷那一頭的出入口也在登記以後才出現。旗標由 tools/story/ch6_b10_line.py 寫。
"""
CONNECTED = "ch6_b10_connected"        # 送達確認收到了：線路接通
REGISTERED = "ch6_b10_registered"      # 凜在亭子試過話：列進她的港區線路
NOTICE_COL = 3                         # 廣場最左邊（電話亭巷的樓梯和當舖的門都在右邊）：一進廣場就收到送達確認
BOOTH_COL, PHONE_COL, TRAVEL_COL = 19, 20, 22
ALLEY_COL = 31                         # 電話亭巷的亭子在第 29 欄，話筒也在那裡；出入口讓到亭子右邊
ALLEY_GLYPH = "⌕"

OBJECTS = (
    ("⌹", "b10_phone", "廣播站外的電話亭", "broadcast_outside", PHONE_COL, 19, ("拿起電話", "Pick up the phone", "受話器を取る")),
    ("⌸", "b10_notice", "前庭公告欄", "broadcast_outside", 13, 19, ("看公告欄", "Look at the notice board", "掲示板を見る")),
)
STATES = {
    "b10_phone": dict(spawn_unless_flag=REGISTERED),
    "b10_notice": dict(spawn_requires_flag=CONNECTED),
}


def register(kit, prompts):
    """登記以後才出現的出入口：廣播站前庭這一頭。"""
    zh = "去電話亭巷"
    prompts[zh] = ("Go to Phone Booth Alley", "電話ボックス横丁へ行く")
    kit.PORTALS["⌖"] = dict(id="b10_alley", to="res://data/levels/ch5_phone_alley.tres", target="alley_b10", mode=0, style="hidden",
                            w=30, h=63, prompt=f"{{interact}} {zh}", requires=REGISTERED, locked="", hidden_until_open=True)


def register_alley(kit, prompts):
    """電話亭巷那一頭（第五章的關卡，tools/level/ch5_gray_route.py 呼叫）。"""
    zh = "去廣播站前庭"
    prompts[zh] = ("Go to the broadcast station yard", "放送局の前庭へ行く")
    kit.PORTALS[ALLEY_GLYPH] = dict(id="alley_b10", to="res://data/levels/ch6_broadcast_outside.tres", target="b10_alley", mode=0, style="hidden",
                                    w=30, h=63, prompt=f"{{interact}} {zh}", requires=REGISTERED, locked="", hidden_until_open=True)


def place(room):
    """亭子前面的檢查點與出入口。亭子是擺設畫的，檢查點自己不再畫一座。"""
    room.stand(BOOTH_COL, "C")
    room.stand(TRAVEL_COL, "⌖")
    room.map_extra["locked_checkpoints"] = [{"cell": [BOOTH_COL, room.ground - 1], "flag": REGISTERED}]
