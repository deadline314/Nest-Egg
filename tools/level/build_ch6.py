#!/usr/bin/env python3
"""Emit the Chapter Six plaza, braced overpass, and relay forecourt."""

from pathlib import Path
import argparse

import build_ch1 as kit
import ch6_control_station as control
import ch6_relay_water as water
import ch6_rain_route as rain
import ch6_studio_trial as studio
from npc_prompt_translations import TRANSLATIONS
from portal_translations import LOCKS, PROMPTS


PREFIX = "ch6"
CHAPTER = "ch6_unmooring"
GROUND = 20
WITNESS = "ch6_su_approach_confirmed"
REQUEST = "ch5_ledger_broadcast_requested"
LOCK_TEXT = "先到廣場喇叭和蘇確認維修路線。"
PORTALS = (
    ("ⅰ", "plaza_phone", "ch5_phone_alley", "phone_plaza", "hidden", "", "",
     ("回電話亭巷", "Return to Phone Booth Alley", "電話ボックス横丁に戻る")),
    ("ⅱ", "plaza_overpass", "ch6_broadcast_overpass", "overpass_plaza", "hidden", WITNESS, LOCK_TEXT,
     ("上廣播站高架", "Take the broadcast overpass", "放送局の高架に上る")),
    ("ⅲ", "overpass_plaza", "ch6_harbor_plaza", "plaza_overpass", "hidden", "", "",
     ("回港區廣場", "Return to the harbor plaza", "港の広場に戻る")),
    ("ⅳ", "overpass_relay", "ch6_broadcast_outside", "relay_overpass", "door", "", "",
     ("進廣播站前庭", "Enter the relay yard", "中継所前庭に入る")),
    ("ⅴ", "relay_overpass", "ch6_broadcast_overpass", "overpass_relay", "door", "", "",
     ("回高架維修道", "Return to the maintenance overpass", "高架の保守路に戻る")),
    *water.PORTALS,
    *rain.PORTALS,
)
OBJECTS = (
    ("Ⓢ", "plaza_intercom", "廣場廣播喇叭", "harbor_plaza", 30, 19,
     ("聯絡廣播站", "Call the broadcast station", "放送局に連絡する")),
    ("ⓐ", "relay_signal", "高架線況表", "broadcast_overpass", 34, 15,
     ("查看中繼站線況", "Read the relay signal", "中継の信号を確認する")),
    ("ⓖ", "yard_gauge", "前庭水位尺", "broadcast_outside", 24, 19,
     ("查看前庭水位", "Check the yard water level", "前庭の水位を調べる")),
    *water.OBJECTS,
    *studio.OBJECTS,
    *control.OBJECTS,
    *rain.OBJECTS,
)
POINTS = {name: (room, x, row) for _, name, _, room, x, row, _ in OBJECTS}
THEMES = {
    "rain_chase_alley": rain.THEME,
    # 阿梨家門廊（NE-462）：原本沒有室內牆、畫成引擎預設的紫灰面板。紅磚在這裡（沒有光影區段、亮）會比人還搶眼，
    # 用壓低明度與彩度的磚（basement_brick），暖色的門廊燈在上面才看得出來。
    "ali_homefront": (rain.THEME[0], rain.THEME[1], "basement_brick", *rain.THEME[3:]),
    # 錄音室（NE-462）：原本是病房的櫃板牆；廣播站的錄音室用木板牆（隔音棉另有道具）。擺設對牆的對比量過，都在門檻以上。
    "recording_booth": (water.THEME[0], water.THEME[1], "wood_panel", *water.THEME[3:-1], [*water.THEME[-1], "control_room"]),
    "harbor_plaza": ("asphalt", ["shopfront", "shutter_block"], None, 0.14, "sky_storm",
                    ["harbor_plaza", "anchor_phone_booth", "mezzanine"]),
    # 高架維修道（NE-462）：有頂的那一段是橋面底下，牆是橋墩的混凝土（調暗，不搶平台與人）；原本是病房的櫃板（主題預設）。
    "broadcast_overpass": ("steel_plate", ["facility_wall", "shutter_block"], "pier_concrete", 0.0, "sky_storm",
                           ["harbor_plaza", "sluice_hall", "broadcast_outside"]),
    # 廣播站前庭（NE-462）：雨棚下是廣播站本身的外牆，用調暗的鋼板外包；原本是病房的櫃板（主題預設）。
    "broadcast_outside": ("concrete", ["facility_wall"], "clad_steel", 0.10, "sky_storm",
                          ["broadcast_outside", "harbor_plaza", "sluice_hall", "abandoned_factory"]),
}


def configure():
    kit.PREFIX = PREFIX
    kit.CHAPTER = CHAPTER
    kit.STORY = {}
    kit.CURVE = {}
    kit.NPCS = {}
    kit.RES = {}
    kit.PORTALS = {}
    kit.THEMES = THEMES
    LOCKS[LOCK_TEXT] = ("Check the maintenance route with Wake at the plaza speaker first.",
                       "先に広場のスピーカーで蘇と保守路を確認する。")
    LOCKS[water.LOCK_TEXT] = water.LOCK_COPY
    LOCKS.update(rain.LOCKS)
    for glyph, name, target, mate, style, gate, locked, (zh, en, ja) in PORTALS:
        PROMPTS[zh] = (en, ja)
        kit.PORTALS[glyph] = dict(id=name, to=f"res://data/levels/{target}.tres", target=mate,
                                  mode=0, style=style, w=30, h=63, prompt=f"{{interact}} {zh}",
                                  requires=gate, locked=locked)
    for glyph, name, label, _, _, _, (zh, en, ja) in OBJECTS:
        key = f"{PREFIX}_{name}"
        TRANSLATIONS[zh] = (en, ja)
        kit.NPCS[key] = dict(name=label, speaker="label", facing=1, rig="", loop="", kind=1,
                              prompt=f"{{interact}} {zh}", talks=[(f"ch6_dispatch_{name}", 0)])
        if name in studio.PEOPLE:
            kit.NPCS[key].update(speaker="su", rig="su", kind=0, **studio.PEOPLE[name])
        if name == rain.DOOR:
            kit.NPCS[key].update(start_locked_locally=True, spawn_requires_flag=rain.KNOWN, spawn_unless_flag=rain.ARRIVED)
        kit.RES[glyph] = f"res://data/npcs/{key}.tres"


def plaza():
    room = kit.Area("harbor_plaza", "港區廣場（廣播前）", 68, GROUND)
    room.stand(4, "ⅰ")
    room.stand(8, "P")
    room.stand(62, "ⅱ")
    room.prop("mezzanine__grating_stairs", 2, dx=11.2, flip=True)
    room.prop("harbor_plaza__hot_drink_kiosk", 14)
    room.prop("harbor_plaza__plaza_benches", 23)
    room.prop("harbor_plaza__loudspeaker_pole", 30, dx=-3.45)
    room.prop("harbor_plaza__queue_barriers", 41)
    room.prop("anchor_phone_booth__flicker_lamp_post", 38)  # 排隊的人站在路燈底下（BG-124：矮牆後的樓退遠了，排隊那一段要有自己的光）
    room.prop("harbor_plaza__plaza_screen", 51)
    room.prop("harbor_plaza__freight_lift", 62, dx=-12.55, react="ch6_approach_lift")
    # 雨夜（SCRIPT_CH06 5、34 行，BG-123）：沒有區段時是預設的亮紫天空。和樓下電話亭巷同一場雨、同一套夜光；
    # 廣播站那套暴雨光（broadcast_storm）壓得太暗，牆和排隊的人都看不見。
    room.zone(0, "alley_calm")
    # 混合版（BG-124）：廣場上沒有開在牆上的門，樓梯、貨梯和廣播喇叭都是獨立的擺設，
    # 所以整圈是海邊防潮矮牆後、隔一條水道的街邊店面與鐵捲門街屋（這裡原本的兩種樓），只露出上面兩層，
    # 上面照舊露出暴雨的天空；粉紅亮窗只在最上層。
    room.buildings = [(0, "across_shopfront", "00", ["01", "20"], "00"),
                      (8, "across_shutter_block", "00", ["03", "12"], "00"),
                      (16, "across_shopfront", "00", ["10", "02"], "00"),
                      (24, "across_shutter_block", "00", ["30", "21"], "00"),
                      (32, "across_shopfront", "00", ["11", "20"], "00"),
                      (40, "across_shutter_block", "00", ["03", "21"], "00"),
                      (48, "across_shopfront", "00", ["01", "22"], "00"),
                      (56, "across_shutter_block", "00", ["30", "12"], "00"),
                      (64, "across_shopfront", "0", ["1", "2"], "0")]
    room.features = {"landmark": "廣場喇叭與貨梯", "loop": "貨梯上高架，出口仍可返回電話亭。"}
    return room


def overpass():
    room = kit.Area("broadcast_overpass", "廣播站高架維修道", 67, GROUND)
    room.stand(4, "ⅲ")
    room.stand(8, "P")
    room.stand(62, "ⅳ")
    room.prop("harbor_plaza__freight_lift", 4, dx=-12.55, react="ch6_approach_lift")
    # The protected bays have a solid backing for the bolted rail and control box.
    room.ceiling(16, 47, 2)
    room.platform(12, 18, 18)
    room.platform(17, 23, 16)
    room.platform(23, 46, 16)
    room.platform(46, 52, 17)
    room.platform(51, 57, 18)
    # The tread is at pixel 150 of 288 in both atlas regions, 23 world units
    # above the texture bottom. The authored path and deck therefore meet at y=256.
    room.prop("sluice_hall__catwalk_section", 17, y=16, dy=7, support="wall")
    span_pitch = 72
    span_start = 17 * kit.TILE + 93.4
    for index in range(5):
        left = span_start + index * span_pitch
        col = int(left // kit.TILE)
        room.prop("sluice_hall__catwalk_span", col, y=16, dx=round(left - col * kit.TILE, 2), dy=7,
                  support="wall")
    room.prop("harbor_plaza__lift_control_box", 34, y=14, dx=3.7, support="wall")
    # The maintenance floor runs underneath the optional upper route.
    # 電纜捲從第 15 欄挪到第 36 欄、維修道那盞壁燈旁（NE-462）：原本塞在第 18 列那段低平台正下方（上緣只差 2 像素），
    # 整個在陰影裡看不見（擺設對牆 0.40）。
    for ident, x in (("cable_reel", 36), ("sandbag_barrier", 52)):
        room.prop(f"broadcast_outside__{ident}", x, y=GROUND - 1, support="ground")
    # 這一區沒有光影區段（NE-462）：燈具與燈色寫明、發光壓低（原本燈色輪到青與洋紅，燈具一片全白）。
    room.fixed_lamps({(31, 14): "bulkhead_wall", (38, 18): "bulkhead_wall"}, glow=0.45, color="#e9e1d2")
    room.fixed_lamps({(57, 13): "street_head"}, glow=0.4, color="#ffc27a")
    # 混合版（BG-124）：這是高架上的維修道，橋面旁不會有站在橋面上的街屋；露天那段改成橋下遠處的店面與鐵捲門街屋，
    # 露出上面三層，上面照舊是暴雨的天空。橋面底下那段是橋墩的混凝土牆，看不到樓。往前庭的門開在廣播站自己的設施外牆上（不動）。
    room.buildings = [(0, "across_shopfront", "00", ["01", "20", "02"], "00"),
                      (8, "across_shutter_block", "00", ["30", "12", "00"], "00"),
                      (16, "across_shopfront", "00000000", ["01020100", "20102010"], "00000000"),
                      (48, "facility_wall", "01010", ["20120"], "00000")]
    # 地面剖面（NE-462）：鋼板地面上緣和本體一樣亮，路燈下的地面邊緣對比 0.75（門檻 1.00）；和第一章屋頂一樣畫鋼構的剖面。
    room.map_extra = getattr(room, 'map_extra', {})
    room.map_extra["ground_section"] = {"style": "steel", "start": 14, "min_level": 0.16, "fade_depth": 260, "under_deck": 1.0, "fade": 0.6, "piles": [56, 104], "pipes": 0.5, "lip_shadow": 0.7}
    room.features = {"landmark": "鋼桁架與線況表", "loop": "平台和橋下維修道互通。", "vertical": "上層可看線況，下層可直接前往前庭。"}
    return room


def relay():
    room = kit.Area("broadcast_outside", "廣播站前庭", 56, GROUND)
    room.stand(4, "ⅴ")
    room.stand(8, "P")
    room.prop("broadcast_outside__antenna_tower", 15)
    room.prop("broadcast_outside__pond_gauge_pole", 24, dx=-3.25, react="ch6_cooling_gauge")
    room.prop("broadcast_outside__cable_reel", 32)
    room.prop("broadcast_outside__pump_hut", 42, y=GROUND - 1, support="ground")
    room.prop("broadcast_outside__lamp_mast", 47, y=GROUND - 1, support="ground")
    room.prop("broadcast_outside__studio_door", 50, react="ch6_recording_door")
    water.extend_forecourt(room)
    room.features = {"landmark": "水位尺與前庭泵房", "loop": "乾台與前庭地面相通，入口可原路退回高架。"}
    return room


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="validate walkway reachability without writing output")
    options = parser.parse_args()
    configure()
    yard = relay()
    booth = water.recording_booth(kit, GROUND)
    studio.extend_canopy(yard)
    rain.extend_yard(yard)
    studio.extend_booth(booth)
    control.extend_booth(booth)
    areas = [plaza(), overpass(), yard, booth, rain.rain_alley(kit, GROUND), rain.porch(kit, GROUND)]
    for area in areas:
        for glyph, _, _, room, col, row, _ in OBJECTS:
            if room == area.id:
                area.stand(col, glyph, row)
        goals = [(area.grid.at(x, y), (x, y)) for y in range(area.h) for x in range(area.w)
                 if area.grid.at(x, y) in {*kit.PORTALS, *(r[0] for r in OBJECTS)}]
        errors = area.check() + kit.reachable(area, (8, GROUND - 1), goals)
        if errors:
            raise SystemExit("\n".join(errors))
    if options.check:
        print("Chapter Six walkable areas and all local stations validated.")
        return
    control.write_stage(Path(__file__).resolve().parents[2])
    rain.write_spec(Path(__file__).resolve().parents[2])
    kit.write_npc_files()
    kit.write_design(areas)
    for room in areas:
        room.grid.write(room.id, (kit.LEVEL_DIR, f"{PREFIX}_{room.id}_map.json"), kit._map_extra(room))
        activity = {"traversal_resource": rain.SPEC} if room.id == "rain_chase_alley" else {}
        kit.write_level(room, show_card=room.id == "harbor_plaza", **activity)


if __name__ == "__main__":
    main()
