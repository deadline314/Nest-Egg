#!/usr/bin/env python3
"""Emit the Chapter Six plaza, braced overpass, and relay forecourt."""

from pathlib import Path
import argparse

import build_ch1 as kit
import ch6_control_station as control
import ch6_b10_booth as b10
import ch6_pawnshop_night as home
import ch6_plaza_queue as queue
import ch6_relay_water as water
import ch6_rain_route as rain
import ch6_studio_trial as studio
import ch6_thorn_hints as hints
import ch6_ward_night as ward
from npc_prompt_translations import TRANSLATIONS
from portal_translations import LOCKS, PROMPTS


PREFIX = "ch6"
CHAPTER = "ch6_unmooring"
GROUND = 20
WITNESS = "ch6_su_approach_confirmed"
REQUEST = "ch5_ledger_broadcast_requested"
LOCK_TEXT = "先用廣場的喇叭問蘇怎麼走。"
# H19 屋頂（NE-567）：留線時控制室決定完就能上，轉接時要等雨巷的安全尾聲（tools/story/ch6_roof_story.py 推得）；檢修梯打完才從屋頂這一側打開。
ROOF_GATE = "ch6_roof_ready"
ROOF_LOCK = "控制室那通來電的事還沒處理完。"
ROOF_LADDER = "ch6_roof_ladder_open"
ROOF_LATCH = {"spawn_requires_flag": "ch6_roof_end", "spawn_unless_flag": "ch6_roof_resolved"}
LADDER_LOCK = "檢修梯從屋頂那一側鎖著。"
STAIR_LOCK = "先讓棘停下來。"
ROOF_FIGHT = "ch6_roof_fight"   # 棘開打後樓梯間的門與檢修梯都上鎖，打完才開（NE-560）
BOARD_COL = 51         # 廣場大螢幕（廣播牌）的左緣
PORTALS = (
    ("ⅰ", "plaza_phone", "ch5_phone_alley", "phone_plaza", "hidden", "", "",
     ("回電話亭巷", "Go back to Phone Booth Alley", "電話ボックス横丁に戻る")),
    ("ⅱ", "plaza_overpass", "ch6_broadcast_overpass", "overpass_plaza", "hidden", WITNESS, LOCK_TEXT,
     ("上廣播站高架", "Go up to the broadcast station overpass", "放送局の高架通路に上がる")),
    ("ⅲ", "overpass_plaza", "ch6_harbor_plaza", "plaza_overpass", "hidden", "", "",
     ("回港區廣場", "Go back to Harbor Plaza", "港の広場に戻る")),
    ("ⅳ", "overpass_relay", "ch6_broadcast_outside", "relay_overpass", "door", "", "",
     ("進廣播站前庭", "Enter the broadcast station yard", "放送局の前庭に入る")),
    ("ⅴ", "relay_overpass", "ch6_broadcast_overpass", "overpass_relay", "door", "", "",
     ("回高架維修道", "Go back to the overpass", "高架通路に戻る")),
    ("⇑", "relay_roof", "ch6_broadcast_roof", "roof_relay", "door", ROOF_GATE, ROOF_LOCK,
     ("上屋頂", "Go up to the roof", "屋上に上がる")),
    ("⇓", "roof_relay", "ch6_broadcast_outside", "relay_roof", "hidden", "", STAIR_LOCK,
     ("下樓回前庭", "Go back down to the yard", "下りて前庭に戻る")),
    ("⤉", "roof_ladder", "ch6_broadcast_outside", "relay_ladder", "hidden", ROOF_LADDER, LADDER_LOCK,
     ("爬檢修梯下去", "Climb down the service ladder", "点検はしごで下りる")),
    ("⤈", "relay_ladder", "ch6_broadcast_roof", "roof_ladder", "ladder", ROOF_LADDER, LADDER_LOCK,
     ("爬檢修梯上屋頂", "Climb the service ladder to the roof", "点検はしごで屋上に上がる")),
    *water.PORTALS,
    *rain.PORTALS,
    *home.PORTALS,
)
OBJECTS = (
    ("Ⓢ", "plaza_intercom", "廣場廣播喇叭", "harbor_plaza", 30, 19,
     ("聯絡廣播站", "Call the broadcast station", "放送局に連絡する")),
    ("ⓚ", "plaza_board", "廣場廣播牌", "harbor_plaza", 54, 19,
     ("看廣播牌", "Look at the broadcast board", "放送の掲示板を見る")),
    ("ⓙ", "plaza_sheet", "牆上的公共稿", "harbor_plaza", 48, 19,
     ("看公共稿", "Read the public script", "公開原稿を読む")),
    ("ⓐ", "relay_signal", "高架線況表", "broadcast_overpass", 34, 15,
     ("看中繼站的線路", "Look at the relay lines", "中継の回線を見る")),
    ("ⓖ", "yard_gauge", "前庭水位尺", "broadcast_outside", 24, 19,
     ("看前庭的水位", "Look at the yard's water gauge", "前庭の水位計を見る")),
    ("⏏", "roof_latch", "檢修梯的門閂", "broadcast_roof", 60, 19,
     ("打開檢修梯", "Open the service ladder", "点検はしごを開ける")),
    *water.OBJECTS,
    *studio.OBJECTS,
    *control.OBJECTS,
    *rain.OBJECTS,
    *home.OBJECTS,
    *b10.OBJECTS,
    *ward.OBJECTS,
    *hints.OBJECTS,
)
POINTS = {name: (room, x, row) for _, name, _, room, x, row, _ in OBJECTS}
THEMES = {
    "rain_chase_alley": rain.THEME,
    "pawnshop": home.SHOP_THEME,
    "pawnshop_bath": home.BATH_THEME,
    ward.ROOM: ward.THEME,
    # 阿梨家門廊（NE-462）：原本沒有室內牆、畫成引擎預設的紫灰面板。紅磚在這裡會比人還搶眼，
    # 用壓低明度與彩度的磚（basement_brick），暖色的門廊燈在上面才看得出來。
    "ali_homefront": (rain.THEME[0], rain.THEME[1], "basement_brick", *rain.THEME[3:-1],
                      [*rain.THEME[-1], "anchor_phone_booth", "harbor_street"]),
    # 錄音室（NE-462）：原本是病房的櫃板牆；廣播站的錄音室用木板牆（隔音棉另有道具）。擺設對牆的對比量過，都在門檻以上。
    "recording_booth": (water.THEME[0], water.THEME[1], "wood_panel", *water.THEME[3:-1], [*water.THEME[-1], "control_room"]),
    "harbor_plaza": ("asphalt", ["shopfront", "shutter_block"], None, 0.14, "sky_storm_steel",
                    ["harbor_plaza", "anchor_phone_booth", "mezzanine"]),
    # 高架維修道（NE-462）：有頂的那一段是橋面底下，牆是橋墩的混凝土（調暗，不搶平台與人）；原本是病房的櫃板（主題預設）。
    "broadcast_overpass": ("steel_plate", ["facility_wall", "shutter_block"], "pier_concrete", 0.0, "sky_storm_steel",
                           ["harbor_plaza", "sluice_hall", "broadcast_outside"]),
    # 廣播站前庭（NE-462）：雨棚下是廣播站本身的外牆，用調暗的鋼板外包；原本是病房的櫃板（主題預設）。
    # 廣播站屋頂 H19（BG-136）：屋頂地面與第一章屋頂同一種；四周沒有更高的樓，只有暴雨的天空。
    "broadcast_roof": ("rooftop", ["facility_wall"], None, 0.0, "sky_storm_steel",
                       ["broadcast_roof", "rooftop", "broadcast_outside"]),
    "broadcast_outside": ("concrete", ["facility_wall"], "clad_steel", 0.10, "sky_storm_steel",
                          ["broadcast_outside", "harbor_plaza", "sluice_hall", "abandoned_factory", "anchor_phone_booth"]),
}


def configure():
    """登記第六章的出入口、物件與人物；回傳廣場隊伍的站位。"""
    kit.PREFIX = PREFIX
    kit.CHAPTER = CHAPTER
    kit.STORY = {"pawnshop": {"intro": home.ARRIVE},                    # 第一次進門：記下回到當舖（NE-570）
                 "broadcast_roof": {"intro": "ch6_t_roof_arrive"}}      # 第一次上屋頂的動畫（ST-99）
    kit.CURVE = {}
    kit.NPCS = {}
    kit.RES = {}
    kit.PORTALS = {}
    kit.THEMES = THEMES
    LOCKS[LOCK_TEXT] = ("Ask Wake for directions over the plaza speaker first.",
                       "先に、広場のスピーカーで蘇に行き方を聞く。")
    LOCKS[water.LOCK_TEXT] = water.LOCK_COPY
    LOCKS.update(rain.LOCKS)
    LOCKS[ROOF_LOCK] = ("You haven't dealt with the call to the control room yet.", "制御室にかかってきた電話の件が、まだ終わっていない。")
    LOCKS[STAIR_LOCK] = ("Stop Thorn first.", "先に、棘を止める。")
    LOCKS[LADDER_LOCK] = ("The service ladder is locked from the roof side.", "点検はしごは屋上の側から鍵がかかっている。")
    for glyph, name, target, mate, style, gate, locked, (zh, en, ja) in PORTALS:
        PROMPTS[zh] = (en, ja)
        kit.PORTALS[glyph] = dict(id=name, to=f"res://data/levels/{target}.tres", target=mate,
                                  mode=0, style=style, w=30, h=63, prompt=f"{{interact}} {zh}",
                                  requires=gate, locked=locked)
    b10.register(kit, PROMPTS)
    ward.register(kit, PROMPTS)
    # 檢修梯：屋頂那一端只留互動範圍，畫面是收起上鎖的梯子擺設（⤉）；前庭那一端沿廣播站外牆爬上去（⤈）。
    for glyph in ("⤉", "⤈"):
        kit.PORTALS[glyph].update(w=20, h=40 if glyph == "⤉" else 152)
    for glyph in ("⇓", "⤉"):
        kit.PORTALS[glyph]["shut"] = ROOF_FIGHT
    kit.PORTALS["⤉"]["hidden_until_open"] = True   # 屋頂這一端鎖著時讓給門閂
    kit.RES["⍋"] = "res://data/enemies/thorn.tres"
    for glyph, name, label, _, _, _, (zh, en, ja) in OBJECTS:
        key = f"{PREFIX}_{name}"
        TRANSLATIONS[zh] = (en, ja)
        kit.NPCS[key] = dict(name=label, speaker="label", facing=1, rig="", loop="", kind=1,
                              prompt=f"{{interact}} {zh}", talks=[(f"ch6_dispatch_{name}", 0)])
        if name in studio.PEOPLE:
            kit.NPCS[key].update(speaker="su", rig="su", kind=0, **studio.PEOPLE[name])
        if name == rain.DOOR:
            kit.NPCS[key].update(start_locked_locally=True, spawn_requires_flag=rain.KNOWN, spawn_unless_flag=rain.ARRIVED)
        if name == "roof_latch":
            kit.NPCS[key].update(ROOF_LATCH)   # 打完才出現，存好就收掉
        kit.NPCS[key].update(home.STATES.get(name, {}))
        kit.NPCS[key].update(b10.STATES.get(name, {}))
        kit.NPCS[key].update(ward.STATES.get(name, {}))
        kit.NPCS[key].update(hints.STATES.get(name, {}))
        kit.RES[glyph] = f"res://data/npcs/{key}.tres"
    # 點歌單還在凜身上（NE-614）：屋頂的事過了以後，蘇問一次。
    kit.NPCS["ch6_su_hat"]["talks"] += [("ch6_t_request_remind", 0, 0, {"requires_held_item": "ch6_song_request", "once": True})]
    return queue.register(kit, PREFIX)


# 廣播塔與塔上的雙白燈，從廣場的天際線就看得見（劇本 6.12；BG-138），由 art_src/environment/broadcast_tower 的腳本拼成。
STATION_TOWER = "res://art/environment/backdrop/broadcast_tower.png"
# 高架上望見的廣場與復原隊伍（NE-568），由 art_src/environment/overpass_plaza_view 的腳本從關卡裡的隊伍做成。
PLAZA_VIEW = "res://art/environment/backdrop/plaza_queue_far.png"


def plaza(people):
    room = kit.Area("harbor_plaza", "港區廣場（廣播前）", 68, GROUND)
    room.landmarks = [(STATION_TOWER, 318, 292, 0.12, 5, 208, True)]
    room.trigger(b10.NOTICE_COL, "ch6_dispatch_b10_delivery")   # 送達確認（6.12）：條件還沒到就不播，下次進廣場再看
    room.stand(4, "ⅰ")
    room.stand(8, "P")
    room.stand(11, "⌂")   # 回當舖（BG-137）：樓梯旁，和下樓回電話亭巷同一側
    room.stand(62, "ⅱ")
    room.prop("mezzanine__grating_stairs", 2, dx=11.2, y=GROUND - 1, support="ground", flip=True)
    room.platform(0, 2, 15)                          # 樓梯頂端的鋼平台（BG-124）
    room.region(0, 2, 15, 15, "steel_plate")
    # 復原隊伍（NE-568）：和 CH6-1 過場同一側、同一批人。從樓梯走過來先看到「復原申請排隊 →」的牌子，
    # 再是申請亭、往右排的五個人，隊尾之後是路燈和喇叭桿；圍欄在人的後面。
    room.prop("harbor_plaza__queue_barriers", 15, dx=5)   # 柱腳落在人與人之間
    room.prop("harbor_plaza__apply_kiosk", 17)
    for glyph, col in people:
        room.stand(col, glyph)
    room.prop("anchor_phone_booth__flicker_lamp_post", 26, dx=9.5)  # 排隊的人站在路燈底下（BG-124：矮牆後的樓退遠了，排隊那一段要有自己的光）
    room.prop("harbor_plaza__loudspeaker_pole", queue.POLE_COL, dx=-3.45)
    room.prop("harbor_plaza__hot_drink_kiosk", 36)
    room.prop("harbor_plaza__plaza_benches", 42)
    # 廣播牌（NE-568）：沿用廣場大螢幕，面板先熄著，播出去的頁才亮（data/environment/prop_reactions.json）；旁邊的公告欄釘公共稿。
    room.prop("harbor_plaza__notice_board_plaza", 47, dx=4)
    # 三張同大小、同位置疊著：稿紙底下的透明邊會被當成離地的距離，要扣回來才對得上底板。
    for name, blank, react in (("notice_sheet", 0.0, None), ("notice_page_1", 12.16, "ch6_board_page_1"), ("notice_pages_2_3", 1.04, "ch6_board_pages_2_3")):
        room.prop(f"harbor_plaza__{name}", 47, dx=8.5, dy=round(-23.5 - blank, 2), ground=True, support="prop",
                  support_id="harbor_plaza__notice_board_plaza", support_x=47, support_dy=34.5, **({"react": react} if react else {}))
    room.prop("harbor_plaza__plaza_screen", BOARD_COL)
    for name, dx, react in (("screen_panes", 14.2, None), ("screen_page_1", 14.2, "ch6_board_page_1"),
                            ("screen_pages_2_3", 43.2, "ch6_board_pages_2_3")):
        room.prop(f"harbor_plaza__{name}", BOARD_COL, dx=dx, dy=-20.7, ground=True, support="prop",
                  support_id="harbor_plaza__plaza_screen", support_x=BOARD_COL, support_dy=63.3, **({"react": react} if react else {}))
    room.prop("harbor_plaza__freight_lift", 62, dx=-12.55, react="ch6_approach_lift")
    # 雨夜（SCRIPT_CH06 5、34 行，BG-123）：沒有區段時是預設的亮紫天空。和樓下電話亭巷同一場雨、同一套夜光；
    # 廣播站那套暴雨光（broadcast_storm）壓得太暗，牆和排隊的人都看不見。
    room.zone(0, "alley_calm")
    # 樓梯、長椅與貨梯前各一盞路燈（BG-124）：原本只有排隊那段有燈，這三處都融進黑裡。
    room.fixed_lamps({(6, 12): "street_head", (43, 12): "street_head", (60, 12): "street_head"}, glow=0.4, energy=0.8)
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
    room.map_extra = {**getattr(room, "map_extra", {}), "street_acts": ["res://data/street_acts/ch6_friday_song.json"]}   # 禮拜五的歌（NE-614）
    room.features = {"landmark": "廣場喇叭與貨梯", "loop": "貨梯上高架，出口仍可返回電話亭。"}
    return room


def roof():
    """H19 廣播站屋頂（BG-136，劇本 6.06）：場地與守在中段的棘（NE-560）；入口、結算與檢修梯開關在 tools/story/ch6_roof_story.py（NE-567）。"""
    room = kit.Area("broadcast_roof", "廣播站屋頂", 86, GROUND)
    # 廣播站是這一帶最高的樓：四周只有到腰的女兒牆和暴雨的天空（背景圖也是這樣）。
    room.buildings = [(0, "street_parapet", "0" * 22, [], "0" * 22)]
    # 門外：樓梯間、安全重試點與避雨棚都在門這一側；從這裡看得到前面兩段屋脊和低處的天線座。
    room.prop("broadcast_roof__stairwell_hut", 1)
    room.stand(3, "⇓")
    room.stand(6, "C")
    room.stand(8, "P")
    room.prop("broadcast_roof__storm_shelter", 8)
    # 兩段屋脊掩體（及腰，跳得過）與中間低處的天線座。
    # 屋脊是灌漿的混凝土（模板縫、繫筋孔與鏽水痕、排水孔、線槽），一端有矮一階的踏面；朝帆布棚那一面帶暖光。
    room.block(15, 15, 19, 19)
    room.block(16, 19, 18, 19)
    room.region(15, 19, 18, 19, "poured_concrete")
    room.region(15, 16, 18, 19, "poured_concrete_warm")
    room.prop("broadcast_roof__puddle_warm", 12)      # 屋脊根部、帆布棚燈下的積水
    # 屋頂的探照燈柱（前庭同款的燈桿，照得遠一點的冷光）：門外一支、戰區右端一支，照出屋脊的側面與地面輪廓。
    room.prop("broadcast_roof__flood_mast", 13)
    room.prop("broadcast_roof__flood_mast", 57)
    room.block(22, 26, 19, 19)
    room.region(22, 26, 19, 19, "steel_plate")       # 天線座是鋼板墊座
    room.prop("broadcast_roof__guy_mast", 23, y=18, support="ground")
    room.prop("broadcast_roof__magnet_coil", 28)          # 天線節點：磁吸引雷（NE-560）
    # 中段檢修通道：棘守在維修台（發電機組）旁；低處是乾踏板，上面一條側道。
    room.platform(31, 34, 18)
    room.platform(40, 43, 18)
    room.region(31, 34, 18, 18, "dry_board")         # 墊高的木踏板：不導電，和鋼側道、積水看起來就不同（NE-560）
    room.region(40, 43, 18, 18, "dry_board")
    room.prop("broadcast_roof__puddle_red", 35, y=GROUND - 1, support="ground")       # 乾踏板之間的低處積水，映著天線的紅燈
    room.platform(31, 46, 15)
    room.prop("broadcast_roof__generator_unit", 36, y=GROUND - 1, support="ground")
    room.stand(37, "⍋")   # 守衛長棘
    room.prop("broadcast_roof__exhaust_vent", 44, y=GROUND - 1, support="ground")
    room.block(48, 52, 18, 19)
    room.block(53, 53, 19, 19)
    room.region(48, 53, 18, 19, "poured_concrete")
    room.prop("broadcast_roof__roof_dish", 48, y=17, support="ground")
    # 戰後從內側打開的檢修梯，下到廣播站前庭（NE-567）。
    room.stand(59, "⤉")
    # 檢修梯從女兒牆外側爬上來，屋頂這邊只看得到冒出牆頭的梯頂（原本整截梯子立在屋頂中間，上下都沒接到東西）；燈由琥珀轉白＝打開了（prop_reactions.json）
    room.prop("broadcast_roof__ladder_head", 59, y=18, dx=4.8, dy=-8, support="roof", react="ch6_roof_ladder")
    # 角落的玻璃隔間：護欄、底座上的錨椅、後方關著的照護出口（另一座樓梯間）。
    room.prop("broadcast_roof__roof_railing", 61)
    room.block(66, 71, 19, 19)
    room.region(66, 71, 19, 19, "steel_plate")       # 錨椅的底座
    room.prop("broadcast_roof__puddle_door", 77)      # 照護出口門前的積水
    room.prop("broadcast_roof__glass_dome_chair", 68, y=18, support="ground")
    room.slope(72, 73, 19, 20, '從錨椅的台子走到照護出口：坐久了的人要有扶手、一階一階下來（NE-567）', kind='steel_stair')
    room.prop("broadcast_roof__care_door", 73, flip=True)   # 平常關著、沒有燈（BG-165）；看護出來時換成亮著的門（NE-567）
    # 安全站點：斷開復原連線（NE-560），不在戰區裡；和前面那段一模一樣的護欄與雨衣拿掉（BG-140）。
    room.prop("broadcast_roof__sparking_box", 83)
    room.zone(0, "alley_calm")
    room.map_extra = getattr(room, "map_extra", {})
    # 給 NE-560／NE-567 的掛點（欄、列）：戰區、棘、天線節點、母親、照護出口、斷線站點。
    room.map_extra["roof_anchors"] = {
        "retry": [6, GROUND - 1], "arena": [12, 58], "ji_post": [37, GROUND - 1],
        "antenna_node": [29, GROUND - 1],
        "mother_chair": [69, 18], "care_exit": [75, GROUND - 1], "disconnect_station": [83, GROUND - 1],
    }
    room.features = {"landmark": "角落玻璃罩下的錨椅與拉線桅桿", "loop": "屋頂門下樓回前庭；戰後檢修梯直通前庭。",
                     "vertical": "地面掩體、乾踏板與上方側道三層。"}
    return room


def overpass():
    room = kit.Area("broadcast_overpass", "廣播站高架維修道", 67, GROUND)
    room.zone(0, "alley_calm")   # 和前庭、廣場同一場雨夜（BG-140）；原本沒有光影，整區亮成白天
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
    room.prop("harbor_plaza__lift_control_box", 34, y=15, dx=3.7, support="ground")   # 立在走道上，手按得到（BG-124：原本飄在欄杆上面）
    # The maintenance floor runs underneath the optional upper route.
    # 電纜捲從第 15 欄挪到第 36 欄、維修道那盞壁燈旁（NE-462）：原本塞在第 18 列那段低平台正下方（上緣只差 2 像素），
    # 整個在陰影裡看不見（擺設對牆 0.40）。
    for ident, x in (("cable_reel", 36), ("sandbag_barrier", 52)):
        room.prop(f"broadcast_outside__{ident}", x, y=GROUND - 1, support="ground")
    # NE-462：燈具與燈色寫明、發光壓低（原本燈色輪到青與洋紅，燈具一片全白）。
    room.fixed_lamps({(31, 14): "bulkhead_wall", (38, 18): "bulkhead_wall"}, glow=0.45, color="#e9e1d2")
    room.fixed_lamps({(57, 13): "street_head"}, glow=0.4, color="#ffc27a")
    # 混合版（BG-124）：這是高架上的維修道，橋面旁不會有站在橋面上的街屋；露天那段改成橋下遠處的店面與鐵捲門街屋，
    # 露出上面三層，上面照舊是暴雨的天空。橋面底下那段是橋墩的混凝土牆，看不到樓。往前庭的門開在廣播站自己的設施外牆上（不動）。
    # 第 8～15 欄是兩棟街屋之間的空隙，望下去是遠處的廣場：復原隊伍還在排（NE-568）。
    room.landmarks = [(PLAZA_VIEW, 247, 207, 0.12, 5, 510)]
    room.buildings = [(0, "across_shopfront", "00", ["01", "20", "02"], "00"),
                      (8, "street_parapet", "00", [], "00"),
                      (16, "across_shopfront", "00000000", ["01020100", "20102010"], "00000000"),
                      (48, "station_wall", "03102", ["01302"], "00100")]
    # 地面剖面（NE-462）：鋼板地面上緣和本體一樣亮，路燈下的地面邊緣對比 0.75（門檻 1.00）；和第一章屋頂一樣畫鋼構的剖面。
    room.map_extra = getattr(room, 'map_extra', {})
    room.map_extra["street_acts"] = ["res://data/street_acts/ch6_hot_door.json"]   # 漏電的鐵門（ST-90）
    room.map_extra["ground_section"] = {"style": "steel", "start": 14, "min_level": 0.16, "fade_depth": 260, "under_deck": 1.0, "fade": 0.6, "piles": [56, 104], "pipes": 0.5, "lip_shadow": 0.7}
    room.features = {"landmark": "鋼桁架與線況表", "loop": "平台和橋下維修道互通。", "vertical": "上層可看線況，下層可直接前往前庭。"}
    return room


def relay():
    room = kit.Area("broadcast_outside", "廣播站前庭", 56, GROUND)
    room.trigger(2, "ch6_dispatch_names_film")   # 名字傳出去（ST-99）：從屋頂下來，兩個出口都在這一欄右邊，一進門就播；條件還沒到就不播
    room.stand(4, "ⅴ")
    room.stand(8, "P")
    room.prop("broadcast_outside__antenna_tower", 15)
    room.prop("broadcast_outside__pond_gauge_pole", 24, dx=-3.25, react="ch6_cooling_gauge")
    # 泵房在退水盒後面：台詞說的「泵房第一階」就是那一階（BG-144）。右邊乾台上已經有備援電箱、雨路的門與檢修梯，後面不再塞東西。
    room.prop("broadcast_outside__pump_hut", 30, y=GROUND - 1, support="ground")
    room.prop("broadcast_outside__cable_reel", 44, y=GROUND - 1, support="ground")
    room.prop("broadcast_outside__studio_door", 50, dx=-5, react="ch6_recording_door")
    # 外牆（BG-140）：線燈多半壞了，還亮的只在泵房旁與錄音室門上方；其餘是補釘、鏽水和拆掉機器留下的痕跡，光讓給電話亭、門與公告。
    room.buildings = [(0, "station_wall", "31000023", ["01302041"], "00010000"),
                      (32, "station_wall", "300140", ["200350", "104102"], "010001")]
    room.stand(11, "⇑")   # 上屋頂的維修樓梯門，開在廣播站的外牆上（BG-136）
    room.stand(48, "⤈")   # 屋頂的檢修梯沿廣播站外牆垂下來
    # B10 電話亭（BG-138，劇本 6.12）：站房外牆上門與機櫃門之間沒有東西的牆面（第 18.9～20.4 欄，機櫃門與通風百葉之間）立電話亭，
    # 頭上一盞鵝頸告示燈；和前幾章同一座亭子。門與機櫃門都要完整露出來；這段牆比亭子窄一點，亭子讓開機櫃門、右緣蓋到通風百葉的邊。
    # 公告欄放不進同一段牆，立在上屋頂的樓梯門旁邊（不擋門），遮到一部分通風百葉。
    # 接線、試話、登記以後的檢查點與出入口在 ch6_b10_booth.py（NE-572）。
    room.fixed_lamps({(19, 14): "gooseneck_sign"}, glow=0.3, energy=0.9, radius=0.5, color="#ffe2b8")   # 告示燈：光柱只到亭頂，不蓋住亭裡的話機
    room.prop("harbor_plaza__notice_board_plaza", 12, dx=8)
    room.map_extra["b10_anchors"] = {"booth": [19, 19], "notice_lamp": [19, 14], "notice_board": [12, 19],
                                     "checkpoint": [b10.BOOTH_COL, 19]}
    b10.place(room)
    water.extend_forecourt(room)
    room.features = {"landmark": "水位尺與前庭泵房", "loop": "乾台與前庭地面相通，入口可原路退回高架。"}
    return room


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="validate walkway reachability without writing output")
    options = parser.parse_args()
    people = configure()
    yard = relay()
    booth = water.recording_booth(kit, GROUND)
    studio.extend_canopy(yard)
    rain.extend_yard(yard)
    studio.extend_booth(booth)
    control.extend_booth(booth)
    hints.dress_yard(yard)
    hints.dress_booth(booth)
    areas = [plaza(people), overpass(), yard, booth, rain.rain_alley(kit, GROUND), rain.porch(kit, GROUND), roof(),
             home.pawnshop(kit), home.bathroom(kit), ward.reception(kit, GROUND)]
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
        activity = {"scenery_reacts": "true"}   # 擺設打了有反應（BG-124）
        if room.id == "rain_chase_alley":
            activity["traversal_resource"] = rain.SPEC
        if room.id == "harbor_plaza":
            # 隊伍到喇叭桿這一段鏡頭少往前看：凜面向喇叭時隊尾仍在畫面裡，過場結束回來的第一格就看得到（NE-568）。
            activity["restrained_view_columns"] = "Vector2i(14, 36)"
            activity.update(home.JACKET_TAKEN)
        if room.id == "pawnshop":
            # 陪老K坐過就播結尾和章末畫面，播完留在店裡，剩下的支線照樣能做（ST-86）
            activity.update(chapter_card_flag=f'&"{home.COUNTER_DONE}"', outro_scene='&"ch6_t_ending_shop"')
            activity["lamp_search"] = "res://data/lamp_search/pawnshop.json"   # 燈留在第五章最後掛的地方（NE-586）
        if room.id in home.JACKET_ROOMS:
            activity["jacket_off_flag"] = f'&"{home.JACKET_HUNG}"'
        kit.write_level(room, show_card=room.id == "harbor_plaza", **activity)


if __name__ == "__main__":
    main()
