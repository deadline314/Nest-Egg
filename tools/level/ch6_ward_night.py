"""NE-573：第六章夜裡的病房外櫃檯（M2），劇本 6.11 燈母親的病床。

牆、椅子、掛號窗口和飲水機照第四章的同一間（build_ch4._reception）；多一座病房門口的電話亭（MAP.md 的 B8），
凜從電話亭巷那一座過來，兩頭的線路都在陪老K坐過以後才出現。病房、內廊和連廊的門夜裡都不開。
燈的母親芸不入鏡：轉接過的存檔，她睡在拉起簾子的那張床上；轉床以後床和簾子都收走。
旗標由 tools/story/ch6_lamp_bed.py 寫。
"""
from ch6_pawnshop_night import COUNTER_DONE
from portal_translations import LOCKS

ROOM = "ward_reception"
MOVED = "ch6_lamp_bed_moved"      # 已轉床：扣款和新床位一起寫入
BOOTH_COL = 7
ALLEY_COL, ALLEY_GLYPH = 27, "⎘"
OBJECTS = (
    ("⎔", "bed_phone", "病房門口的電話亭", ROOM, 8, 19, ("拿起電話", "Pick up the phone", "受話器を取る")),
    ("⎕", "bed_caregiver", "當班照護者", ROOM, 27, 19, ("和當班照護者說話", "Talk to the caregiver on duty", "当番の介護士と話す")),
    ("⎖", "ward_register", "病人名冊", ROOM, 23, 19, ("看病人名冊", "Look at the patient register", "患者の名簿を見る")),
)
STATES = {"bed_caregiver": dict(speaker="caregiver", rig="nurse", loop="glance", facing=-1, kind=0)}
THEME = ("facility_floor", ["facility_wall"], "ward_wall", 0.0, "sky_storm_steel", ["clinic", "mezzanine", "nursing_ward", "anchor_phone_booth"])
CLOSED = "夜裡不開放探訪。"
LOCKS[CLOSED] = ("There are no visits at night.", "夜は面会できない。")
DOORS = (("⎚", "night_ward", 32), ("⎛", "night_staff", 43), ("⎜", "night_lounge", 49), ("⎙", "night_entry", 3))


def register(kit, prompts):
    zh = "去電話亭巷"
    prompts[zh] = ("Go to Phone Booth Alley", "電話ボックス横丁へ行く")
    kit.PORTALS["⎗"] = dict(id="ward_alley", to="res://data/levels/ch5_phone_alley.tres", target="alley_ward", mode=0, style="hidden",
                            w=30, h=63, prompt=f"{{interact}} {zh}", requires="", locked="")
    for glyph, ident, _ in DOORS:
        kit.PORTALS[glyph] = dict(id=ident, to="", target="", mode=0, style="door", w=32, h=68, prompt="", requires="", locked=CLOSED)


def register_alley(kit, prompts):
    """電話亭巷那一頭（第五章的關卡，tools/level/ch5_gray_route.py 呼叫）。"""
    zh = "去病房外櫃檯"
    prompts[zh] = ("Go to the ward front desk", "病棟の外の受付へ行く")
    kit.PORTALS[ALLEY_GLYPH] = dict(id="alley_ward", to="res://data/levels/ch6_ward_reception.tres", target="ward_alley", mode=0, style="hidden",
                                    w=30, h=63, prompt=f"{{interact}} {zh}", requires=COUNTER_DONE, locked="", hidden_until_open=True)


def reception(kit, ground):
    room = kit.Area(ROOM, "病房外櫃檯（夜）", 53, ground, indoor=True)
    room.ceiling(1, 51, 7)
    room.zone(0, "clinic_ward")   # 夜裡：和病房同一組燈光，環境光比第四章的白天暗三成
    for x in (8, 20, 38):
        room.lamp(x, 8)
    # 天花板第 38 欄那盞會抽到壞燈，兩扇病房門與閱覽桌之間一片黑（BG-140）：寫明燈管，桌子上方再一盞；夜裡，光量壓低。
    room.fixed_lamps({(38, 8): "tube_batten"}, glow=0.6, energy=0.8, existing=True, radius=0.65)
    room.fixed_lamps({(47, 8): "tube_batten"}, glow=0.5, energy=0.7, radius=0.65)
    for glyph, _, col in DOORS:
        room.stand(col, glyph)
    room.stand(10, "P")
    room.stand(11, "⎗")
    room.prop("anchor_phone_booth__phone_booth", BOOTH_COL)
    room.prop("clinic__waiting_chairs", 14)
    room.prop("clinic__reception_window", 21)
    room.prop("clinic__water_dispenser", 34, dx=4)   # 和第四章同一間：飲水機、輪椅還在，換到不擋病床的位置
    room.prop("nursing_ward__folded_wheelchair", 29)
    room.prop("clinic__reading_desk", 46)
    room.prop("nursing_ward__ward_bed", 36, react="ch6_lamp_bed")
    room.prop("nursing_ward__bed_curtain", 36, react="ch6_lamp_bed")
    room.prop("nursing_ward__heart_monitor_stand", 40, react="ch6_lamp_bed")
    room.features = {"landmark": "病房門口的電話亭與拉起簾子的床。", "loop": "電話亭通電話亭巷。"}
    return room
