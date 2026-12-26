"""Chapter Five: the rainy alley that drops in three stretches to the basement door (NE-559).

The man in gray keeps carrying Rin back to the mouth of the stretch she is in.  Every stretch has two
layers and places he cannot fit through; where he can walk is read from this map (HaulEncounter), so a
hole two rows high or a wall stops him without being written down anywhere else.
"""

COAT_KNOWN = "ch5_bian_coat_identified"
COAT = "bian_coat"
TOP, MIDDLE, BOTTOM = 18, 24, 36          # ground row of each stretch
STEPS = ((52, TOP, 6), (124, 28, 4), (142, 32, 4))   # first column, row it leaves, how many steps
WIDTH, HEIGHT = 172, 42
COAT_POINT = ("basement_stair", 160, BOTTOM - 1)
DOOR_X = 165
TO_ARCHIVE = "⇘"
TO_STAIR = "⇖"
TO_ALLEY = "⤊"
COAT_GLYPH = "♧"
CRATE = "‼"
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
    kit.RES[CRATE] = "res://data/props/suspended_crate_quiet.tres"
    kit.RES[COAT_GLYPH] = f"res://data/npcs/ch5_{COAT}.tres"
    kit.THEMES.update({
        "basement_stair": ("concrete", ["shutter_block", "brick_block"], "brick", 0.0, "sky_storm_steel",
                           ["basement_door", "ch2_medic_transport", "rain_chase_alley", "harbor_street", "sluice_hall", "back_alley"]),
        "basement_archive": ("concrete", ["facility_wall"], "facility_panel", 0.0, "sky_storm_steel",
                             ["basement_door", "basement", "factory_office", "pawnshop_front"]),
    })


def _lights(alley):
    """還亮著的燈：門口、灶腳、樓梯口。地上的路要看得見，兩盞之間照樣是暗的。"""
    alley.fixed_lamps({(72, 19): "tube_batten", (65, 19): "tube_batten"}, glow=0.7, energy=0.8, wall_shadow=False)
    alley.fixed_lamps({(58, 13): "tin_shade_bulb", (100, 19): "cage_worklight", (71, 13): "cage_worklight",
                       (85, 19): "cage_worklight", (83, 13): "tin_shade_bulb"}, glow=0.7, energy=0.8, wall_shadow=False)
    alley.fixed_lamps({(x, y): "bulkhead_wall" for x, y in ((11, 13), (36, 12), (48, 13), (94, 20), (110, 20), (125, 25), (143, 29), (162, 31))},
                      glow=0.7, energy=0.8, wall_shadow=False)


def _masonry(alley):
    """實心的地方是什麼做的：廚房那棟是紅磚，樓上有窗；樓板是水泥；樓梯是磚砌的外面抹水泥，踏面磨舊了。"""
    alley.region(52, 87, 0, 12, "brick_storey")
    alley.region(104, 105, 0, 20, "brick")
    # 隔開室內外的牆：後面的牆也是磚，同一種磚會看起來像一條影子，抹了水泥才看得出是一道牆。
    for x0, x1, y0, y1 in ((50, 51, 0, 14), (86, 87, 13, 19)):
        alley.region(x0, x1, y0, y1, "poured_concrete")
    alley.region(64, 87, 18, 18, "poured_concrete_warm")
    alley.region(96, 105, 18, 18, "poured_concrete_warm")
    alley.region(96, 97, 19, 19, "poured_concrete_warm")   # 樑底下加厚的那一截，和樑是同一塊
    for x0, row, count in STEPS:
        alley.region(x0, x0 + count * 2 - 1, row + 1, row + count - 1, "brick_stairs", stairs=True)


def _alley(kit):
    alley = kit.Area("basement_stair", "地下室後巷", WIDTH, TOP, height=HEIGHT)
    for x0, row, count in STEPS:
        for step in range(count):   # 一階兩欄寬、低一格
            alley.clear(x0 + step * 2, WIDTH - 2, row, row + step)
    alley.clear(114, WIDTH - 2, MIDDLE, 27)
    alley.slope(106, 113, MIDDLE, 28, "堆貨房推貨下去的坡道，推車停在坡頂")
    alley.stand(4, TO_ALLEY)
    alley.stand(9, "P")
    alley.stand(COAT_POINT[1], COAT_GLYPH, COAT_POINT[2])
    alley.stand(DOOR_X, TO_ARCHIVE, BOTTOM - 1)
    # 第一段「曬衣巷」：抽油煙機箱底下得用鑽的，搬出來丟在巷子裡的倉櫃得用翻的；上面是雨棚、逃生梯和一排濕床單。
    alley.bulk(20, 21, 13, 15, "exhaust_box", "餐廳的抽油煙機箱，鎖在牆上，擋住半條巷子")
    alley.bulk(36, 37, 15, 17, "locker", "淹過水的倉櫃，搬出來丟在後門旁邊")
    alley.platform(15, 18, 15, "dumpster", "餐廳後巷倒廚餘")
    alley.platform(18, 19, 13, "ac_bracket", "隔壁樓的冷氣")
    alley.platform(22, 26, 13, "balcony", "二樓住家曬床單的地方")
    alley.platform(29, 31, 12, "escape", "二樓窗戶逃生用，平台跟窗台一樣高")
    alley.platform(33, 35, 13, "door_canopy", "底下那扇後門的雨棚，寬度跟門對齊")
    alley.platform(38, 39, 13, "ac_bracket", "樓上的冷氣")
    alley.platform(41, 47, 10, "tarp", "捲門前卸貨遮雨", posts=(44, 47))   # 柱子站在捲門和後門之間，不擋門
    alley.block(50, 51, 0, 14)   # 盡頭是別人家的外牆，從地到頂，底下一扇卡住的捲門；牆後面就是室內
    # 第二段「後門連後門」：兩層樓，中間一道牆；樓下鑽送菜口，樓上的鐵門從另一邊閂著。出去是天井和堆貨的矮房。
    for span in ((54, 57, 18), (60, 63, 18)):
        alley.platform(*span, "wood_floor", "斷成兩截的樓上走道，中間塌了")
    alley.block(52, 87, 0, 12)   # 屋頂以上填實：裡面才是室內的牆
    alley.block(64, 87, 18, 18)
    alley.bulk(77, 79, 21, 21, "range_hood", "廚房爐台上的抽油煙罩，從樓板吊下來")
    alley.prop("back_alley__wok_range", 77, y=MIDDLE - 1, flip=True)
    # 兩段交界的防火門：卡住了，門前堆著東西，進不去也不亮燈。
    for door, pile in ((67, "basement_door__junk_pile"), (100, "rain_chase_alley__pallet_pile")):
        alley.prop("back_alley__fire_door", door, y=MIDDLE - 1)
        alley.prop(pile, door - 1, y=MIDDLE - 1)
    _lights(alley)
    _masonry(alley)
    for hatch in ((74, 76), (81, 84)):
        alley.clear(*hatch, 18, 18)
        alley.platform(*hatch, 18, "floor_grate", "樓下油煙往上排的開口")
    # 天井兩側各一道兩格厚的外牆，門洞四格高：樓下、樓上的門和堆貨房的門都開在牆裡。
    alley.block(86, 87, 0, 13)
    alley.block(86, 87, 19, 19)
    alley.block(96, 97, 19, 19)
    alley.platform(72, 73, 21, "freezer", "餐廳廚房")
    alley.platform(80, 81, 21, "rice_sacks", "廚房的存貨")
    alley.platform(89, 90, 21, "ac_two", "廚房的冷氣排到中庭")
    alley.platform(90, 93, 18, "balcony", "二樓後陽台，貨從這裡吊上樓")
    alley.block(96, 105, 18, 18)
    alley.block(104, 105, 0, 20)
    alley.clear(102, 103, 18, 18)
    alley.platform(102, 103, 18, "roof_hatch", "上屋頂修漏水")
    # 第三段「往下」：積水的長樓梯，兩個平台；牆上的管架是另一條路，第一個平台盡頭塌了，只剩一個洞。
    alley.platform(107, 109, 21, "switch_box", "整條巷子的電")
    alley.platform(112, 119, 23, "pipe_rack", "地下室的水管，上面的鋼格板給修管的人走")
    alley.bulk(122, 123, 23, 25, "valve_box", "水管架盡頭的閥箱，管子從這裡轉下去")
    alley.platform(126, 132, 27, "pipe_rack", "同一條水管，中間那段塌了")
    alley.platform(135, 141, 28, "bike_shed", "樓梯平台上停腳踏車")
    alley.platform(145, 150, 31, "retaining_wall", "撐住樓梯旁邊的土")
    alley.platform(153, 158, 31, "balcony", "地下室那棟樓的後陽台")
    alley.stands.append(dict(x0=91, x1=93, y=13, kind="hoist_beam", why="把貨吊上二樓的鐵樑，不能踩"))
    alley.stand(92, CRATE, MIDDLE - 1)   # 橘色扣環的貨箱掛在陽台的吊貨鐵樑上：可以射斷
    # 一棟一棟排好的樓：門在他出來的地方、窗在陽台上面、捲門在大棚底下；平台後面的牆沒有門窗。模組見 street_* 立面。
    alley.buildings = [
        (0, "street_market", "858", ["202", "020"], "012"),
        (12, "street_slate", "0331", ["2201", "0222"], "0101", 2),
        (28, "street_brick", "303", ["020", "102"], "010"),
        (40, "street_slate", "203", ["222", "012"], "010", 2),
        (88, "street_brick", "31", ["01", "02"], "01", 2),
        (96, "street_wall", "01", [], "00"),
        (104, "street_flat", "54535", ["45045", "05430"], "01010"),
        (124, "street_brick", "33333", ["20220", "02012"], "01010", 2),
        (144, "street_slate", "3313333", ["2201222", "0220120"], "0101010", 2),
    ]
    alley.facade_ambient = (0.7, 0.82, 1.0, 0.7)   # 很暗的夜巷：門、窗、陽台的輪廓要認得出來
    alley.zone(0, "alley_calm")
    alley.zone(112, "alley_fog", 10)
    alley.prop("back_alley__low_crate", COAT_POINT[1] - 1, y=BOTTOM - 1)
    # 身片攤在箱面上，右邊的袖口垂在箱子前面。
    alley.prop("basement_door__grey_coat_on_steps", COAT_POINT[1] - 1, y=BOTTOM - 2, dx=0.8, dy=-6.75, support="prop",
               support_id="back_alley__low_crate", support_x=COAT_POINT[1] - 1, support_dy=3)
    alley.features = {
        "landmark": "最底下地下室門口的籠燈。",
        "loop": "沿原路往上回到後巷。",
        "vertical": "三段後巷一段比一段低，每段都有上下兩條路，中間隨時可以換。",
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
