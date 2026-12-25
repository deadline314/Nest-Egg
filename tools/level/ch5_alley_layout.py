"""Build the rain alley and a returnable landing beyond the voice lock."""

from ch5_revival_route import LOCKED as SHOP_LOCKED, SHOP_SEARCHED
from ch6_pawnshop_night import night_door

GROUND = 20
LOCK = "ch5_basement_voice_unlocked"
OBJECT = "◈"
POINT = ("back_alley", 41, GROUND - 1)
PAWNSHOP_EXIT_X = 23
STREET_EXIT_X = 40
PORCH_GATE = "⟲"
STREET_GATE = "⇲"
PORTALS = {
    PORCH_GATE: ("pawnshop_back", "back_alley", "alley_pawnshop", "去當舖後巷", SHOP_SEARCHED, SHOP_LOCKED),   # 和前門同一個條件，不能繞過店裡的線索
    STREET_GATE: ("street_back", "back_alley", "alley_street", "轉進當舖後巷", "", ""),
    "⇵": ("alley_pawnshop", "pawnshop", "pawnshop_back", "回當舖", "", ""),
    "⇄": ("alley_street", "harbor_street", "street_back", "回港區街道", "", ""),
    "⤋": ("alley_stair", "basement_stair", "stair_alley", "下地下室樓梯", LOCK,
          "先回答牆邊的聲音鎖。"),
    "⤊": ("stair_alley", "back_alley", "alley_stair", "回當舖後巷", "", ""),
}
THEMES = {
    "back_alley": ("concrete", ["shutter_block", "brick_block"], "brick", 0.0,
                  "sky_storm_steel", ["basement_door", "harbor_street", "rain_chase_alley"]),
    "basement_stair": ("concrete", ["facility_wall"], "basement_brick", 0.0,
                       "sky_storm_steel", ["basement_door"]),
}


def configure(kit):
    conflicts = set(PORTALS).union({OBJECT}).intersection(set(kit.PORTALS).union(kit.RES))
    if conflicts:
        raise ValueError(f"Chapter 5 voice lock glyphs already used: {sorted(conflicts)}")
    for glyph, (ident, area, reciprocal, label, flag, lock) in PORTALS.items():
        kit.PORTALS[glyph] = dict(id=ident, to=f"res://data/levels/ch5_{area}.tres",
                                  target=reciprocal, mode=0, style="door", w=30, h=64,
                                  prompt=f"{{interact}} {label}", requires=flag, locked=lock)
    kit.PORTALS["⇵"]["later"] = night_door("pawnshop_back")
    kit.NPCS["ch5_voice_lock"] = dict(
        name="聲音鎖", speaker="label", rig="", loop="", facing=-1, kind=1,
        prompt="{interact} 對聲音鎖說話", talks=[("ch5_dispatch_voice_lock", 0)],
    )
    kit.RES[OBJECT] = "res://data/npcs/ch5_voice_lock.tres"
    kit.THEMES.update(THEMES)


def join(kit, rooms):
    pawnshop, harbor, _lounge = rooms
    for room, x, glyph in ((pawnshop, PAWNSHOP_EXIT_X, PORCH_GATE),
                           (harbor, STREET_EXIT_X, STREET_GATE)):
        row = room.ground - 1
        if room.grid.at(x, row) != ".":
            raise ValueError(f"{room.id} back-alley exit overlaps map cell at {x},{row}")
        room.stand(x, glyph)
    return [*rooms, *build(kit)]


def build(kit):
    alley = kit.Area("back_alley", "當舖後巷", 52, GROUND)
    alley.stand(4, "⇄")
    alley.stand(8, "P")
    alley.stand(30, "⇵")
    alley.stand(POINT[1], OBJECT)
    alley.stand(47, "⤋")
    alley.zone(0, "alley_calm")   # 和外面的街同一場雨（BG-140）
    # 捲門前的卸貨月台（BG-163、BG-164）：貨車倒進來卸貨，手推車從左邊的坡道推上去，右邊兩階下到當舖後門。
    # 上面另一條路：冷氣架、後陽台、後門雨棚、水管架、配電箱，一路接到地下室樓梯口。
    alley.block(18, 25, 18, 19)
    alley.block(26, 27, 19, 19)
    alley.slope(14, 17, GROUND, 18, "手推車上卸貨月台的坡道")
    alley.platform(9, 12, 17, "dumpster", "隔壁兩家店倒垃圾")
    alley.platform(18, 19, 15, "ac_bracket", "月台這棟樓的冷氣")
    alley.platform(24, 27, 13, "balcony", "二樓住家的後陽台")
    alley.platform(29, 31, 15, "door_canopy", "當舖後門的雨棚")
    alley.platform(32, 39, 14, "pipe_rack", "整排房子共用的水管，上面的鋼格板給修管的人走")
    alley.platform(43, 45, 16, "switch_box", "整條巷子的電，聲音鎖也接這裡")
    alley.platform(46, 48, 15, "door_canopy", "地下室樓梯口的雨棚")
    alley.prop("basement_door__leaking_pipe", 38, y=19, support="ground")   # 水管架往下接的那根，接頭漏水、底下放桶子接（BG-124）
    alley.prop("rain_chase_alley__pallet_pile", 24, y=17)   # 月台上卸完貨沒人收的棧板（BG-140）
    alley.prop("basement_door__wet_floor_sign", 40, y=19, support="ground")   # 漏水的水管前面
    alley.prop("basement_door__voice_lock", POINT[1], y=16, support="wall",
              react="ch5_voice_lock_status")
    alley.prop("basement_door__caged_bulb", 43, y=14, support="wall")
    # 整條後巷原本沒有燈，平台底面、鐵捲門和牆都糊在黑裡（BG-140）。燈只裝在有人要用的地方，環境光不動：
    # 卸貨月台上的壁燈、當舖後門和月台階梯之間的壁燈、聲音鎖正上方（原本壓在第二面鐵捲門的捲箱上，門會拉不起來）與回街道那扇門邊各一盞壁燈。濕地面會映出它們。
    alley.fixed_lamps({(19, 13): "bulkhead_wall", (28, 16): "bulkhead_wall", (41, 15): "bulkhead_wall", (8, 15): "bulkhead_wall"}, glow=0.7)
    # 混合版（BG-124）：後巷窄，漏水管、聲音鎖和籠燈都掛在牆上，所以整條是正常大小的樓，
    # 上面照舊看得到天空。用當舖後面那兩棟鄰樓（紅磚樓、灰藍灰泥樓）和一面鐵捲門灰牆：
    # 門前都是空牆（往港區街道第 4 欄、當舖後門第 30 欄、地下室樓梯第 47 欄），聲音鎖掛在空牆上。
    # 整條都是露天：原本中段頭上有一塊頂，後面換成室內的亮磚，紅磚樓走到一半被硬切成另一種牆（BG-144）。
    alley.buildings = [(0, "street_brick", "3333", ["0202"], "0100"),  # 回港區街道的門、垃圾子車
                       (16, "street_slate", "323", ["022"], "010"),   # 卸貨月台：漏水管、捲門、棧板；陽台在兩扇窗下面
                       (28, "street_brick", "3", ["0"], "1"),         # 當舖後門
                       (32, "street_depot", "01", [], "00"),          # 貨棧的大捲門，水管從上面過
                       (40, "street_brick", "331", ["020"], "010")]   # 聲音鎖與籠燈的空牆、地下室樓梯的門、一扇鐵窗
    alley.features = {
        "landmark": "聲音鎖在隊尾的籠燈下。",
        "loop": "後巷可通往當舖後門和港區街道。",
        "vertical": "卸貨月台有坡道和台階；上面另一條路從冷氣架、陽台、水管架走到地下室樓梯口。",
    }
    stair = kit.Area("basement_stair", "地下室樓梯口", 36, GROUND, indoor=True)
    stair.ceiling(1, 34, 5)
    stair.zone(0, "basement_amber")   # 往檔案間的梯子，和底下同一種光（BG-140）
    stair.stand(4, "⤊")
    stair.stand(8, "P")
    stair.prop("basement_door__concrete_steps", 17)   # 踩上維修架的台階，高的那一頭貼著架子
    stair.prop("basement_door__storage_rack", 27)
    stair.prop("basement_door__caged_bulb", 21, y=12, support="wall")
    # 樓梯口的燈（NE-462）：雨巷底下的磚砌梯間（牆是暗磚）；頂上那盞寫明成籠燈，和牆上的籠燈同一類，不會輪到日光燈管。
    stair.fixed_lamps({(21, 8): "cage_worklight"}, color="#ffc864")
    # 往上的門口、維修架旁與另一頭的門各一盞，掛在鏡頭看得到的高度；中間那幾塊平台的底面才看得出來（BG-140）。
    # 階梯和外套上方一盞籠燈：這一頭原本是全黑的，看不出階梯接到哪一塊平台。
    stair.fixed_lamps({(29, 9): "cage_worklight"}, glow=0.8, color="#ffc864")
    stair.fixed_lamps({(9, 14): "bulkhead_wall", (16, 13): "bulkhead_wall", (32, 13): "bulkhead_wall", (21, 17): "bulkhead_wall"}, glow=0.6)
    # 地面剖面（NE-462）：混凝土地面本體和上緣一樣亮，入口的地面邊緣對比只有 0.36（門檻 1.00）。
    # 和當舖室內那段一樣畫室內的地面剖面，走道下方壓暗、上緣下面一條陰影，地面的邊讀得出來。
    stair.map_extra = getattr(stair, 'map_extra', {})
    stair.map_extra['ground_section'] = {"style": "interior", "start": 14, "min_level": 0.15, "fade_depth": 260, "fade": 0.5, "lip_shadow": 0.95}
    stair.features = {"landmark": "下行臺階和牆上的籠燈。", "loop": "沿原門返回後巷。"}
    return alley, stair
