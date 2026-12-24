"""Scene 6.02 map additions, beside the existing forecourt approach."""

DIVERTED = "ch6_relay_water_diverted"
DRAINED = "ch6_relay_water_drained"
POWERED = "ch6_relay_powered"
OBJECTS = (
    ("ⓓ", "relay_diverter", "分流手輪", "broadcast_outside", 29, 17,
     ("轉分流手輪", "Turn the wheel to redirect the water", "ハンドルを回して水をよそへ流す")),
    ("ⓡ", "relay_drain", "退水控制盒", "broadcast_outside", 35, 18,
     ("開退水控制盒", "Switch on the drain", "排水スイッチを入れる")),
    ("ⓟ", "relay_backup", "備援電源箱", "broadcast_outside", 42, 16,
     ("看備援電源", "Look at the backup power", "予備電源を見る")),
)
PORTALS = (
    ("ⅵ", "relay_recording", "ch6_recording_booth", "recording_relay", "hidden", POWERED,
     "先接上層的備援電源。",
     ("進錄音室", "Enter the recording booth", "録音室に入る")),
    ("ⅶ", "recording_relay", "ch6_broadcast_outside", "relay_recording", "door", "", "",
     ("回廣播站前庭", "Go back to the broadcast station yard", "放送局の前庭に戻る")),
)
LOCK_TEXT = PORTALS[0][6]
LOCK_COPY = ("Connect the backup power on the upper level first.",
             "先に、上の段の予備電源をつなぐ。")
THEME = ("facility_floor", ["facility_wall"], "maintenance_wall", 0.0, "sky_storm_steel",
         ["recording_booth", "broadcast_outside", "factory_office"])


def extend_forecourt(room):
    room.platform(26, 27, 19)
    room.platform(28, 31, 18)
    room.platform(34, 36, 19)
    room.platform(37, 39, 18)
    room.platform(40, 48, 17)
    room.stand(50, "ⅵ")
    room.prop("broadcast_outside__cooling_valve", 28, y=19, support="ground", react="ch6_diversion_wheel")
    room.prop("sluice_hall__release_console", 35, y=18, support="ground", react="ch6_drain_indicator")
    room.prop("abandoned_factory__power_panel", 41, y=16, support="ground", react="ch6_backup_indicator")
    # 前庭的路燈（NE-462）：雨棚的光影區段從第 49 欄起，這一盞在區段外，燈色原本輪到青色、燈具一片全白；寫明、壓低。
    room.fixed_lamps({(36, 13): "street_head"}, glow=0.4, color="#dfe8f2")


def recording_booth(kit, ground):
    room = kit.Area("recording_booth", "廣播站錄音室", 34, ground, indoor=True)
    room.ceiling(1, 32, 12)
    room.stand(4, "ⅶ")
    room.stand(8, "P")
    room.prop("recording_booth__mixing_console", 17)
    room.prop("recording_booth__booth_stool", 23)
    room.prop("factory_office__filing_cabinet", 26, dx=2)
    room.prop("recording_booth__reel_recorder", 26, y=19, dy=-42, support="prop",   # 盤帶機放在櫃子上，站著伸手就能換帶（BG-124：原本放在地上）
              support_id="factory_office__filing_cabinet", support_x=26, support_dy=0)
    room.lamp(13, 13)
    room.lamp(24, 13)
    room.features = {"landmark": "窗後的調音台與錄音機。", "loop": "從原門回廣播站前庭。"}
    return room
