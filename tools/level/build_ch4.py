#!/usr/bin/env python3
"""Generate the opening of Hollow Shell from the chapter map authoring kit."""

import re
import sys

sys.dont_write_bytecode = True
import build_ch1 as kit
import ch4_roof_layout as roof

CHAPTER = "ch4_hollow"
GROUND = 20
POINTS = {
    "old_k": ("pawnshop", 49, GROUND - 1),
    "egret": ("ward_reception", 20, GROUND - 1),
    "linden": ("nursing_ward", 26, GROUND - 1),
    "desk_demo": ("nursing_ward", 14, GROUND - 1),
    "voice_demo": ("nursing_ward", 42, 15),
    "cabinet": ("nursing_ward", 31, GROUND - 1),
    "staff_switch": ("nursing_ward", 55, GROUND - 1),
    "ali": ("revival_lounge", 33, GROUND - 1),
    "shift_board": ("factory_approach", 58, GROUND - 1),
    "rail_release": ("factory_loading", 37, 13),
    "workbench": ("factory_loading", 67, GROUND - 1),
    "sweep_console": ("factory_loading", 71, GROUND - 1),
    "safety_instruction": ("factory_safety", 23, GROUND - 1),
    "safety_catch": ("factory_safety", 35, 13),
    "work_observation": ("factory_work", 81, GROUND - 1),
    "egret_at_rail": ("factory_cleaning", 38, 13),
    "office_release": ("factory_cleaning", 77, GROUND - 1),
    "original_ledger": ("factory_office", 20, GROUND - 1),
    "archive_recorder": ("factory_office", 34, GROUND - 1),
    "ward_scarf": ("nursing_ward", 35, 17),
}
PEOPLE = {
    "old_k": ("老K", "old_k", "wipe_hands"),
    "egret": ("鷺", "egret", "glance"),
    "ali": ("阿梨", "ali", "wipe_hands"),
    "egret_at_rail": ("鷺", "egret", ""),
}
STATIONS = {
    "ward_scarf": "病房的舊圍巾",
    "linden": "棠", "desk_demo": "桌緣示範", "voice_demo": "收音示範",
    "cabinet": "床頭櫃", "staff_switch": "內廊開門鍵",
    "shift_board": "舊廠班表", "rail_release": "維修棘輪", "workbench": "裝卸帶工作臺",
    "sweep_console": "清掃試車台",
    "safety_instruction": "安全臺喇叭", "safety_catch": "員工門栓", "work_observation": "清理線讀數", "office_release": "工作帶終端",
    "original_ledger": "讀取原帳",
    "archive_recorder": "盤帶錄音機",
}
GLYPHS = dict(zip(POINTS, "ⓞⓔⓣⓓⓥⓒⓢⓐⓑⓡⓦⓧⓘⓤⓟⓙⓩⓛⓕⓜ", strict=True))


POINTS.update(roof.POINTS)
STATIONS.update(roof.STATIONS)
GLYPHS.update(roof.GLYPHS)

# 環境敘事（ST-63）：四個連續的對話區之間，可以看、可以讀、可以不理的東西。
POINTS.update({
    "counter_note": ("pawnshop", 52, GROUND - 1),   # 櫃台收銀機上
    "home_meal": ("pawnshop", 91, GROUND - 1),   # 餐桌上留的飯
    "shift_nurse": ("ward_reception", 27, GROUND - 1),
    "lost_box": ("revival_lounge", 50, GROUND - 1),   # 衣帽架旁
    # 清掃工作廊之前的三處提示（NE-609；台詞在 tools/story/ch4_atropos_hints.py）：不擋路，沒看也打得過。
    "loading_hand": ("revival_lounge", 19, GROUND - 1),   # 換班口，圓桌旁
    "cut_shelf": ("factory_loading", 63, GROUND - 1),
    "recount_list": ("factory_safety", 9, GROUND - 1),   # 散在工作檯旁的紙
})
PEOPLE["shift_nurse"] = ("早班護理員", "shift_nurse", "glance")
PEOPLE["loading_hand"] = ("搬運工", "loading_hand", "yawn")
STATIONS.update({"counter_note": "櫃台上的便條", "home_meal": "留給妳的飯", "lost_box": "失物招領箱", "cut_shelf": "只剩一截的貨架", "recount_list": "點貨單"})
GLYPHS.update({"counter_note": "♦", "home_meal": "㊍", "shift_nurse": "♪", "lost_box": "♫", "loading_hand": "⚐", "cut_shelf": "⚑", "recount_list": "⚒"})
# 兩處秘密空間的收藏文件（要爬上去才拿得到）：字元 -> 文件。
WARD_LIST = {"⚘": "res://data/story_items/ch4_ward_list.tres"}   # 夾在接線廊的輸送帶上
SECRET_DOCS = {"♠": "res://data/story_items/doc_ward_handover.tres", "♣": "res://data/story_items/doc_cooling_card.tres"}


def area_path(area):
    return f"res://data/levels/ch4_{area}.tres"


PORTALS = {
    "Ⅰ": ("pawn_ward", "ward_reception", "reception_pawn", "去夾層病房", "ch4_documents_wrapped",
          "先到當舖櫃檯包好回執。"),
    "Ⅱ": ("reception_pawn", "pawnshop", "pawn_ward", "回當舖", "", ""),
    "Ⅲ": ("reception_ward", "nursing_ward", "ward_entry", "進安養病房", "ch4_visit_signed",
          "先請鷺在外櫃檯簽訪客簿。"),
    "Ⅳ": ("ward_entry", "ward_reception", "reception_ward", "回病房外櫃檯", "", ""),
    "Ⅴ": ("ward_staff", "ward_reception", "reception_staff", "從內廊回外櫃檯", "", ""),
    "Ⅵ": ("reception_staff", "nursing_ward", "ward_staff", "從內廊進病房", "ch4_inner_exit_open",
          "內廊的門要從病房裡面打開。"),
    "⇈": ("reception_stairs", "factory_work", "work_stairs", "走員工梯去舊廠", "ch4_staff_stairs_open",
          "員工梯的門鎖著。"),   # 把清單還給護理員，她給的鑰匙（NE-614）；出口在清掃線的另一頭
    "⇊": ("work_stairs", "ward_reception", "reception_stairs", "走員工梯回病房", "ch4_staff_stairs_open",
          "員工梯的門鎖著。"),
    "Ⅶ": ("reception_lounge", "revival_lounge", "lounge_reception", "沿連廊去復原館", "ch4_collection_slip_saved",
          "先去床頭櫃拿公用取件聯。"),
    "Ⅷ": ("lounge_reception", "ward_reception", "reception_lounge", "回病房外櫃檯", "", ""),
    "Ⅸ": ("lounge_factory", "factory_approach", "approach_lounge", "去舊廠房", "ch4_shift_tip_known",
          "先去吧台旁找阿梨。"),
    "Ⅹ": ("approach_lounge", "revival_lounge", "lounge_factory", "回復原館", "", ""),
    "Ⅺ": ("approach_loading", "factory_loading", "loading_approach", "進舊廠裝卸帶", "ch4_factory_batch_matched",
          "先拿取件聯對外門的班表。"),
    "Ⅻ": ("loading_approach", "factory_approach", "approach_loading", "從貨門回外廊", "", ""),
    "Ⅼ": ("approach_rail", "factory_loading", "loading_rail", "沿維修高架進裝卸帶", "ch4_loader_rail_released",
          "維修棘輪在廠內，從貨門進去放開。"),
    "Ⅾ": ("loading_relay", "factory_relay", "relay_loading", "去清理線前的安全臺", "ch4_demo_cover_cleared",
          "先試一次清掃線。"),
    "Ⅿ": ("relay_loading", "factory_loading", "loading_relay", "回舊廠裝卸帶", "", ""),
    "↟": ("relay_safe", "factory_safety", "safety_relay", "進安全臺", "", ""),
    "↦": ("safety_work", "factory_work", "work_safety", "進清理工作帶", "ch4_cleaning_briefing_read",
          "先在安全臺聽完廠內廣播。"),
    "↪": ("work_arena", "factory_cleaning", "arena_work", "進清掃工作廊", "ch4_factory_work_crossed",
          "先到工作帶另一頭看讀數。"),
    "↩": ("arena_work", "factory_work", "work_arena", "退回工作帶", "", ""),
    "↥": ("arena_office", "factory_office", "office_arena", "上樓進原帳辦公室", "ch4_office_access",
          "等清理隊長撤出工作廊。"),
    "↧": ("office_arena", "factory_cleaning", "arena_office", "下樓回工作廊", "", ""),
    "↤": ("work_safety", "factory_safety", "safety_work", "退回清理線安全臺", "", ""),
    "↡": ("safety_relay", "factory_relay", "relay_safe", "回廠房接線廊", "", ""),
    "⤒": ("loading_service", "factory_safety", "safety_service", "走高架員工捷徑", "ch4_safety_shortcut_open",
          "員工門要從安全臺那一側打開。"),
    "⤓": ("safety_service", "factory_loading", "loading_service", "沿員工捷徑回裝卸帶", "ch4_safety_shortcut_open",
          "先放開安全臺的門栓。"),
    "Ⅽ": ("loading_rail", "factory_approach", "approach_rail", "沿維修高架回外廊", "ch4_loader_rail_released",
          "先放開內側的維修棘輪。"),
}

THEMES = {
    "pawnshop": ("concrete", ["shopfront", "brick_block"], "brick", 0.0, "sky_haze",   # 依劇情時段換天空（畫面線 e18ba7215）
                 ["pawnshop_front", "pawnshop_kitchen", "basement_door", "harbor_street", "radio_workbench",
                  "anchor_phone_booth", "clinic", "ch4_note"]),
    "ward_reception": ("facility_floor", ["facility_wall"], "ward_wall", 0.0, "sky_storm_steel", ["clinic", "mezzanine", "nursing_ward"]),
    "nursing_ward": ("facility_floor", ["facility_wall"], "ward_wall", 0.0, "sky_storm_steel", ["nursing_ward", "clinic"]),
    "revival_lounge": ("facility_floor", ["facility_wall"], "lounge_wall", 0.0, "sky_storm_steel", ["revival_lounge", "factory_office"]),   # 同一間復原館：和第一章一樣的暖色木牆（NE-462）
    # 廠外和屋頂是同一片舊工業區（NE-462）：原本的鐵捲門樓與倉庫立面滿牆彩色圓窗，像公寓區；換成屋頂那套廠房立面。
    "factory_approach": ("asphalt", ["factory_roof"], "hangar_wall", 0.0, "sky_storm_steel",
                         ["abandoned_factory", "factory_office"]),
    "factory_relay": ("steel_plate", ["warehouse"], "pier_concrete", 0.0, "sky_storm_steel", ["abandoned_factory"]),
    "factory_cleaning": ("steel_plate", ["warehouse"], "gray_brick", 0.0, "sky_storm_steel",
                         ["abandoned_factory", "factory_office", "rain_chase_alley", "basement_door"]),
    # 舊廠的原帳辦公室（NE-462）：原本是診所的灰色櫃板加青色燈條，看起來像病房；換成上漆的綠色木板牆，對上色彩表的灰綠（#46504a）。
    "factory_office": ("facility_floor", ["facility_wall"], "kitchen_green_panel", 0.0, "sky_storm_steel", ["factory_office", "recording_booth"]),
    "factory_work": ("steel_plate", ["warehouse"], "factory_sheet", 0.0, "sky_storm_steel", ["abandoned_factory", "factory_office"]),
    "factory_safety": ("steel_plate", ["warehouse"], "maintenance_wall", 0.0, "sky_storm_steel", ["abandoned_factory", "factory_office"]),
    "factory_loading": ("steel_plate", ["warehouse"], "dark_brick", 0.0, "sky_storm_steel",
                        ["abandoned_factory", "factory_office"]),
}


PORTALS.update(roof.PORTALS)
THEMES.update(roof.THEMES)


def _configure():
    kit.PREFIX = "ch4"
    kit.CHAPTER = CHAPTER
    kit.PORTALS = {
        glyph: dict(id=ident, to=area_path(target), target=target_id, mode=0, style="door", w=32, h=68,
                    prompt=f"{{interact}} {prompt}", requires=requires, locked=locked)
        for glyph, (ident, target, target_id, prompt, requires, locked) in PORTALS.items()
    }
    kit.PORTALS["⊠"] = dict(id="gallery_office", to="", target="", mode=0, style="door", w=32, h=68,
                            prompt="{interact} 開門", locked="這扇門焊死了，打不開。")   # 二樓走廊左端，辦公室那一側封掉了
    kit.PORTALS["↻"] = dict(id="office_sunday_replay", to="", mode=0, style="door", w=28, h=64,
                            local_replay="res://game/cutscene/local_replay/last_sunday.tscn",
                            prompt="{interact} 回到最後一個週日", requires="ch4_original_ledger_saved",
                            locked="先看辦公桌上的原帳。")
    kit.PORTALS["⟹"] = dict(
        id="pawnshop_next_day", to="res://data/levels/ch5_pawnshop.tres", target="", mode=0,
        style="hidden", w=32, h=44, prompt="{interact} 休息到隔天",
        requires="ch4_pawnshop_homecoming_seen", locked="帶回來的原帳還沒跟老K談完。",
    )
    for glyph in ("⟱", "⇣"):
        kit.PORTALS[glyph]["style"] = "hidden"
    prompts = {
        "original_ledger": "看原帳",
        "archive_recorder": "聽第三十一版錄音",
        "old_k": "和老K說話",
        "egret": "和鷺說話",
        "linden": "和棠說話",
        "desk_demo": "看桌緣示範",
        "voice_demo": "開床邊電台",
        "cabinet": "開床頭櫃",
        "ward_scarf": "看掛勾上的舊圍巾",
        "staff_switch": "打開內廊的門",
        "ali": "和阿梨說話",
        "counter_note": "看櫃台上的便條",
        "home_meal": "坐下來吃飯",
        "shift_nurse": "和早班護理員說話",
        "lost_box": "看失物招領箱",
        "loading_hand": "和搬運工說話",
        "cut_shelf": "看只剩一截的貨架",
        "recount_list": "拿起點貨單",
        "shift_board": "看舊廠的班表",
        "rail_release": "放開維修棘輪",
        "workbench": "看清理線",
        "sweep_console": "試一次清掃線",
        "safety_instruction": "聽清理線廣播", "safety_catch": "放開員工門栓",
        "work_observation": "看白線的讀數",
        "egret_at_rail": "看鷺怎麼樣了",
        "office_release": "看工作廊的終端",
    }
    prompts.update(roof.PROMPTS)
    kit.NPCS = {}
    kit.RES = {}
    for binding, glyph in GLYPHS.items():
        ident = f"ch4_{binding}"
        name, speaker, loop = PEOPLE[binding] if binding in PEOPLE else (STATIONS[binding], "label", "")
        kit.NPCS[ident] = dict(name=name, speaker=speaker, rig=speaker if binding in PEOPLE else "",
                              loop=loop, facing=-1, kind=0 if binding in PEOPLE else 1,
                              prompt=f"{{interact}} {prompts[binding]}", talks=[(f"ch4_dispatch_{binding}", 0)])
        kit.RES[glyph] = f"res://data/npcs/{ident}.tres"
    kit.NPCS["ch4_home_meal"].update(spawn_requires_flag="ch4_pawnshop_homecoming_seen", spawn_unless_flag="ch4_kept_plate_finished")
    kit.NPCS["ch4_lamp_bedside"].update(spawn_requires_flag=roof.MIC_REQUESTED)
    kit.RES["Ƶ"] = "res://data/props/ch4_sweep_sample.tres"
    # 玩法線的機關（字元在每一章同義）。
    kit.RES.update({"Ω": "res://data/props/conveyor.tres", "φ": "res://data/props/live_cable.tres", "¡": "res://data/props/suspended_crate_low.tres",
                    "X": "res://data/props/ch1_secret_wall.tres", "q": "res://data/props/credits_large.tres",
                    "V": "res://data/shops/ch1_pawn.tres"})
    kit.NPCS["ch4_egret"].update(spawn_unless_flag="ch4_egret_departed")
    kit.NPCS["ch4_shift_nurse"].update(rig="nurse")   # 講者是 shift_nurse，外觀用護理員的骨架
    kit.NPCS["ch4_shift_nurse"]["talks"] += [   # 第三章的便當盒（NE-614）：先說完她自己的事，再各提一次
        (f"ch4_t_lunchbox_nurse_{end}", 0, 0, {"after_scene": "ch4_t_nurse_first", "once": True, **needs})
        for end, needs in (("returned", {"requires_flag": "ch3_lunchbox_returned"}), ("pawned", {"requires_flag": "ch3_lunchbox_pawned"}),
                           ("kept", {"requires_held_item": "ch3_iron_lunchbox"}))]
    # 病房的寄放清單（NE-614）：說好拿回來的，鷺離開以前交給她；鷺離開以後，她講傘架上那把傘。
    kit.NPCS["ch4_shift_nurse"]["talks"] += [
        ("ch4_t_list_nurse", 0, 0, {"requires_flag": "ch4_ward_list_returning", "unless_flag": "ch4_egret_departed", "requires_held_item": "ch4_ward_list", "once": True}),
        ("ch4_t_list_rack_returned", 0, 0, {"requires_flag": "ch4_ward_list_returned", "after_scene": "ch4_t_nurse_egret_gone", "once": True}),
        ("ch4_t_list_rack_sold", 0, 0, {"requires_flag": "ch4_ward_list_sold", "after_scene": "ch4_t_nurse_egret_gone", "once": True})]
    kit.NPCS["ch4_loading_hand"].update(rig="night_worker")
    kit.NPCS["ch4_recount_list"].update(spawn_unless_flag="ch4_recount_list_taken")
    kit.RES.update({**SECRET_DOCS, **WARD_LIST})
    kit.NPCS["ch4_egret_at_rail"].update(spawn_requires_flag="ch4_atropos_midpoint_ready", spawn_unless_flag="ch4_egret_departed")
    kit.NPCS["ch4_office_release"].update(spawn_requires_flag="ch4_atropos_retreat_ready", spawn_unless_flag="ch4_office_access")
    kit.RES.update({
        "⦿": "res://data/enemies/atropos.tres",
        "b": "res://data/enemies/slasher.tres",
        "d": "res://data/enemies/searchlight_drone.tres",
        # 天穹清理隊（NE-470 整理好的舊關卡敵人；字元只在這裡用，舊示範關卡的 v、Z 在第一章另有意思）。
        "Щ": "res://data/enemies/heavy_gunner.tres",
        "Ф": "res://data/enemies/sniper.tres",
        # NE-457：鎮暴員（持盾衝鋒）與擲彈兵（拋射榴彈）；第三章劇本限定機房裝置，天穹的人形部隊放在第四章舊廠。
        "Ѫ": "res://data/enemies/shield_rusher.tres",
        "Ѧ": "res://data/enemies/mortar.tres",
        # 第四章的清理隊磁軌槍（玩法線 NE-433）：外廊入口，第一次遇到鎮暴員之前；字元只在這裡用（MAP_GLYPHS.md）。
        "⟿": "res://data/weapon_grants/ch4_railgun.tres",
        "⭙": "res://data/props/ch4_lower_sweep.tres",
        "⭗": "res://data/props/ch4_upper_sweep.tres",
        "⧈": "res://data/props/ch4_work_test_cover.tres",
        "▧": "res://data/props/ch4_arena_cover.tres",
    })
    kit.ENEMY_NAMES.update({"b": "切割者", "d": "探照無人機", "Щ": "重裝機槍手", "Ф": "狙擊手", "Ѫ": "鎮暴員", "Ѧ": "擲彈兵"})
    kit.THEMES = THEMES
    kit.STORY = {"pawnshop": {"intro": "ch4_t_note_open", "home_meals": {"ch4_kept_plate_finished": True}}}   # CH4-1 留言條（ST-70）
    kit.placement_id = lambda ident: "ch1_pawnshop" if ident == "pawnshop" else f"ch4_{ident}"


def _pawnshop():
    area = kit.Area("pawnshop", "當舖（赴約）", 112, GROUND, indoor=True)
    kit.pawnshop_shell(area, lot=kit.PAWNSHOP_LOT_DAY, basement_react="basement_lamp_left_on")   # 早上門縫還亮著，她出門以後才關（ST-97）
    kit.dress_pawnshop_lot(area, "clinic__fern_pot", "harbor_street__umbrella_stand",
                           "harbor_street__steam_manhole", "anchor_phone_booth__trash_bags")
    area.stand(41, "P")
    area.stand(56, "V")   # 櫃台照常買補給、典當、改裝：第四章拿到的磁軌槍只有這裡能改
    area.stand(74, "Ⅰ")
    area.stand(79, "⟹")
    # 老K的便條：和過場（CH4-1）特寫的是同一張紙（NE-575）
    area.prop("ch4_note__counter", 52, dx=63, dy=-20, ground=True, support="prop",
              support_id="pawnshop_front__counter_register", support_x=52, support_dy=16)
    # 廚房門邊的掛鉤：兩支鉤子只掛著一件濕外套（CH4-4 老K去替凜拿外套的地方，NE-575）
    area.prop("ch4_note__coat_hooks", 86, y=17, dy=3, support="wall")
    return area


def _reception():
    area = kit.Area("ward_reception", "病房外櫃檯", 53, GROUND, indoor=True)
    area.ceiling(1, 51, 7)
    area.zone(0, "ward_reception")
    for x in (8, 20, 38):
        area.lamp(x, 8)
    area.stand(3, "Ⅱ")
    area.stand(8, "P")
    area.stand(32, "Ⅲ")
    area.stand(43, "Ⅵ")
    area.stand(49, "Ⅶ")
    area.prop("clinic__waiting_chairs", 13)
    area.prop("clinic__reception_window", 21)   # 照護者（27）站在櫃台旁邊，螢幕不在她的臉後面
    area.prop("nursing_ward__folded_wheelchair", 29)   # 推來就沒有人來接回去的輪椅（BG-140）
    area.stand(17, "⇈")
    area.prop("clinic__umbrella_stand", 37)   # 進病房前放傘的地方：鷺每個禮拜天都放在這裡（NE-614）
    area.prop("clinic__fern_pot", 35)
    area.prop("clinic__water_dispenser", 39)
    area.prop("clinic__reading_desk", 46)
    return area


def _ward():
    area = kit.Area("nursing_ward", "安養病房", 65, GROUND, indoor=True)
    area.ceiling(1, 63, 6)
    area.zone(0, "clinic_ward")
    for x in (10, 26, 42, 57):
        area.lamp(x, 7)
    area.stand(3, "Ⅳ")
    area.stand(6, "P")
    area.stand(60, "Ⅴ")
    area.platform(34, 36, 18)
    area.platform(38, 46, 16)
    area.platform(50, 52, 18)   # 第 48 欄是側窗床位的門，平台讓開門框（BG-124）
    # 備品頂架（地圖線）：從收音座右端再往上一層，沿推車上方的頂架走到盡頭拿備品費，
    # 再落回內廊門旁，是一條和病房地面平行的路。
    area.platform(48, 55, 12)
    area.stand(54, "q", row=11)
    area.stand(52, "♠", row=11)   # 備品頂架上的交班便條（ST-63）
    area.prop("clinic__queue_number_display", 14, y=14, support="wall")
    area.prop("nursing_ward__rain_window_wide", 25, y=16, support="wall")   # 窗台到腰，坐著也看得到外面（BG-124）
    area.prop("nursing_ward__bed_curtain", 18)   # 床邊的隔簾，隔壁床已經搬走（BG-140）
    area.prop("nursing_ward__ward_bed", 20)
    area.prop("nursing_ward__linden_seated", 26, dx=-4)
    area.prop("nursing_ward__bedside_locker", 31)
    area.prop("nursing_ward__scarf", 35, y=17, dy=-9, support="wall")
    area.prop("nursing_ward__bedside_radio", 42, y=15)
    area.map_extra = {"street_acts": ["res://data/street_acts/ch4_song_request.json"], "voices": [{"cell": [42, 15], "speaker": "ward_radio"}]}
    area.prop("nursing_ward__nurse_cart", 53, y=GROUND - 1)   # 頭上有備品頂架：寫明站在地板上
    area.prop("clinic__queue_number_display", 55, y=15, support="wall")
    roof.install_ward_door(area)
    area.features = {"loop": "病房內廊回外櫃檯；收音座往上的備品頂架落回內廊門旁。", "landmark": "雨窗與棠的床位。",
                     "vertical": "地面、上層靠窗的收音座與推車上方的備品頂架。", "secret": "備品頂架盡頭的信用點（x=54）"}
    return area


def _lounge():
    area = kit.Area("revival_lounge", "復原館的換班口", 61, GROUND, indoor=True)
    area.ceiling(1, 59, 10)
    area.zone(0, "lounge_safe")
    area.stand(4, "Ⅷ")
    area.stand(8, "P")
    area.stand(56, "Ⅸ")
    area.prop("revival_lounge__booth_sofa", 9)
    area.prop("revival_lounge__round_table_stools", 16)
    area.prop("revival_lounge__jukebox", 22)
    area.map_extra = {"street_acts": ["res://data/street_acts/ch4_half_crate.json"]}
    area.prop("revival_lounge__bar_counter", 30)
    area.prop("revival_lounge__bottle_wall_shelf", 31, y=14, support="wall")
    area.prop("revival_lounge__menu_board", 43, y=14, support="wall")
    area.prop("revival_lounge__hat_coat_rack", 51)
    area.prop("factory_office__blinds_rain_window", 16, y=15, support="wall")   # 和第二章外面看到的是同一種窗（BG-124）
    area.prop("revival_lounge__corner_plant_string_lights", 46)
    for x in (10, 24, 41, 53):
        area.lamp(x, 11)
    # 第 41 欄的霓虹燈管在畫面邊緣是一整塊白（NE-462）：同一款燈具、發光壓低到看得出燈管；
    # 寫明燈具的燈不佔輪流換款的序號，所以後面第 53 欄也照原本的款式寫明。
    area.fixed_lamps({(41, 11): "neon_tube_bracket"}, glow=0.35, existing=True)
    area.fixed_lamps({(53, 11): "led_lantern"}, existing=True)
    # 故事小擺設（畫面線 BG-80，scene_props/common；位置照 tools/scenarios/story_props_scenario.gd 的 PLACEMENTS）
    area.prop("common__lost_and_found_box", 50, ground=True)
    return area


def _factory_approach():
    area = kit.Area("factory_approach", "舊廠外廊", 70, GROUND)
    area.zone(0, "factory_rust")
    area.stand(4, "Ⅹ")
    area.stand(8, "P")
    area.stand(63, "Ⅺ")
    area.platform(39, 42, 18)
    area.platform(44, 47, 16)
    area.platform(49, 62, 14)
    area.stand(57, "Ⅼ", row=13)
    area.prop("abandoned_factory__rust_tank", 15)
    area.prop("abandoned_factory__oil_drum_spill", 30)
    area.ceiling(52, 68, 4)
    area.prop("factory_office__stopped_clock", 59, y=11, dx=-3, support="wall")   # 門與第 60 欄柱子之間的牆上
    area.prop("factory_office__bulletin_board", 59, y=17, support="wall")   # 平台底下的牆上，不被平台切掉（BG-140）
    area.prop("abandoned_factory__broken_conveyor", 48, y=GROUND - 1)   # 停在平台底下的地面：放在平台上左邊兩支腳是懸空的（BG-140）
    # 外門守衛（地圖線 NE-451）：重裝機槍手站在維修架底下守貨門。地面路有兩個掩護箱，槍管轉起來就躲；
    # 或從左邊的階梯上維修架，走到他頭頂再落到背後。
    area.stand(36, "▧")
    area.stand(46, "▧")
    area.encounter("外門守衛", 33, 62, [(52, "Щ")])
    # 外廊巡守（NE-457）：鎮暴員第一次出現在西段的開闊平路。頭頂沒有屋頂可以跳過牠打背後；退回入口那面牆，
    # 引牠衝鋒撞牆暈眩再打正面。視線約 14 格，從入口看不到牠；和外門守衛的區段分開，兩個擋正面的不同時出現。
    area.encounter("外廊巡守", 16, 31, [(27, "Ѫ")])
    # 清理隊磁軌槍（NE-433）：唯一打得穿盾的槍，放在入口、巡守之前，第一次遇到鎮暴員就有第二種打法。
    area.stand(12, "⟿")
    # 外廊的燈（NE-462）：原本第 12、37 欄的燈在第 9 列，上面沒有屋頂、離地太高立不了桿，畫不出燈具，第 12 欄還是壞燈，
    # 外廊西段整片黑。改成第 12 列的路燈（燈具寫明、不會壞）；廠外照設計保留暗色（CH04_FACTORY_APPROACH.md 第 14 行），光量壓低。
    area.fixed_lamps({(12, 12): "street_head", (37, 12): "street_head"}, glow=0.7, energy=0.6)
    area.lamp(61, 9)
    area.backdrop = [layer for layer in kit.BACKDROP if layer[0] != "near_foreground"]   # 和屋頂一樣不要近處的電線桿剪影
    # 廠外的立面給一層冷色的環境光（只乘在立面上）：整排廠房的輪廓在整個寬度讀得出來，比屋頂暗一階；不加燈、燈不加亮。
    area.facade_ambient = (0.7, 0.82, 1.0, 1.66)
    # 回復原館的門開在一段正常大小的紅磚廠房上（BG-143）：原本門框立在遠處的廠房前面。
    area.buildings = [(0, "street_brick", "331", ["220"], "110"), (12, "street_wall", "1021", [], "0010"),
                      (28, "street_depot", "012345", ["011010"], "011102")]   # 遠處那排縮小的廠房換成走道邊的貨倉與圍牆（BG-124）
    area.features = {"landmark": "外門班表與沿牆升高的維修架。", "loop": "裝卸帶的上層可返回外廊。"}
    return area


def _factory_loading():
    area = kit.Area("factory_loading", "舊廠裝卸帶", 82, GROUND, indoor=True)
    area.ceiling(1, 80, 4)
    area.zone(0, "ch4_loading_bay")
    area.stand(4, "Ⅻ")
    area.stand(7, "P")
    area.stand(12, "C")
    area.stand(76, "Ƶ")
    area.platform(19, 22, 18)
    area.platform(24, 27, 16)
    area.platform(29, 48, 14)
    area.stand(44, "Ⅽ", row=13)
    area.stand(31, "⤒", row=13)
    area.stand(78, "Ⅾ")
    area.platform(51, 53, 16)
    area.platform(55, 58, 18)
    # 高架砲位（NE-457）：擲彈兵站在上層貨門（x=44）旁，地面兩個掩護箱分在左右階梯底下。
    # 被看到就躲箱後或換到另一個箱子，或從左右任一端的階梯上去貼近，近身牠只能後退。
    # 射程約 19 格：碰不到入口的電話（x=12）與東端的清掃試車台（x=71）。
    # 清掃示範是教玩家認清掃線的時刻（劇本第四章 137 行），所以示範完成之前牠不在；完成之後玩家第一次走近，
    # 牠從上層貨門走出來站上砲位。讀檔或死亡重來時示範已經看過，就直接在砲位上。
    area.encounter("高架砲位", 18, 58, [(45, "Ѧ", 13)])
    # 還會抓人的機器手臂（NE-707，手臂本身在 data/area_films/ch4_factory_loading.json 的 hunters）：第一次走進來，
    # 高架走道上的兩個切割者就在燈底下走，先被抓去沖壓機的是他們。東段那一支照的是往試車台的路。
    area.encounter("走道巡查", 29, 43, [(32, "b", 13), (40, "b", 13)])
    # 東段手臂的油管打破之後垂在第 66～69 欄，踩著它才上得去這截剩下的維修走道（NE-707）。
    area.platform(73, 75, 12)
    area.stand(74, "q", row=11)
    area.map_extra = {"staged_enemies": [{"cell": [45, 13], "flag": "ch4_demo_cover_cleared", "door": [44, 13]}]}
    area.stand(25, "▧")
    area.stand(53, "▧")
    area.prop("abandoned_factory__press_machine", 13)
    area.prop("abandoned_factory__cleaner_gear_case", 59)
    area.prop("abandoned_factory__cut_shelf", 63)   # 有人切到一半、又走回來看的貨架（NE-609）
    for x in (66, 73):
        area.prop("abandoned_factory__footprints_return", x, y=GROUND - 1, dy=0.9)   # 從貨架到門口，來回好幾趟
    # 廢掉的貨場（BG-144）：破掉的高窗、牆上的破洞、被撞歪的貨門；都放在兩根柱子之間，不壓到平台上的門與砲位。
    area.prop("abandoned_factory__sash_window_bank", 13, y=12, support="wall")
    area.prop("abandoned_factory__sash_window_bank", 61, y=12, support="wall")
    area.prop("abandoned_factory__ruin_view_brick", 50, y=12, support="wall")
    area.prop("abandoned_factory__dock_shutter_bent", 38, y=GROUND - 1, support="wall")
    area.prop("abandoned_factory__scrap_pile", 67)
    area.prop("abandoned_factory__power_panel", 73, y=18, dx=-2, support="wall")   # 手搆得到的高度，在柱子與掛衣桿之間；第 64 欄會蓋住只剩一截的貨架（NE-609）
    for x in (10, 25, 45, 58, 72):
        area.lamp(x, 5)
    area.features = {"landmark": "入口可見的鏽蝕沖壓機。", "loop": "維修棘輪通往外廊上層。",
                     "vertical": "固定地板與兩側階梯連成環路。"}
    return area




def _factory_relay():
    area = kit.Area("factory_relay", "廠房接線廊", 94, GROUND, indoor=True)
    area.zone(0, "ch4_loading_bay")
    area.ceiling(1, 92, 4)
    area.stand(4, "Ⅿ")
    area.stand(8, "P")
    area.stand(89, "↟")
    # 上面那條路走在接線廊自己的東西上（BG-167）：配電櫃 → 牆上的線槽 → 斷掉垂到地上的那一截（斜坡，中途可以上下）
    # → 線盤 → 大水管（中間爆開，掉得下去）→ 水槽頂 → 發電機。底下全程走得通。
    area.platform(9, 11, 16, "switch_box", "線槽裡的電線都從這個櫃子出來")
    area.platform(14, 22, 14, "cable_tray", "架著全廠電線的線槽，沿著牆走")
    area.platform(27, 32, 14, "cable_tray", "同一條線槽，中間那一段掉了")
    area.slope(33, 44, 14, GROUND, "線槽鬆脫，一頭垂到地上", kind="cable_tray_fallen")
    area.platform(47, 49, 17, "cable_reel", "來換電線的人留下的線盤")
    area.stands[-1]["x0"] = 46   # 左邊的插頭和軸踩不住
    area.platform(51, 57, 14, "burst_pipe", "送冷卻水的主管，凍裂後沒人關")
    area.platform(61, 63, 14)
    area.stands[-1]["x1"] = 65   # 圖一路畫到彎頭；中間爆開的三格踩不住
    area.platform(68, 77, 15, "boiler_tank", "存冷卻水的水槽，槽頂的走道給人檢查用")
    area.stands[-1].update(x0=66, x1=79)   # 兩頭圓的封板踩不住
    area.platform(80, 83, 17, "generator", "停電時給這條線用的發電機")
    area.combat = True
    # 下層巡查是重裝機槍手（NE-455，原本是第一章的清掃兵）：正面擋子彈、站在積水裡，射斷電纜的電擊穿過正面裝甲；
    # 也可以從頭上的維修架越過牠、落到背後。
    area.encounter("下層巡查", 29, 42, [(33, "Щ")])
    # 切割者會從主角頭上翻到背後（NE-424）：只在頭頂沒有走道的地方翻得起來。放在東端出口前的開闊地，
    # 右邊是盡頭的牆，玩家背靠牆就能化解；原本第 40 欄頭上有走道，只會正面撲。
    area.encounter("出口看守", 84, 92, [(85, "b")])
    # 出口前的積水與斷電纜（NE-451）：把切割者引到水裡再射斷電纜，不用和牠硬拚；背後是積水時牠也翻不過來。
    area.stand(88, "φ")
    # 輸送帶（NE-407）：往右帶，射馬達反轉。帶子上夾著病房的單子（NE-613）：追上去拿，或讓它轉回來。
    area.stand(13, "Ω")
    area.stand(14, "⚘")
    area.stand(32, "φ")   # 斷電纜（NE-407）：下層巡查的重裝機槍手站在積水裡
    # 吊掛貨箱（NE-456）：正面打重裝機槍手的掩護。從天花板吊到線槽掉了的那個缺口裡、積水左邊；
    # 射斷吊鏈，貨箱落在輸送帶上（帶子只帶得動人，貨箱不會被帶走），之後一直擋在玩家與牠之間：
    # 牠看不到就不轉管，躲在箱後等牠散熱再上前。
    area.stand(25, "¡")
    # 上層換成狙擊手（NE-451）：站在水槽頂，雷射掃過下層的長路，躲到水槽或水管底下就斷線。
    area.encounter("高處探頭", 58, 78, [(63, "d", 10), (74, "Ф", 14)])
    # 管線與電纜的一區（BG-144）：剝落露筋的牆，水從這些地方漏下來。爆開的主管和掉下來的線槽現在是走得上去的路（BG-167）。
    area.prop("abandoned_factory__spalled_concrete", 11, y=11, dx=4, support="wall")
    area.prop("abandoned_factory__power_panel", 45, y=18, dx=-10, support="wall")   # 手搆得到的高度，線槽和線盤之間的空牆
    # 每一段能站的東西上面都有一盞（BG-166 之後邊緣不會自己亮）；缺口和水管中間爆開的地方留暗
    for x in (7, 19, 31, 46, 55, 76, 87):
        area.lamp(x, 5)
    area.features = {"landmark": "爆開的大水管和旁邊的水槽。", "loop": "線槽斷掉的那一截從上層斜到地面，之後線盤和水管再接回上層；底層可不停步穿過。",
                     "vertical": "上層有探頭，地面有看守。", "reward": "可抵達能回裝卸帶的安全臺。"}
    return area


def _factory_safety():
    area = kit.Area("factory_safety", "清理線安全臺", 45, GROUND, indoor=True)
    area.zone(0, "ch4_loading_bay")
    area.ceiling(1, 43, 4)
    area.stand(4, "↡")
    area.stand(8, "P")
    area.stand(18, "C")
    area.platform(22, 25, 18)
    area.platform(27, 30, 16)
    area.platform(32, 41, 14)
    area.stand(39, "⤓", row=13)
    area.stand(41, "↦")
    area.prop("factory_office__scattered_papers", 9)   # 抄了又劃掉的點貨單（NE-609）
    area.prop("abandoned_factory__work_bench", 12, dx=6)   # 看螢幕的人的工作檯，燈還開著：在這裡把病房的單子塗出字（NE-614）
    area.prop("abandoned_factory__return_box", 16)   # 天穹的回收櫃：撿到公司的東西投進去就領錢
    area.prop("abandoned_factory__cleaner_gear_case", 28, y=GROUND - 1)
    area.prop("common__watch_monitor", 14, y=16, support="wall")   # 看守清理線的黑白螢幕（ST-90）
    area.map_extra = {**getattr(area, "map_extra", {}), "street_acts": ["res://data/street_acts/ch4_pen.json"]}   # 螢幕裡：她讓開一枝筆，撿起來放回去
    area.prop("abandoned_factory__power_panel", 19, y=18, dx=6, support="wall")   # 手搆得到的高度
    area.prop("abandoned_factory__patched_plates", 27, y=13, support="wall")   # 有人在用、補過的牆（BG-144）
    area.prop("floor_marking", 30, y=GROUND - 1)
    area.prop("factory_office__bulletin_board", 36, y=9, support="wall")
    for x in (9, 20, 31, 39):
        area.lamp(x, 5)
    roof.install_safety_stairs(area)
    area.features = {"landmark": "黃標線旁的檢查點。", "loop": "上層員工門回裝卸帶，原路可回接線廊。"}
    return area


def _factory_work():
    area = kit.Area("factory_work", "清理工作帶", 88, GROUND, indoor=True)
    area.zone(0, "ch4_loading_bay")
    area.ceiling(1, 86, 4)
    area.stand(4, "↤")
    area.stand(8, "P")
    area.stand(42, "C")
    for x0, x1, y in ((10, 14, 18), (16, 20, 16), (22, 37, 14), (40, 48, 14),
                      (51, 72, 14), (74, 78, 16), (80, 82, 18)):   # 最後一階停在門前面，不插進門框（BG-124）
        area.platform(x0, x1, y)
    area.stand(29, "⭙")
    area.stand(30, "⧈")
    area.stand(60, "⭗", row=13)
    area.stand(84, "↪")
    area.stand(71, "⇊")
    # 鏽浪板牆被撕開（BG-144）；小警示鐵牌只釘在清掃線前面。
    area.prop("abandoned_factory__danger_plate", 26, y=18, support="wall")
    area.prop("abandoned_factory__danger_plate", 54, y=10, support="wall")
    area.prop("abandoned_factory__sash_window_bank", 1, y=12, support="wall")
    area.prop("abandoned_factory__torn_sheet_wall", 39, y=13, support="wall")
    area.prop("abandoned_factory__torn_sheet_wall", 63, y=13, support="wall")
    area.prop("abandoned_factory__fallen_beam_rubble", 56, y=GROUND - 1)
    area.prop("floor_marking", 24, y=GROUND - 1)
    area.prop("floor_marking", 34, y=GROUND - 1)
    area.prop("floor_marking", 55, y=13)
    area.prop("abandoned_factory__rust_tank", 45, y=GROUND - 1)   # 沖壓機比平台高，會被攔腰切斷；換成放得進底下的水槽（BG-124）
    area.prop("abandoned_factory__power_panel", 65, y=18, support="wall")   # 手搆得到的高度，在兩根平台托架之間
    for x in (10, 27, 42, 60, 78):
        area.lamp(x, 5)
    area.features = {"landmark": "亮線間隔顯示的固定工作帶。", "loop": "低處和高架交錯，可從另一層繞過白線。",
                     "vertical": "前段掃底層、後段掃上層。", "reward": "另一端能看見頭目工作廊。"}
    return area


def _factory_cleaning():
    area = kit.Area("factory_cleaning", "清掃工作廊", 94, GROUND, indoor=True)
    area.zone(0, "ch4_loading_bay")
    area.ceiling(1, 92, 4)
    area.stand(4, "↩")
    area.stand(8, "P")
    # 頭目前的電話亭（NE-461）：工作廊入口、第一座台階之前。死在清理隊長手上從這裡醒來，不再走回工作帶中段或安全臺；
    # 離清理隊長 50 格（醒來距離 17.5 格、索敵 20 格），離兩道白線的範圍都遠。
    area.stand(14, "C")
    area.stand(88, "↥")
    # 右半邊是平地（NE-609）：清理隊長在這裡拉線，擺的貨由 data/bosses/atropos.json 的 hooks.goods 決定（會被她擦掉）。
    # 上面那條路（BG-167）：停在牆邊的洗地車 → 二樓鋼走廊 → 塌下來的屋頂，一頭卡在走廊斷口、一頭落在地上，一路滑到清理隊長面前。
    area.platform(20, 23, 17, "floor_sweeper", "清掃隊停在牆邊的車")
    area.stands[-1]["x1"] = 24   # 車頭的刷子伸到車棚外面
    area.platform(26, 40, 14, "gallery", "從二樓辦公室的門出來、通往廠房的走廊；門焊死了，右端被屋頂撞斷", posts=(26, 39))
    area.stands[-1]["x1"] = 42   # 撞斷翹起來的那一截踩不住
    area.stand(27, "⊠", row=13)
    area.slope(41, 53, 14, GROUND, "屋頂塌下一片，一頭卡在走廊上，一頭落到地上", kind="fallen_roof")
    area.stand(64, "⦿")
    area.prop("floor_marking", 16, y=GROUND - 1)
    area.prop("abandoned_factory__press_machine", 80, y=GROUND - 1)   # 頭上沒有平台的地方（BG-124）
    # 屋頂塌下一角（BG-144）：洞口在上面，掉下來的那一片斜在正下方（BG-167）。
    area.prop("abandoned_factory__collapsed_roof", 43, support="ceiling", ceiling_row=4)
    area.prop("abandoned_factory__ruin_view_gray", 75, y=13, support="wall")
    area.prop("abandoned_factory__sash_window_bank", 13, y=12, support="wall")
    area.prop("abandoned_factory__sash_window_bank", 31, y=12, support="wall")
    # 走廊底下的牆管一直在滴，桶子和拖把就放在底下，沒有人來修（BG-140）
    area.prop("rain_chase_alley__wall_pipe_run", 35, y=GROUND - 1, support="wall")
    area.prop("basement_door__junk_pile", 33, y=GROUND - 1)
    area.prop("abandoned_factory__power_panel", 76, y=18, support="wall")   # 手搆得到的高度（BG-140）
    area.prop("basement_door__wet_floor_sign", 72, y=GROUND - 1)   # 清掃隊立的地面濕滑牌，取代比人還高的警告牌（BG-140）
    for x in (10, 40, 64, 86):
        area.lamp(x, 5)
    # 大燈照得到洗地車和清理隊長那一頭（BG-167）；不掛在斜坡、車頂和屋頂破洞的正前方：地上的光圈是平的，比車頂寬
    area.fixed_lamps({(17, 5): "highbay_pendant", (71, 5): "highbay_pendant"})
    # 清理隊長核對名單的地方立著一盞工地燈（NE-577）：沒有它，深色工作服和後面的牆一樣暗
    area.fixed_lamps({(68, GROUND - 5): "tripod_flood"}, glow=0.4, energy=0.7)
    area.fixed_lamps({(37, GROUND - 5): "cage_worklight"}, glow=0.6, energy=0.8, radius=0.6)   # 走廊底下漏水的牆管與桶子（BG-140）
    area.features = {"landmark": "鷺所在的固定上層欄杆。", "vertical": "洗地車上得了二樓走廊，塌下來的屋頂從走廊滑到地面。",
                     "loop": "走廊底下也走得通，屋頂從地面走得回走廊；可退回清掃工作帶。"}
    return area


def _factory_office():
    area = kit.Area("factory_office", "原帳辦公室", 42, GROUND, indoor=True)
    area.zone(0, "clinic_ward")
    area.ceiling(1, 40, 5)
    area.stand(4, "↧")
    area.stand(8, "P")
    area.stand(39, "↻")
    area.prop("factory_office__desk_with_ledger", 20)
    area.prop("factory_office__blinds_rain_window", 16, y=15, dx=8, support="wall")   # 廠長坐著就看得到廠區（BG-124）
    area.prop("factory_office__stopped_clock", 26, y=12, dx=4, support="wall")   # 第 24 欄是柱子，掛在旁邊的牆上
    area.prop("factory_office__bulletin_board", 29, y=14, support="wall")
    area.prop("factory_office__toppled_chair", 25)   # 輪子掉了的椅子，人走了就沒再扶正（BG-140）
    area.prop("factory_office__filing_cabinet", 34)
    area.prop("recording_booth__reel_recorder", 34, y=GROUND - 4, dx=-2, dy=6,
              support="prop", support_id="factory_office__filing_cabinet", support_x=34)
    area.prop("floor_marking", 30, y=GROUND - 1)
    for x in (10, 22, 34):
        area.lamp(x, 7)
    roof.install_office_stairs(area)
    area.features = {"landmark": "停在下班時間的時鐘和月報板。"}
    return area


def main():
    _configure()
    areas = [_pawnshop(), _reception(), _ward(), _lounge(), _factory_approach(), _factory_loading(),
             _factory_relay(), _factory_safety(), _factory_work(), _factory_cleaning(), _factory_office()]
    areas.extend((roof.build_roof(kit, GROUND), roof.build_ward_bay(kit, GROUND)))
    targets = set(GLYPHS.values()) | set(kit.PORTALS)
    for area in areas:
        for binding, (area_id, x, y) in POINTS.items():
            if area_id == area.id:
                area.stand(x, GLYPHS[binding], row=y)
        start = next((x, y) for y in range(area.h) for x in range(area.w) if area.grid.at(x, y) == "P")
        goals = [(area.grid.at(x, y), (x, y)) for y in range(area.h)
                 for x in range(area.w) if area.grid.at(x, y) in targets]
        issues = area.check() + kit.reachable(area, start, goals)
        if issues:
            raise SystemExit("\n".join(issues))
    kit.write_npc_files()
    kit.write_design(areas)
    for area in areas:
        area.grid.write(area.id, (kit.LEVEL_DIR, f"ch4_{area.id}_map.json"), kit._map_extra(area))
        options = {"safe_resume_level": '"res://data/levels/ch4_factory_safety.tres"'} if area.id in ("factory_cleaning", "factory_safety") else {}
        if area.id == "pawnshop":
            options["chapter_card_flag"] = '&"ch4_pawnshop_homecoming_seen"'   # 跟老K說完就是章末，人留在店裡（ST-85）
        kit.write_level(area, show_card=area.id == "pawnshop", scenery_reacts="true", **options)


if __name__ == "__main__":
    main()
