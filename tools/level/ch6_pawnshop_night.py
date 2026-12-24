"""BG-137：第六章雨夜的當舖（H1 店面、H2 廚房）與新做的浴室（H3），劇本 6.09、6.10 的場地。

店面與廚房沿用各章共用的當舖（build_ch1.pawnshop_shell），只加第六章夜裡的狀態：門邊掛濕外套的衣帽架，
櫃台到漏水桶那一段多一盞黃燈。浴室是新的區域，從廚房最右的門進去。6.09 要用的位置在 SPOTS，
人和互動在 OBJECTS、STATES（NE-570）；說什麼、寫什麼旗標在 tools/story/ch6_bath_care.py。
"""
from portal_translations import LOCKS

# 回當舖的門要等劇本 6.08 接過沈望的來電才開（旗標由 tools/story/ch6_shen_call.py 寫）。
# 門鎖著的時候可能是廣播站的事還沒完，也可能是電話還沒接，所以提示只說外面的事還沒做完，要做什麼看任務目標。
ARRIVE = "ch6_t_home_arrive"
HOME_GATE = "ch6_shen_call_answered"
HOME_LOCK = "外面的事還沒做完。"
LOCKS[HOME_LOCK] = ("You're not done out here yet.", "外の用事がまだ終わっていない。")
# 街道和後巷的當舖門：人就站在屋外，說「外面的事」不順，所以另寫一句。
STREET_LOCK = "事情還沒辦完，先不回當舖。"
LOCKS[STREET_LOCK] = ("You're not done out here. Don't go back to the pawnshop yet.", "まだ用事が終わっていない。質屋には帰らない。")
PORTALS = (
    ("⌂", "plaza_pawnshop", "ch6_pawnshop", "pawnshop_plaza", "hidden", HOME_GATE, HOME_LOCK,
     ("回當舖", "Go back to the pawnshop", "質屋に戻る")),
    ("⍈", "pawnshop_plaza", "ch6_harbor_plaza", "plaza_pawnshop", "door", "", "",
     ("出門回港區廣場", "Head out to Harbor Plaza", "外に出て、港の広場に戻る")),
    ("⍐", "pawnshop_bath", "ch6_pawnshop_bath", "bath_pawnshop", "door", "", "",
     ("進浴室", "Go into the bathroom", "浴室に入る")),
    ("⍇", "bath_pawnshop", "ch6_pawnshop", "pawnshop_bath", "door", "", "",
     ("回廚房", "Go back to the kitchen", "台所に戻る")),
    ("⟲", "pawnshop_back", "ch5_back_alley", "alley_pawnshop", "door", "", "",
     ("去當舖後巷", "Go to the alley behind the pawnshop", "質屋の裏路地へ行く")),
)
# 街道與後巷是第五章的區域，那兩扇當舖門平常通往第五章的店。第五章最後決定播出帳本以後，同一扇門改通夜裡的這一間，
# 和廣場那扇門一起鎖到接過沈望的來電。
NIGHT_FROM = "ch5_ledger_broadcast_requested"
# 劇本 6.09 的擺放位置（浴室的欄）。凳子和掛架一開始不在扶手旁，凜搬過去（data/environment/prop_reactions.json 的
# ch6_bath_stool、ch6_bath_rack：旗標成立後往右 offset 像素）。
SPOTS = {
    "door_frame": 4,      # 鏡頭守在門框
    "screen": 12,         # 屏風：門與洗手台這一側看不到它後面，照護動作留在它內側
    "rail": 19,           # 扶手：浴缸前的牆上，約老K腰高
    "stool": 10,          # 止滑凳原本的位置：洗手台前；搬到第 20 欄，扶手下、浴缸前
    "rack": 16,           # 掛著乾衣與浴巾的架子原本的位置；搬到扶手左邊
}
GROUND = 20
# 6.09 的旗標：tools/story/ch6_bath_care.py 寫，這裡決定老K在哪一間、什麼東西還能動。
STOOL_SET, CLOTHES_SET = "ch6_bath_stool_set", "ch6_bath_clothes_set"
READY = "ch6_bath_ready"          # 推得的旗標：凳子和乾衣都放好了
WAITING = "ch6_bath_waiting"      # 推得的旗標：都放好了，老K在浴室等凜扶他（還沒照護、也沒有在歇）
RESTING = "ch6_bath_resting"      # 老K想先歇一會兒
CARED = "ch6_bath_care_done"
COUNTER_DONE = "ch6_counter_care_done"   # 6.10 陪老K坐過：tools/story/ch6_counter_fall.py 寫（NE-571）
JACKET_HUNG = "ch6_jacket_hung"   # 凜把濕外套掛在門邊（可做可不做）；掛著的時候她在店裡和浴室都不穿外套
JACKET_ROOMS = ("pawnshop", "pawnshop_bath")
JACKET_TAKEN = {"jacket_taken_flag": f'&"{JACKET_HUNG}"'}   # 出店門的兩個地方（港口廣場、當舖後巷）：她穿著外套走，掛著的紀錄清掉
OBJECTS = (
    ("㊀", "old_k_shop", "老K", "pawnshop", 64, 19, ("和老K說話", "Talk to Old K", "老Kと話す")),
    ("㊁", "old_k_after", "老K", "pawnshop", 65, 19, ("看看老K", "Go see Old K", "老Kの様子を見る")),
    ("㊈", "old_k_counter", "老K", "pawnshop", 59, 19, ("看看老K", "Go see Old K", "老Kの様子を見る")),
    ("㊋", "old_k_notebook", "老K的筆記本", "pawnshop", 51, 19, ("看攤開的筆記本", "Look at the open notebook", "開いたままの手帳を見る")),
    ("㊌", "basement_seal", "地下室門上的封條", "pawnshop", 42, 19, ("看門上的封條", "Look at the seal on the door", "扉の封を見る")),
    ("㊉", "carrot_board", "砧板上的紅蘿蔔", "pawnshop", 95, 19, ("看看紅蘿蔔", "Look at the carrots", "にんじんを見る")),
    ("㊂", "bath_call", "浴室門邊", "pawnshop", 105, 19, ("等老K出聲", "Wait for Old K to call", "老Kが呼ぶのを待つ")),
    ("㊃", "bath_stool", "浴室的凳子", "pawnshop_bath", 10, 19, ("把凳子移到扶手下", "Move the stool under the railing", "腰掛けを手すりの下に動かす")),
    ("㊄", "bath_rack", "掛著乾衣與浴巾的架子", "pawnshop_bath", 16, 19,
     ("把乾衣和浴巾移到扶手旁", "Put the dry clothes and towel by the railing", "乾いた服とタオルを手すりの横に置く")),
    ("㊅", "old_k_bath", "老K", "pawnshop_bath", 19, 19, ("和老K說話", "Talk to Old K", "老Kと話す")),
    ("㊇", "jacket_rack", "門邊的衣帽架", "pawnshop", 76, 19, ("把濕外套掛起來", "Hang up your wet jacket", "濡れた上着を掛ける")),
    ("㊆", "old_k_rest", "老K", "pawnshop_bath", 20, 19, ("和老K說話", "Talk to Old K", "老Kと話す")),
)
OLD_K_DRY = "old_k_robe"          # 換上乾衣以後的外觀
_OLD_K = dict(speaker="old_k", rig="old_k", kind=0, bystander=True)
# 老K同一時間只在一個地方：店裡扶著工作桌角 → 浴室扶著扶手（想歇就坐在凳子上）→ 照護完先回店裡。
STATES = {
    "old_k_shop": dict(_OLD_K, facing=-1, pose="stoop", offset_x=-3.0, hand_rests=[dict(hand="front", at=[-7, -23], angle=2.4)], spawn_unless_flag=READY),
    "old_k_after": dict(_OLD_K, rig=OLD_K_DRY, facing=-1, loop="wipe_hands", spawn_requires_flag=CARED, spawn_unless_flag=COUNTER_DONE),
    # 6.10 以後：坐在櫃台右端的地上，背靠著櫃台。
    "old_k_counter": dict(_OLD_K, rig=OLD_K_DRY, facing=1, pose="slump", offset_x=3.5, spawn_requires_flag=COUNTER_DONE),
    "carrot_board": dict(spawn_requires_flag=COUNTER_DONE),
    # 在凜眼前過來的：從浴室門口走到扶手；想歇的時候從扶手旁走到凳子坐下。
    "old_k_bath": dict(_OLD_K, facing=-1, offset_x=4.0, enter_from_x=-242.0, hand_rests=[dict(hand="front", at=[-5, -35], angle=3.14)], spawn_requires_flag=WAITING),
    "old_k_rest": dict(_OLD_K, facing=-1, pose="sit", offset_x=-0.5, enter_from_x=-11.5, spawn_requires_flag=RESTING),
    "bath_call": dict(spawn_requires_flag=RESTING),
    "bath_stool": dict(spawn_unless_flag=STOOL_SET),
    "bath_rack": dict(spawn_unless_flag=CLOTHES_SET),
    "jacket_rack": dict(spawn_unless_flag=JACKET_HUNG),
}
BACK_DOOR = 23    # 後門：和第五章的當舖同一欄


def night_door(arrival):
    """第五章的當舖門後來的樣子（build_ch1.write_portal 的 later）：arrival 是夜裡這一間的哪一扇門。"""
    return dict(flag=NIGHT_FROM, to="res://data/levels/ch6_pawnshop.tres", target=arrival, requires=HOME_GATE, locked=STREET_LOCK)


SHOP_THEME = ("concrete", ["shopfront", "brick_block"], "brick", 0.0, "sky_storm_steel",
              ["pawnshop_front", "pawnshop_kitchen", "basement_door", "harbor_street", "radio_workbench", "revival_lounge"])
# 浴室地板用設施地板的貼圖，但上緣的亮邊是和磁磚、填縫相稱的暗米灰（設施地板的青色亮邊像霓虹燈條）。
BATH_THEME = ("bath_floor", ["facility_wall"], "bath_tile", 0.0, "sky_storm_steel",
              ["pawnshop_bathroom", "guest_book_room", "pawnshop_kitchen"])


def pawnshop(kit):
    room = kit.Area("pawnshop", "當舖（雨夜）", 112, GROUND, indoor=True)
    kit.pawnshop_shell(room)
    room.stand(74, "⍈")     # 前門（第一章同一個位置）
    room.stand(71, "P")     # 從前門進來的地方
    room.stand(BACK_DOOR, "⟲")
    room.stand(108, "⍐")    # 廚房最右：第一章是上屋頂的樓梯，第六章是浴室的門
    # 回家先把濕外套掛在門邊（6.09 第一句）：前門內側的衣帽架。
    room.prop("revival_lounge__hat_coat_rack", 76, react="ch6_jacket_rack")
    # 工作桌前的凳子擋在櫃台右端旁邊：6.10 凜把它推開，老K才有地方坐。
    room.prop("radio_workbench__worn_stool_alone", 61, dx=10, react="ch6_counter_stool")
    # 櫃台左端攤開的筆記本（ST-78）；地下室的鐵門貼了封條（ST-79）。看不看都不影響主線。
    room.prop("pawnshop_front__open_notebook", 52, dx=3, dy=-19, ground=True, support="prop", support_id="pawnshop_front__counter_register", support_x=52, support_dy=17)
    room.prop("basement_door__seal_strips", 42, dx=1, dy=-29, ground=True, support="prop", support_id="basement_door__locked_iron_door", support_x=42, support_dy=39)
    # 廚房爐子左邊的矮桌：切好的紅蘿蔔（6.10 之後的第六段記憶）。
    room.prop("pawnshop_kitchen__carrot_board", 94)
    # 櫃台黃燈從前門一直照到漏水桶（6.10）：漏水桶上方補一盞。
    room.fixed_lamps({(67, 13): "tin_shade_bulb"}, glow=0.45, energy=0.7)
    # 夜裡店裡只開這幾盞（BG-137）：款式照第一到五章，燈具本身的發光壓低，燈面與門框不過曝。
    room.fixed_lamps({(36, 13): "gooseneck_sign", (54, 13): "tin_shade_bulb", (62, 13): "gooseneck_sign",
                      (73, 13): "gooseneck_sign"}, glow=0.45, energy=0.8, existing=True)
    # 廚房三盞也一樣；冰箱上那盞再暗一點，米白的冰箱頂才不會過曝。
    room.fixed_lamps({(82, 11): "tin_shade_bulb", (98, 11): "gooseneck_sign"}, glow=0.45, energy=0.7, existing=True)
    room.fixed_lamps({(106, 11): "tin_shade_bulb"}, glow=0.45, energy=0.4, existing=True)
    room.features = {"landmark": "櫃台的黃燈照到漏水桶，前門邊掛著濕外套。",
                     "loop": "前門回港區廣場，後門通當舖後巷，廚房最右的門進浴室。"}
    return room


def bathroom(kit):
    room = kit.Area("pawnshop_bath", "當舖浴室", 28, GROUND, indoor=True)
    room.ceiling(1, 26, 11)
    room.interior_scale = 12   # 方磚約老K身高的十分之一（一般浴室磁磚 15 公分）
    room.stand(3, "⍇")
    room.stand(6, "P")
    room.prop("pawnshop_bathroom__slippers_mat", 4)
    room.prop("pawnshop_bathroom__laundry_basket", 6)
    room.prop("guest_book_room__folding_screen", SPOTS["screen"])
    room.prop("pawnshop_bathroom__sink_mirror", 8)
    room.prop("pawnshop_bathroom__shaving_shelf", 8, y=15, support="wall")
    room.prop("pawnshop_bathroom__heat_lamp_rack", SPOTS["rack"], react="ch6_bath_rack")
    room.prop("pawnshop_bathroom__grab_bar", SPOTS["rail"], y=17, support="wall")
    room.prop("pawnshop_bathroom__bath_stool_basin", SPOTS["stool"], react="ch6_bath_stool")
    room.prop("pawnshop_bathroom__clawfoot_tub", 23)
    room.prop("pawnshop_bathroom__frosted_bath_window", 25, y=16, support="wall")
    room.prop("pawnshop_bathroom__gas_heater", 26, y=17, support="wall")
    # 浴室只有一顆燈泡（6.09）：人站在正下方時白髮會過曝，壓低光量（BG-137 量過）。
    room.fixed_lamps({(19, 11): "tin_shade_bulb"}, glow=0.6, energy=0.65)
    room.zone(0, "pawnshop_warm", 6)
    room.features = {"landmark": "浴缸前牆上的扶手，還有掛著乾衣、浴巾的架子。", "loop": "從原門回廚房。"}
    return room
