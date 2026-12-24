"""Chapter Five: the rainy alley that drops in three stretches to the basement door (NE-559).

The man in gray keeps carrying Rin back to the mouth of the stretch she is in.  Every stretch has two
layers and places he cannot fit through; where he can walk is read from this map (HaulEncounter), so a
hole two rows high or a wall stops him without being written down anywhere else.
"""

COAT_KNOWN = "ch5_bian_coat_identified"
COAT = "bian_coat"
TOP, MIDDLE, BOTTOM = 18, 24, 36          # ground row of each stretch
STEPS = ((52, TOP, 6), (106, MIDDLE, 4), (124, 28, 4), (142, 32, 4))   # first column, row it leaves, how many steps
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
                           ["basement_door", "ch2_medic_transport", "rain_chase_alley", "harbor_street", "sluice_hall"]),
        "basement_archive": ("concrete", ["facility_wall"], "facility_panel", 0.0, "sky_storm_steel",
                             ["basement_door", "basement", "factory_office", "pawnshop_front"]),
    })


def _alley(kit):
    alley = kit.Area("basement_stair", "地下室後巷", WIDTH, TOP, height=HEIGHT)
    for x0, row, count in STEPS:
        for step in range(count):   # 一階兩欄寬、低一格
            alley.clear(x0 + step * 2, WIDTH - 2, row, row + step)
    alley.stand(4, TO_ALLEY)
    alley.stand(9, "P")
    alley.stand(COAT_POINT[1], COAT_GLYPH, COAT_POINT[2])
    alley.stand(DOOR_X, TO_ARCHIVE, BOTTOM - 1)
    # 第一段「曬衣巷」：地面被兩道牆切開，牆腳各有一個矮洞；上面是雨棚、逃生梯和一排濕床單。
    alley.block(20, 21, 13, 15)
    alley.block(38, 39, 13, 15)
    for span in ((14, 17, 15), (18, 19, 13), (22, 26, 13), (30, 37, 13), (41, 47, 10)):
        alley.platform(*span)
    alley.block(50, 51, 6, 14)   # 盡頭是別人家的後牆，底下一扇卡住的捲門
    # 第二段「後門連後門」：兩層樓，中間一道牆；樓下鑽送菜口，樓上的鐵門從另一邊閂著。出去是天井和堆貨的矮房。
    for span in ((54, 57, 18), (60, 63, 18)):
        alley.platform(*span)
    alley.block(64, 87, 12, 12)
    alley.block(64, 87, 18, 18)
    alley.block(78, 79, 19, 21)
    for hatch in ((74, 76), (81, 84)):
        alley.clear(*hatch, 18, 18)
        alley.platform(*hatch, 18)
    alley.platform(72, 73, 21)
    alley.platform(80, 81, 21)
    alley.platform(89, 90, 21)
    alley.platform(90, 93, 18)
    alley.block(96, 105, 18, 18)
    alley.block(105, 105, 10, 20)
    alley.clear(102, 103, 18, 18)
    alley.platform(102, 103, 18)
    # 第三段「往下」：積水的長樓梯，兩個平台；牆上的管架是另一條路，第一個平台盡頭塌了，只剩一個洞。
    alley.platform(107, 109, 21)
    alley.platform(112, 119, 23)
    alley.block(122, 123, 23, 25)
    for span in ((126, 132, 27), (135, 141, 28), (145, 150, 31), (153, 158, 29)):
        alley.platform(*span)
    for x, row in ((44, TOP), (92, MIDDLE), (155, BOTTOM)):   # 橘色扣環的貨箱：可以射斷
        alley.stand(x, CRATE, row - 1)
    alley.zone(0, "alley_calm")
    alley.zone(112, "alley_fog", 10)
    alley.prop("basement_door__concrete_steps", COAT_POINT[1] - 1, y=BOTTOM - 1)
    # 攤在台階最上面那一塊，右邊的袖口垂到下一級。
    alley.prop("basement_door__grey_coat_on_steps", COAT_POINT[1] - 1, y=BOTTOM - 3, dx=0.8, dy=6.6, support="prop",
               support_id="basement_door__concrete_steps", support_x=COAT_POINT[1] - 1, support_dy=10.6)
    alley.features = {
        "landmark": "最底下地下室門口的籠燈。",
        "loop": "沿原路往上回到後巷。",
        "vertical": "三段後巷一段比一段低，每段都有上下兩條路，中間隨時可以換。",
    }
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
