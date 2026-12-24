"""Chapter Five stair encounter and the lower landing that it protects."""

COAT_KNOWN = "ch5_bian_coat_identified"
COAT = "bian_coat"
COAT_POINT = ("basement_stair", 29, 19)
TO_ARCHIVE = "⇘"
TO_STAIR = "⇖"
COAT_GLYPH = "♧"
ACTIVITY = "res://data/encounters/ch5_stair_avoidance.tres"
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
    kit.RES[COAT_GLYPH] = f"res://data/npcs/ch5_{COAT}.tres"
    kit.THEMES.update({
        "basement_stair": ("concrete", ["facility_wall"], "basement_brick", 0.0, "sky_storm_steel",
                           ["basement_door", "ch2_medic_transport"]),
        "basement_archive": ("concrete", ["facility_wall"], "facility_panel", 0.0, "sky_storm_steel",
                             ["basement_door", "basement", "factory_office", "pawnshop_front"]),
    })


def extend(kit, rooms):
    stair = next(room for room in rooms if room.id == "basement_stair")
    stair.stand(COAT_POINT[1], COAT_GLYPH)
    stair.stand(33, TO_ARCHIVE)
    # 最後一段是樓梯口的平台：台階從它右邊往下，走到地下室的門前。
    for span in ((12, 16, 17), (18, 24, 16), (26, 30, 15), (25, 27, 18)):
        stair.platform(*span)
    for prop in stair.props:
        if prop["id"] in {"basement_door__storage_rack", "basement_door__concrete_steps"}:
            prop.pop("ground", None)
            prop["y"] = stair.ground - 1
        if prop["id"] == "basement_door__storage_rack":
            prop["x"] = 6   # 門邊伸手拿得到的地方；維修架底下放不下一整座架子
        if prop["id"] == "basement_door__concrete_steps":
            prop["x"] = 28
    stair.prop("ch2_medic_transport__stretcher", 9)
    # 攤在台階最上面那一塊，右邊的袖口垂到下一級。
    stair.prop("basement_door__grey_coat_on_steps", 28, y=17, dx=0.8, dy=6.6, support="prop",
               support_id="basement_door__concrete_steps", support_x=28, support_dy=10.6)
    stair.features.update({"loop": "穿過下層或跳上維修架，都能抵達梯口並返回後巷。",
                           "vertical": "維修架越過地面的繩圈和圍堵。"})

    archive = kit.Area("basement_archive", ARCHIVE, 64, 20, indoor=True)
    archive.ceiling(1, 62, 8)
    archive.stand(4, TO_STAIR)
    archive.stand(8, "P")
    archive.prop("basement_door__caged_bulb", 9, y=12, support="wall")
    archive.lamp(9, 8)
    archive.features = {"landmark": "下樓後的籠燈照著原路出口。"}
    return [*rooms, archive]


def options(room_id):
    if room_id != "basement_stair":
        return {}
    return {"avoidance_resource": ACTIVITY, "safe_resume_level": '"res://data/levels/ch5_back_alley.tres"'}
