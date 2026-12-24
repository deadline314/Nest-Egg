"""Install the street and service passages with separate real return portals."""

import ch6_b10_booth as b10
import ch6_ward_night as ward

GROUND = 20
DECLINED = "ch5_ye_offer_declined"
PAID = "ch5_gray_first_wage_paid"
LATCH = "ch5_gray_return_unlatched"
BROADCAST_REQUEST = "ch5_ledger_broadcast_requested"
PLAZA_PORTAL = "Ⅻ"
PLAZA_PROMPT = "上港區廣場"
PLAZA_LOCK = "先去電話亭打給燈。"
ROUTE_LOCKS = {
    "先回當舖，跟葉把話講完。": ("Go back to the pawnshop and finish talking to Ye first.", "先に質屋へ戻って、葉と話を終わらせる。"),
    "付這一期的工錢，或是從港區街道走去電話亭。": ("Pay this shift's wages, or walk to the phone booth by Harbor Street.", "今回の賃金を払うか、港の通りから電話ボックスまで歩く。"),
    "先從灰道小桌那一側打開回口。": ("Open it from the side with the little table on the Gray Road first.", "先に、灰の道の机のある側から帰り口を開ける。"),
}

PORTALS = (
    ("Ⅵ", "archive_gray", "gray_path", "gray_archive", "進灰道", "Enter the Gray Road", "灰の道に入る",
     PAID, "付這一期的工錢，或是從港區街道走去電話亭。"),
    ("Ⅶ", "gray_archive", "basement_archive", "archive_gray", "回當舖地下室", "Go back to the pawnshop basement", "質屋の地下室に戻る", "", ""),
    ("Ⅷ", "street_phone", "phone_alley", "phone_street", "去電話亭巷", "Go to Phone Booth Alley", "電話ボックス横丁へ行く",
     DECLINED, "先回當舖，跟葉把話講完。"),
    ("Ⅸ", "phone_street", "harbor_street", "street_phone", "回港區街道", "Go back to Harbor Street", "港の通りに戻る", "", ""),
    ("Ⅹ", "gray_phone", "phone_alley", "phone_gray", "從灰道走到電話亭", "Take the Gray Road to the phone booth", "灰の道で電話ボックスへ行く",
     LATCH, "先從灰道小桌那一側打開回口。"),
    ("Ⅺ", "phone_gray", "gray_path", "gray_phone", "從灰道回小桌", "Take the Gray Road back to the table", "灰の道の机のところに戻る",
     LATCH, "先從灰道小桌那一側打開回口。"),
)
OBJECTS = {
    "paymaster_phone": ("☎", "phone_alley", 29, "電話亭話筒", "拿起電話", "Pick up the phone", "受話器を取る"),
    "gray_wage_notice": ("▧", "basement_archive", 52, "本期交班單", "看這一期的工錢", "Look at this shift's wages", "今回の賃金を見る"),
    "gray_return_latch": ("⊞", "gray_path", 46, "回口滑扣", "打開回口滑扣", "Undo the latch on the way back", "帰り口の留め金を外す"),
}
# 第六章的來電（NE-569）：播出結算後，同一座亭子的話筒接到第六章的那一通；接過之後只有回讀。
LATER_TALKS = {"paymaster_phone": [("ch6_dispatch_booth_call", 0, 0, {"requires_flag": "ch6_broadcast_settled"})]}
POINTS = {name: (room, x, GROUND - 1) for name, (_, room, x, _, _, _, _) in OBJECTS.items()}


def configure(kit, npc_prompts, portal_prompts, portal_locks):
    glyphs = {row[0] for row in PORTALS} | {row[0] for row in OBJECTS.values()} | {PLAZA_PORTAL}
    conflict = glyphs & (set(kit.RES) | set(kit.PORTALS))
    if conflict:
        raise ValueError(f"Chapter Five service passage glyphs already used: {sorted(conflict)}")
    portal_locks.update(ROUTE_LOCKS)
    for glyph, ident, target, mate, zh, en, ja, gate, locked in PORTALS:
        portal_prompts[zh] = (en, ja)
        kit.PORTALS[glyph] = dict(id=ident, to=f"res://data/levels/ch5_{target}.tres", target=mate,
                                  mode=0, style="door", w=32, h=68, prompt=f"{{interact}} {zh}",  # 和港區街道其他門一樣大（BG-124）
                                  requires=gate, locked=locked)
    portal_prompts[PLAZA_PROMPT] = ("Go up to Harbor Plaza", "港の広場に上がる")
    portal_locks[PLAZA_LOCK] = ("Call Wick from the phone booth first.",
                                "先に電話ボックスから灯に電話する。")
    kit.PORTALS[PLAZA_PORTAL] = dict(
        id="phone_plaza", to="res://data/levels/ch6_harbor_plaza.tres", target="plaza_phone",
        mode=0, style="hidden", w=30, h=63, prompt=f"{{interact}} {PLAZA_PROMPT}",
        requires=BROADCAST_REQUEST, locked=PLAZA_LOCK)
    b10.register_alley(kit, portal_prompts)
    ward.register_alley(kit, portal_prompts)
    for name, (glyph, _, _, label, zh, en, ja) in OBJECTS.items():
        npc_prompts[zh] = (en, ja)
        kit.NPCS[f"ch5_{name}"] = dict(name=label, speaker="label", rig="", loop="", facing=1,
                                      kind=1, prompt=f"{{interact}} {zh}", talks=[(f"ch5_dispatch_{name}", 0), *LATER_TALKS.get(name, [])])
        kit.RES[glyph] = f"res://data/npcs/ch5_{name}.tres"
    kit.THEMES.update({
        # 地下的檢修廊（NE-462）：原本沿用病房的櫃板牆（只是主題的預設，和地點不合），換成灰色的磚牆（灰道）。
        # 樓梯口那種更暗的磚試過：深色的煤油暖爐在上面看不見（擺設對牆 0.29）；素混凝土和地面是同一張圖，分不出地面的邊。
        "gray_path": ("concrete", ["facility_wall"], "gray_brick", 0.0, "sky_storm_steel",
                      ["basement", "basement_door", "dock_warehouse", "revival_room", "broadcast_outside", "harbor_street"]),
        "phone_alley": ("asphalt", ["shopfront", "shutter_block"], None, 0.12, "sky_storm_steel",
                        ["anchor_phone_booth", "harbor_street", "mezzanine"]),
    })


def extend(kit, prior):
    gray = kit.Area("gray_path", "灰道換班廊", 57, GROUND, indoor=True)
    gray.ceiling(1, 55, 8)
    gray.zone(0, "mezzanine_gray")   # 灰衣人換班的維修廊（BG-140）
    gray.stand(4, "Ⅶ")
    gray.stand(8, "P")
    gray.stand(51, "Ⅹ")
    # 進門這一頭：外勤換下來的膠鞋掛在牆上，頭上一盞壁燈；置物架和衣櫃之間一盞籠燈（原本第 6～22 欄全黑又全空）。
    gray.prop("broadcast_outside__boot_hooks", 9, y=17, support="wall")
    gray.fixed_lamps({(10, 14): "bulkhead_wall"}, glow=0.5, energy=0.8, color="#e6dccb")
    gray.fixed_lamps({(18, 11): "cage_worklight"}, glow=0.5, energy=0.9, color="#e6dccb")
    gray.prop("harbor_street__umbrella_stand", 48, dx=4)   # 出去就是下雨的電話亭巷，傘放在門邊
    gray.prop("basement_door__storage_rack", 14)
    gray.prop("revival_room__steel_locker", 20)   # 換班的人放灰衣的鐵櫃，有一扇沒關（BG-140）
    # 換班的牆（BG-140）：外勤回來的灰衣掛在這裡滴水，底下一個接水盤，走過會碰到衣擺；空著的那個鉤子是還沒回來的人。
    gray.prop("basement_door__coat_rail", 25, dx=3)
    gray.fixed_lamps({(28, 11): "cage_worklight"}, glow=0.5, energy=0.8, color="#e6dccb", radius=0.55)
    gray.prop("basement_door__fuse_box", 40, y=17, support="wall")
    gray.prop("basement__notebook_desk", 32)
    gray.prop("basement__kerosene_heater", 35)   # 靠在桌邊、暖燈底下（NE-462：離燈三格時在暗磚前看不見）
    gray.prop("dock_warehouse__bridge_lever", 46, y=17, support="wall")
    # 燈具與燈色寫明（NE-462）。換班小桌上方一盞暖燈（設計：「小桌留一盞暖燈」），
    # 滑扣那頭一盞中性的籠燈；原本兩盞都是輪到的日光燈管、青與洋紅色，天花板一大片過曝。
    # 暖燈垂低到桌子與暖爐之間的上方（第 13 列：天花板底在第 7 列，吊線搆得到；再低會變成立桿），光照在桌面與煤油暖爐上。
    gray.fixed_lamps({(33, 13): "tin_shade_bulb"}, glow=0.5, color="#ffc070")
    gray.fixed_lamps({(47, 11): "cage_worklight"}, glow=0.5, color="#e6dccb")
    gray.features = {"landmark": "暖燈下的換班小桌。", "loop": "從內側扳動滑扣可往返電話亭。"}

    phone = kit.Area("phone_alley", "電話亭巷", 58, GROUND)
    phone.stand(4, "Ⅸ")
    phone.stand(8, "P")
    phone.stand(44, "Ⅺ")
    phone.stand(53, PLAZA_PORTAL)
    phone.stand(ward.ALLEY_COL, ward.ALLEY_GLYPH)   # 陪老K坐過以後才出現（NE-573）
    phone.stand(b10.ALLEY_COL, b10.ALLEY_GLYPH)   # 登記過 B10 以後才出現（NE-572）
    phone.prop("mezzanine__grating_stairs", 51, dx=11.2)
    phone.platform(55, 57, 15)                      # 樓梯頂端的鋼平台，從這裡走上廣場（BG-124）
    phone.region(55, 57, 15, 15, "steel_plate")
    phone.prop("anchor_phone_booth__flicker_lamp_post", 17)  # 站在捲門與鐵窗之間的空牆前（BG-124）
    # 那場雨延續下來的晚上（SCRIPT_CH06 5 行，BG-123）：和第一章同一條電話亭巷的雨夜光；沒有區段時是預設的亮紫天空。
    phone.zone(0, "alley_calm")
    # 第五章這座亭子是暖燈（SCRIPT_CH05 5.11）；第一、二章的電話亭仍是青色，所以用同一座亭子的暖燈版本。
    phone.prop("anchor_phone_booth__phone_booth_warm", 29, react="ch6_booth_ring")   # 第六章播出結算後響起來（NE-569）
    # 電話亭亮起暖燈（SCRIPT_CH05 5.11：拿起話筒、把帳的事告訴燈時「雨沒有停，電話亭亮起暖燈」）：
    # 這一座專屬的燈，亭門玻璃後一盞壁燈，暖色；打完那通電話（ch5_ledger_broadcast_requested）才亮，之後一直亮著。
    phone.fixed_lamps({(29, 16): "bulkhead_wall"}, glow=0.5, color="#ffb468", flag="ch5_ledger_broadcast_requested")
    phone.prop("anchor_phone_booth__news_rack", 34)
    phone.prop("anchor_phone_booth__leaning_bicycle", 39)
    # 混合版（BG-124）：凜進得去、停下來的地方前面是正常大小的牆——回港區街道的巷口與進來的地方（第 4、8 欄）、
    # 電話亭與報架背後的空牆（第 29～34 欄）、灰道的門（第 44 欄）；其餘是防潮矮牆後、隔一條水道的
    # 街邊店面與鐵捲門街屋（這條巷子原本的兩種樓），只露出上面兩層，粉紅亮窗只在最上層。
    # 腳踏車靠在矮牆上；往廣場的維修階從矮牆上面爬過去。
    phone.buildings = [(0, "street_depot", "32", [], "00"),                # 回港區街道的巷口：灰牆平房
                       (8, "street_slate", "1231", [], "0101"),     # 進來的地方：鐵窗、捲門；平房，上面看得到天空
                       (24, "across_shutter_block", "0", ["3", "2"], "0"),
                       (28, "street_slate", "31", [], "01"),             # 電話亭背後是空牆，報架後面一扇鐵窗；平房，上面看得到天空
                       (36, "across_shutter_block", "0", ["0", "2"], "0"),
                       (40, "street_slate", "33", [], "01"),               # 灰道的門：灰藍灰泥平房
                       (48, "across_shopfront", "00", ["10", "02"], "00"),
                       (56, "across_shutter_block", "0", ["3", "1"], "0")]
    # 捲門上方一盞鵝頸燈，只照亮捲門前那一片（和第一章同一條巷子的燈一樣，巷子的夜色留著）。
    phone.fixed_lamps({(15, 16): "gooseneck_sign"}, glow=0.5, energy=0.25)   # 釘在捲門旁的牆上，不立桿子（BG-140）
    phone.fixed_lamps({(35, 16): "gooseneck_sign"}, glow=0.5, energy=0.45, radius=0.6)   # 報架上方：頭版才讀得到（BG-140）
    # 灰道的門口和往廣場的維修階各一盞，門板與踏階才看得到（BG-140）。
    phone.fixed_lamps({(45, 15): "bulkhead_wall", (50, 12): "street_head"}, glow=0.6, energy=0.8)
    phone.features = {"landmark": "亭門玻璃後的一盞暖燈。", "loop": "地面返回港區街道，開通後也可走灰道。打完電話可從東側維修階到廣場。"}

    rooms = {room.id: room for room in [*prior, gray, phone]}
    for room, x, glyph in (("basement_archive", 60, "Ⅵ"), ("harbor_street", 54, "Ⅷ")):
        _place(rooms[room], x, glyph)
    for glyph, room, x, _, _, _, _ in OBJECTS.values():
        _place(rooms[room], x, glyph)
    return [*prior, gray, phone]


def _place(room, x, glyph):
    row = room.ground - 1
    if room.grid.at(x, row) != ".":
        raise ValueError(f"{room.id}: service route overlaps the authored cell {x},{row}")
    room.stand(x, glyph, row=row)
