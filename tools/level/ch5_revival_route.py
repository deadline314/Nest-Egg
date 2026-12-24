"""Scene 5.03's walkable quay and Restoration Hall."""

import build_ch1 as kit
from ch6_pawnshop_night import night_door

LEDGER_COMPARED = "ch5_fee_ledger_compared"
PEAR = ("revival_lounge", 38, 19)
PEAR_GLYPH = "ⓟ"
PAWN_EXIT = ("Ⅰ", 77)
AREA_PATH = "res://data/levels/ch5_{}.tres"
SHOP_SEARCHED = "ch5_shop_searched"
LOCKED = "還不能走，店裡還有地方沒照到。"


def configure():
    for glyph, ident, target, arrival, text, gate in (
        ("Ⅰ", "pawn_street", "harbor_street", "street_pawn", "去港區街道", SHOP_SEARCHED),
        ("Ⅱ", "street_pawn", "pawnshop", "pawn_street", "回當舖", ""),
        ("Ⅲ", "street_hall", "revival_lounge", "hall_street", "進復原館", ""),
        ("Ⅳ", "hall_street", "harbor_street", "street_hall", "回港區街道", ""),
    ):
        kit.PORTALS[glyph] = dict(
            id=ident, to=AREA_PATH.format(target), target=arrival,
            w=38 if glyph == "Ⅱ" else 32, h=68,  # 街上的當舖門和第一、二章街道的當舖門一樣大（BG-124）
            mode=0, style="door", prompt=f"{{interact}} {text}",
            requires=gate, locked=LOCKED if gate else "",
        )
    kit.PORTALS["Ⅱ"]["later"] = night_door("pawnshop_plaza")
    kit.NPCS["ch5_pear"] = dict(
        name="阿梨", speaker="ali", rig="ali", loop="wipe_hands", facing=-1,
        prompt="{interact} 和阿梨說話", talks=[("ch5_dispatch_pear", 0)],
    )
    kit.RES[PEAR_GLYPH] = "res://data/npcs/ch5_pear.tres"
    kit.THEMES.update({
        "harbor_street": ("asphalt", ["shopfront", "shutter_block"], None, 0.12, "sky_storm_steel",
                          ["harbor_street", "pawnshop_front", "anchor_phone_booth"]),
        # 同一間復原館（NE-462）：和第一、四章一樣的暖色木牆。
        "revival_lounge": ("facility_floor", ["facility_wall"], "lounge_wall", 0.0, "sky_storm_steel",
                           ["revival_lounge", "factory_office"]),
    })


def _street(ground):
    area = kit.Area("harbor_street", "港區街道", 57, ground)
    area.stand(5, "Ⅱ")
    area.stand(10, "P")
    area.stand(51, "Ⅲ")
    # 混合版（BG-124）：凜進得去的門前是正常大小的樓——當舖（第 5 欄）、當舖後巷口（第 40 欄）、
    # 復原館與電話亭巷（第 51、54 欄）；其餘是防潮矮牆後、隔一條水道的街邊店面與鐵捲門街屋（這條街原本的兩種樓），只露出上面兩層，上面照舊露出暴雨的天空。
    # 粉紅亮窗只在最上面一層。第五章當舖在盤點、不做生意（5.01）：招牌照舊掛在門上，門口不擺給客人的傘架。
    area.buildings = [(0, "street_shop", "03", ["01"], "01"),             # 當舖：櫥窗在左，門前是空牆，樓上是家
                      (8, "across_shopfront", "00", ["01", "20"], "00"),
                      (16, "across_shutter_block", "00", ["30", "12"], "00"),
                      (24, "across_shopfront", "00", ["10", "02"], "00"),
                      (32, "across_shopfront", "0", ["1", "2"], "0"),
                      (36, "street_depot", "23", [], "00"),                 # 當舖後巷的巷口：灰牆平房
                      (44, "across_shutter_block", "0", ["0", "2"], "0"),
                      (48, "street_slate", "33", [], "01")]                 # 復原館：灰藍灰泥平房，門在第 51 欄，旁邊是電話亭巷口；上面看得到天空
    area.zone(0, "alley_calm")   # 沒有光影區段時是預設的白光，雨夜看起來像紫色的白天（BG-140）
    area.prop("harbor_street__fish_cart", 17)
    area.prop("harbor_street__steam_manhole", 28)
    area.prop("pawnshop_front__pawn_sign_street", 3, y=14, dx=8, support="wall")
    area.prop("harbor_street__restore_queue_sign", 48, dx=4)              # 排隊牌立在復原館門口
    # 後巷口那面灰牆不只是一扇門：門上一盞壁燈照著門口與雨，牆的右緣一根落水管在流水。
    area.prop("anchor_phone_booth__gutter_downpipe", 42, dx=8)
    area.fixed_lamps({(40, 15): "bulkhead_wall"}, glow=0.5, energy=0.6)
    # 街道中段原本只有對岸的窗光，走道和矮牆是黑的；兩盞路燈照著魚車與冒蒸汽的人孔（BG-140）。
    area.fixed_lamps({(14, 13): "street_head", (31, 13): "street_head"}, glow=0.7)
    area.features = {"landmark": "復原服務的排隊牌立在復原館入口外。"}
    return area


def _hall(ground):
    area = kit.Area("revival_lounge", "復原館", 61, ground, indoor=True)
    area.ceiling(1, 59, 10)
    area.zone(0, "lounge_safe")
    area.stand(4, "Ⅳ")
    area.stand(8, "P")
    area.stand(PEAR[1], PEAR_GLYPH, row=PEAR[2])
    area.prop("revival_lounge__booth_sofa", 9)
    area.prop("revival_lounge__round_table_stools", 16)
    area.prop("factory_office__blinds_rain_window", 16, y=15, support="wall")   # 和第四章同一間：桌邊的窗、角落的盆栽都還在
    area.prop("revival_lounge__corner_plant_string_lights", 47, dx=8)
    area.prop("revival_lounge__jukebox", 22)
    area.prop("revival_lounge__bar_counter", 30)
    area.prop("revival_lounge__bottle_wall_shelf", 31, y=15, dy=2, support="wall")   # 吧台後面伸手拿得到的高度（BG-124）
    area.prop("revival_lounge__menu_board", 41, y=16, support="wall")   # 站在吧台邊看得到的高度
    area.prop("revival_lounge__hat_coat_rack", 6, dx=1)      # 進門先掛外套
    area.prop("revival_lounge__booth_sofa", 52)
    area.prop("revival_lounge__round_table_stools", 43, dx=8, flip=True)
    for x in (10, 24, 40, 53):
        area.lamp(x, 11)
    # 第 40 欄的霓虹燈管一整塊白（NE-462，同第四章）：發光壓到看得出燈管；後面第 53 欄照原款寫明，不會換款。
    area.fixed_lamps({(40, 11): "neon_tube_bracket"}, glow=0.35, existing=True)
    area.fixed_lamps({(53, 11): "led_lantern"}, existing=True)
    area.features = {"landmark": "阿梨站在吧台末端的暖燈下。"}
    return area


def areas(pawnshop, ground):
    glyph, x = PAWN_EXIT
    if pawnshop.grid.at(x, ground - 1) != ".":
        raise ValueError(f"Pawnshop street exit overlaps map cell at {x},{ground - 1}")
    pawnshop.stand(x, glyph)
    return [pawnshop, _street(ground), _hall(ground)]
