"""Chapter Five: the run down to the basement door with the man in gray behind her (NE-559).

One run of about forty-five seconds in seven parts, each with one thing to do: jump along the alley, duck
through the kitchen, knock the racks over in the laundry, climb to the roof, fall with the tin shed,
slide down the wet slope, and get under the last shutter.  Where he can walk is read from this map
(HaulEncounter); the shutters, racks and doors he comes out of are in ch5_haul.json.
"""

COAT_KNOWN = "ch5_bian_coat_identified"
COAT = "bian_coat"
TOP, KITCHEN, ROOF, YARD, DITCH, BOTTOM = 18, 24, 13, 22, 31, 40   # ground row of each part
STAIRS = (62, TOP, 6)                     # first column, row it leaves, how many steps
WIDTH, HEIGHT = 304, 46
COAT_POINT = ("basement_stair", 292, BOTTOM - 1)
DOOR_X = 297
TO_ARCHIVE = "⇘"
TO_STAIR = "⇖"
TO_ALLEY = "⤊"
COAT_GLYPH = "♧"
SHED = "┅"                                 # 會塌的走道，這一章換成鐵皮棚
HAUL = "res://data/encounters/ch5_haul.json"
ARCHIVE = "地下室檔案間"


def configure(kit, npc_prompts, portal_prompts, lock_text):
    kit.PORTALS.update({
        TO_ARCHIVE: dict(id="stair_basement", to="res://data/levels/ch5_basement_archive.tres",
                         target="basement_stair", mode=0, style="door", w=28, h=64,
                         prompt="{interact} 下樓進地下室", requires=COAT_KNOWN,
                         locked="先看灰衣人留下的外套。"),
        TO_STAIR: dict(id="basement_stair", to="res://data/levels/ch5_basement_stair.tres",
                       target="stair_basement", mode=0, style="door", w=28, h=64,
                       prompt="{interact} 上樓回梯口"),
    })
    npc_prompts["翻看外套衣領"] = ("Look under the coat collar", "コートの襟を見る")
    portal_prompts.update({
        "下樓進地下室": ("Go down to the basement", "階段を下りて地下室に入る"),
        "上樓回梯口": ("Go back up the stairs", "階段を上がって戻る"),
    })
    lock_text["先看灰衣人留下的外套。"] = ("Look at the coat the man in gray left behind first.", "先に、灰色のコートの人が置いていったコートを見る。")
    kit.NPCS[f"ch5_{COAT}"] = dict(name="灰外套", speaker="label", rig="", loop="", facing=1, kind=1,
                                    prompt="{interact} 翻看外套衣領", talks=[("ch5_dispatch_bian_coat", 0)])
    kit.RES[SHED] = "res://data/props/tin_shed_roof.tres"
    kit.RES[COAT_GLYPH] = f"res://data/npcs/ch5_{COAT}.tres"
    kit.THEMES.update({
        "basement_stair": ("concrete", ["shutter_block", "brick_block"], "brick", 0.0, "sky_storm_steel",
                           ["basement_door", "ch2_medic_transport", "rain_chase_alley", "harbor_street", "sluice_hall", "back_alley", "rooftop", "laundry"]),
        "basement_archive": ("concrete", ["facility_wall"], "facility_panel", 0.0, "sky_storm_steel",
                             ["basement_door", "basement", "factory_office", "pawnshop_front"]),
    })


def _lights(alley):
    """燈只照碰得到的東西和要去的地方：垃圾子車、竹竿、三扇捲門、曬衣架、屋頂的樓梯口、斜坡中間的溝。"""
    alley.fixed_lamps({(12, 12): "bulkhead_wall", (30, 11): "bulkhead_wall", (54, 11): "bulkhead_wall", (143, 10): "bulkhead_wall",
                       (209, 16): "bulkhead_wall", (238, 25): "bulkhead_wall", (270, 34): "bulkhead_wall", (289, 35): "bulkhead_wall"},
                      glow=0.7, energy=0.8, wall_shadow=False)
    alley.fixed_lamps({(68, 13): "cage_worklight", (81, 19): "tube_batten", (99, 19): "tube_batten",
                       (115, 15): "tin_shade_bulb", (130, 15): "tin_shade_bulb"}, glow=0.7, energy=0.8, wall_shadow=False)


def _masonry(alley):
    """一棟樓從頭到腳是同一種牆：捲門上面那一段和旁邊同一片磚，不會多出一條直的。"""
    alley.region(56, 139, 0, 18, "brick_storey")
    alley.region(147, 187, ROOF, HEIGHT - 1, "dark_brick")
    alley.region(163, 172, ROOF - 3, ROOF - 1, "brick")
    alley.region(284, WIDTH - 1, 0, BOTTOM - 7, "brick_storey")
    x0, row, count = STAIRS
    alley.region(x0, x0 + count * 2 - 1, row + 1, row + count - 1, "brick_stairs", stairs=True)


def _alley(kit):
    right = WIDTH - 2
    alley = kit.Area("basement_stair", "地下室後巷", WIDTH, TOP, height=HEIGHT)
    # 一、窄巷：跳過橫在路上的垃圾子車和掀開的排水溝，路邊立著一捆竹竿。
    alley.pillars = False
    alley.stand(4, TO_ALLEY)
    alley.stand(9, "P")
    alley.bulk(20, 23, 15, 17, "dumpster", "餐廳倒廚餘的子車，被推出來橫在巷子裡")
    alley.platform(25, 29, 13, "balcony", "二樓住家的後陽台，踩著子車上得去")
    alley.clear(43, 46, TOP, TOP + 1)   # 水溝蓋被人拿走的排水溝
    alley.block(56, 139, 0, TOP - 7)   # 盡頭是廚房那棟樓，從地面到門楣六格高的捲門
    # 二、往下的樓梯與地下廚房：樓板壓低，抽風箱從天花板垂下來，只能蹲過去。
    x0, row, count = STAIRS
    for step in range(count):   # 一階兩欄寬、低一格
        alley.clear(x0 + step * 2, right, row, row + step)
    alley.block(74, 104, TOP - 6, TOP)
    alley.bulk(86, 89, 19, 21, "exhaust_box", "廚房的抽風箱，吊筋斷了一邊，垂到腰的高度")
    alley.prop("back_alley__wok_range", 78, y=KITCHEN - 1)
    # 三、蒸氣洗衣間：天花板高，兩排掛滿衣服的架子推得倒。
    alley.block(105, 139, TOP - 6, TOP - 4)
    alley.block(136, 139, 15, 18)
    alley.prop("laundry__washer_bank", 110, y=KITCHEN - 1)
    # 四、兩棟樓中間的天井爬上屋頂，機房擋在中間要再翻一次。
    alley.platform(140, 141, 21, "ac_two", "洗衣間的冷氣排到天井")
    alley.platform(143, 145, 17, "escape", "二樓窗戶逃生用的平台")
    alley.block(147, 187, ROOF, KITCHEN - 1)
    alley.block(163, 172, ROOF - 3, ROOF - 1)
    alley.prop("rooftop__rusty_water_tank", 152, y=ROOF - 1)
    alley.prop("rain_chase_alley__wet_laundry", 176, y=ROOF - 1)
    # 五、鐵皮棚：釘在隔壁樓的牆上，一踩就垮，掉進底下的院子。
    alley.block(188, 213, YARD, KITCHEN - 1)
    alley.put(188, ROOF, SHED)
    # 六、又長又濕的斜坡，中間一條沒蓋的截水溝。
    alley.slope(214, 237, YARD, DITCH, "推貨下到地下室的長坡道，雨水整片往下流")
    alley.clear(238, right, KITCHEN, DITCH - 1)
    alley.clear(238, 240, DITCH, DITCH + 1)
    alley.slope(241, 264, DITCH, BOTTOM, "推貨下到地下室的長坡道，雨水整片往下流")
    alley.clear(265, right, DITCH, BOTTOM - 1)
    # 七、最底：平地盡頭是地下室那棟樓，捲門後面就是鐵門。
    alley.block(284, right, 0, BOTTOM - 7)
    alley.stand(COAT_POINT[1], COAT_GLYPH, COAT_POINT[2])
    alley.stand(DOOR_X, TO_ARCHIVE, BOTTOM - 1)
    _lights(alley)
    _masonry(alley)
    # 牆大片留白，隔好幾格才一扇窗；門畫在他走出來的地方（HaulDoor），這裡不另外畫門。
    alley.buildings = [
        (0, "street_slate", "3333333", ["2202222", "2222212"], "1101111", 2),
        (28, "street_brick", "3333333", ["2212222", "2222022"], "1111101", 2),
        (136, "street_brick", "333", ["212", "222"], "111", 2),
        (188, "street_slate", "3333333", ["2222122", "2222222"], "1111111", 2),
        (216, "street_brick", "333333", ["222222", "221222"], "111111", 2),
        (240, "street_slate", "33333333333", ["22222222222", "22222222122", "22202222222"], "11111111111", 2),
    ]
    alley.facade_ambient = (0.7, 0.82, 1.0, 0.7)   # 很暗的夜巷：門、窗、陽台的輪廓要認得出來
    alley.zone(0, "alley_calm")
    alley.zone(205, "alley_fog", 10)
    alley.prop("back_alley__low_crate", COAT_POINT[1] - 1, y=BOTTOM - 1)
    # 身片攤在箱面上，右邊的袖口垂在箱子前面。
    alley.prop("basement_door__grey_coat_on_steps", COAT_POINT[1] - 1, y=BOTTOM - 2, dx=0.8, dy=-6.75, support="prop",
               support_id="back_alley__low_crate", support_x=COAT_POINT[1] - 1, support_dy=3)
    alley.features = {
        "landmark": "最底下地下室門口的籠燈。",
        "loop": "沿原路往上回到後巷。",
        "vertical": "先往下進廚房，再爬上屋頂，棚子垮了掉回院子，最後滑到最底。",
    }
    alley.map_extra = getattr(alley, "map_extra", {}) | {"foreground_row": BOTTOM}   # 前景欄杆畫在最底下那段的路下面
    return alley


def extend(kit, rooms):
    archive = kit.Area("basement_archive", ARCHIVE, 64, 20, indoor=True)
    archive.ceiling(1, 62, 8)
    archive.stand(4, TO_STAIR)
    archive.stand(8, "P")
    archive.prop("basement_door__caged_bulb", 9, y=12, support="wall")
    archive.lamp(9, 8)
    archive.features = {"landmark": "下樓後的籠燈照著原路出口。"}
    return [*rooms, _alley(kit), archive]


def options(room_id):
    if room_id != "basement_stair":
        return {}
    return {"haul": f'"{HAUL}"', "safe_resume_level": '"res://data/levels/ch5_back_alley.tres"'}
