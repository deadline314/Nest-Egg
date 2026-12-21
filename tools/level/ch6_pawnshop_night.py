"""BG-137：第六章雨夜的當舖（H1 店面、H2 廚房）與新做的浴室（H3），劇本 6.09、6.10 的場地。

店面與廚房沿用各章共用的當舖（build_ch1.pawnshop_shell），只加第六章夜裡的狀態：門邊掛濕外套的衣帽架，
櫃台到漏水桶那一段多一盞黃燈。浴室是新的區域，從廚房最右的門進去。人物、互動與觸發由 NE-569～NE-571 做，
這裡只留場地，並把 6.09 要用的位置寫在 SPOTS（止滑凳、乾衣與浴巾、扶手、屏風）。
"""

# 回當舖的門要等劇本 6.08 接過沈望的來電才開（旗標由 tools/story/ch6_shen_call.py 寫）。
# 門鎖著的時候可能是廣播站的事還沒完，也可能是電話還沒接，所以提示只說外面的事還沒做完，要做什麼看任務目標。
HOME_GATE = "ch6_shen_call_answered"
HOME_LOCK = "外面的事還沒做完。"
HOME_LOCK_COPY = ("There's still something to do out here.", "外の用事がまだ残っている。")
PORTALS = (
    ("⌂", "plaza_pawnshop", "ch6_pawnshop", "pawnshop_plaza", "hidden", HOME_GATE, HOME_LOCK,
     ("回當舖", "Go back to the pawnshop", "質屋に戻る")),
    ("⍈", "pawnshop_plaza", "ch6_harbor_plaza", "plaza_pawnshop", "door", "", "",
     ("出門回港區廣場", "Head out to the harbor plaza", "港の広場へ出る")),
    ("⍐", "pawnshop_bath", "ch6_pawnshop_bath", "bath_pawnshop", "door", "", "",
     ("進浴室", "Go into the bathroom", "浴室に入る")),
    ("⍇", "bath_pawnshop", "ch6_pawnshop", "pawnshop_bath", "door", "", "",
     ("回廚房", "Back to the kitchen", "台所に戻る")),
)
# 劇本 6.09 的擺放位置（浴室的欄）：NE-570 的互動照這幾個位置放人與物。
SPOTS = {
    "door_frame": 4,      # 鏡頭守在門框
    "screen": 12,         # 屏風：門與洗手台這一側看不到它後面，照護動作留在它內側
    "towel_and_clothes": 16,   # 乾衣與浴巾（掛架），拿到扶手旁
    "rail": 19,           # 扶手：浴缸前的牆上，約老 K 腰高
    "stool": 20,          # 止滑凳：放平在扶手下、浴缸前
}
GROUND = 20
SHOP_THEME = ("concrete", ["shopfront", "brick_block"], "brick", 0.0, "sky_storm",
              ["pawnshop_front", "pawnshop_kitchen", "basement_door", "harbor_street", "radio_workbench", "revival_lounge"])
# 浴室地板用設施地板的貼圖，但上緣的亮邊是和磁磚、填縫相稱的暗米灰（設施地板的青色亮邊像霓虹燈條）。
BATH_THEME = ("bath_floor", ["facility_wall"], "bath_tile", 0.0, "sky_storm",
              ["pawnshop_bathroom", "guest_book_room", "pawnshop_kitchen"])


def pawnshop(kit):
    room = kit.Area("pawnshop", "當舖（雨夜）", 112, GROUND, indoor=True)
    kit.pawnshop_shell(room)
    room.stand(74, "⍈")     # 前門（第一章同一個位置）
    room.stand(71, "P")     # 從前門進來的地方
    room.stand(108, "⍐")    # 廚房最右：第一章是上屋頂的樓梯，第六章是浴室的門
    # 回家先把濕外套掛在門邊（6.09 第一句）：前門內側的衣帽架。
    room.prop("revival_lounge__hat_coat_rack", 76)
    # 櫃台黃燈從前門一直照到漏水桶（6.10）：漏水桶上方補一盞。
    room.fixed_lamps({(67, 13): "tin_shade_bulb"}, glow=0.45, energy=0.7)
    # 夜裡店裡只開這幾盞（BG-137）：款式照第一到五章，燈具本身的發光壓低，燈面與門框不過曝。
    room.fixed_lamps({(36, 13): "gooseneck_sign", (54, 13): "tin_shade_bulb", (62, 13): "gooseneck_sign",
                      (73, 13): "gooseneck_sign"}, glow=0.45, energy=0.8, existing=True)
    # 廚房三盞也一樣；冰箱上那盞再暗一點，米白的冰箱頂才不會過曝。
    room.fixed_lamps({(88, 11): "tin_shade_bulb", (98, 11): "gooseneck_sign"}, glow=0.45, energy=0.7, existing=True)
    room.fixed_lamps({(106, 11): "tin_shade_bulb"}, glow=0.45, energy=0.4, existing=True)
    room.features = {"landmark": "櫃台的黃燈照到漏水桶，前門邊掛著濕外套。",
                     "loop": "前門回港區廣場，廚房最右的門進浴室。"}
    return room


def bathroom(kit):
    room = kit.Area("pawnshop_bath", "當舖浴室", 28, GROUND, indoor=True)
    room.ceiling(1, 26, 11)
    room.interior_scale = 12   # 方磚約老 K 身高的十分之一（一般浴室磁磚 15 公分）
    room.stand(3, "⍇")
    room.stand(6, "P")
    room.prop("pawnshop_bathroom__slippers_mat", 4)
    room.prop("pawnshop_bathroom__laundry_basket", 6)
    room.prop("guest_book_room__folding_screen", SPOTS["screen"])
    room.prop("pawnshop_bathroom__sink_mirror", 8)
    room.prop("pawnshop_bathroom__shaving_shelf", 8, y=15, support="wall")
    room.prop("pawnshop_bathroom__heat_lamp_rack", SPOTS["towel_and_clothes"])
    room.prop("pawnshop_bathroom__grab_bar", SPOTS["rail"], y=17, support="wall")
    room.prop("pawnshop_bathroom__bath_stool_basin", SPOTS["stool"])
    room.prop("pawnshop_bathroom__clawfoot_tub", 23)
    room.prop("pawnshop_bathroom__frosted_bath_window", 25, y=16, support="wall")
    room.prop("pawnshop_bathroom__gas_heater", 26, y=17, support="wall")
    # 浴室只有一顆燈泡（6.09）：人站在正下方時白髮會過曝，壓低光量（BG-137 量過）。
    room.fixed_lamps({(19, 11): "tin_shade_bulb"}, glow=0.6, energy=0.65)
    room.zone(0, "pawnshop_warm", 6)
    room.features = {"landmark": "浴缸前的止滑凳與掛著乾衣、浴巾的架子。", "loop": "從原門回廚房。"}
    return room
