"""Scene 6.05's eaves, public route and return from Ali's porch."""

from pathlib import Path

KNOWN = "knows_ali_address"
ARRIVED = "ch6_ali_rain_arrival_resolved"
ON_TIME = "ch6_ali_rain_arrived_on_time"
RELAYED = "ali_call_relayed"
START = "rain_route_board"
DOOR = "ali_eaves_door"
PORCH = "ali_porch_note"

PORTALS = (
    ("ⅷ", "relay_rain", "ch6_rain_chase_alley", "rain_relay", "door", RELAYED,
     "先從錄音室接到燈轉來的電話。", ("去市集外街", "Go to the street beside the market", "市場の外の通りへ行く")),
    ("ⅸ", "rain_relay", "ch6_broadcast_outside", "relay_rain", "door", "", "",
     ("回廣播站前庭", "Go back to the broadcast station yard", "放送局の前庭に戻る")),
    ("ⅹ", "rain_public_porch", "ch6_ali_homefront", "porch_public_rain", "door", "", "",
     ("走外街到門廊", "Take the street to the front porch", "外の通りから玄関先へ行く")),
    ("ⅺ", "porch_public_rain", "ch6_rain_chase_alley", "rain_public_porch", "door", "", "",
     ("回市集外街", "Go back to the street beside the market", "市場の外の通りに戻る")),
    ("ⅻ", "rain_eaves_porch", "ch6_ali_homefront", "porch_eaves_rain", "hidden", ON_TIME,
     "先到便門，問阿梨要去哪裡。", ("從便門到門廊", "Go through the side door to the front porch", "勝手口から玄関先へ行く")),
    ("◈", "porch_eaves_rain", "ch6_rain_chase_alley", "rain_eaves_porch", "hidden", ON_TIME,
     "阿梨還沒回話。", ("回屋簷便門", "Go back to the side door under the eaves", "軒下の勝手口に戻る")),
    ("◇", "porch_market", "ch6_rain_chase_alley", "rain_market", "door", ARRIVED,
     "先看阿梨在門口留的話。", ("從後門回市集路口", "Take the back door to the market corner", "裏口から市場の角に戻る")),
    ("◆", "rain_market", "ch6_ali_homefront", "porch_market", "door", ARRIVED,
     "後門還沒開，先問阿梨。", ("從市集路口回門廊", "Go back to the front porch from the market corner", "市場の角から玄関先に戻る")),
)
LOCKS = {
    "先從錄音室接到燈轉來的電話。": ("Take the call Wick is passing along in the booth first.", "先に、灯が回してくれる電話を録音室で受ける。"),
    "先到便門，問阿梨要去哪裡。": ("Go to the side door first and ask Pear where she's going.", "先に勝手口へ行って、梨にどこへ行くのか聞く。"),
    "阿梨還沒回話。": ("Pear hasn't answered yet.", "梨の返事がまだない。"),
    "先看阿梨在門口留的話。": ("Read the message Pear left at the door first.", "先に、戸口にある梨の書き置きを見る。"),
    "後門還沒開，先問阿梨。": ("The back door isn't open yet. Ask Pear first.", "裏口はまだ開いていない。先に梨に聞く。"),
}
OBJECTS = (
    ("ⓥ", START, "雨棚下的路標", "rain_chase_alley", 12, 19,
     ("看兩條路怎麼走", "Look at the two routes", "二つの道を見る")),
    ("ⓤ", DOOR, "屋簷便門", "rain_chase_alley", 64, 14,
     ("在便門應聲", "Answer at the side door", "勝手口で返事をする")),
    ("ⓝ", PORCH, "亮著燈的門廊", "ali_homefront", 17, 19,
     ("看門口留的話", "Read the note at the door", "玄関の書き置きを読む")),
)
# 屋簷底下是市集那排樓的背面（NE-462）：原本沒有室內牆，引擎畫成深藍平面加細格線；補上灰磚牆。
THEME = ("asphalt", ["shopfront", "shutter_block"], "gray_brick", 0.0, "sky_storm_steel",
         ["rain_chase_alley", "harbor_plaza", "sluice_hall", "neon_market"])
SPEC = "res://data/levels/features/ch6_rain_time_trial.tres"


def extend_yard(room):
    room.stand(44, "ⅷ", 16)   # 和檢修梯隔開兩格，門要整扇露出來（BG-144）


def rain_alley(kit, ground):
    room = kit.Area("rain_chase_alley", "市集外街與屋簷", 82, ground)
    room.zone(0, "alley_calm")   # 和前庭、廣場同一場雨夜（BG-140）
    room.stand(4, "ⅸ")
    room.stand(7, "◆")
    room.stand(9, "P")
    room.stand(73, "ⅹ")
    room.platform(15, 21, 18)
    room.platform(20, 28, 16)
    room.platform(27, 39, 14)
    room.platform(36, 49, 13)
    room.platform(49, 58, 14)
    room.platform(57, 70, 15)
    room.stand(68, "ⅻ", 14)
    room.ceiling(8, 27, 5)
    room.ceiling(26, 36, 7)
    room.ceiling(51, 69, 8)
    # Bolt the two entry treads to the same sheltered wall as the sign and ladder.
    room.prop("sluice_hall__catwalk_section", 16, y=18, dy=7, support="wall")
    room.prop("sluice_hall__catwalk_section", 21, y=16, dy=7, support="wall")
    room.prop("rain_chase_alley__alley_neon_noodle", 8, y=14, support="wall")
    room.prop("rain_chase_alley__chalk_arrow_wall", 15, y=15, support="wall")
    room.prop("rain_chase_alley__hanging_fire_ladder", 23, y=15, support="wall")
    room.prop("rain_chase_alley__alley_dumpster", 42, y=19, support="ground")
    room.prop("rain_chase_alley__shortcut_gate", 67, y=14, support="ground")
    room.prop("rain_chase_alley__pallet_pile", 56, y=19, support="ground")   # 外街送貨的卸在便門底下
    # 外街的燈（NE-462）：燈具與燈色寫明、發光壓低（原本燈具一片全白）。設計：「走路燈亮著的外街」。
    room.fixed_lamps({(59, 11): "tube_batten"}, glow=0.4, color="#e9e1d2")
    room.fixed_lamps({(73, 14): "street_head"}, glow=0.4, color="#ffc27a")
    # 屋簷底下原本一片黑，看不出階梯通到哪裡（BG-140）：踏階旁與走道下各一盞牆燈。
    # 第三盞在防火梯旁：梯子和兩段欄杆原本幾乎全黑。
    room.fixed_lamps({(12, 15): "bulkhead_wall", (33, 17): "bulkhead_wall", (21, 11): "bulkhead_wall"}, glow=0.5, energy=0.8, color="#cfdbe6")
    # 混合版（BG-124）：屋簷底下是灰磚牆；露天的三段是凜貼著走、從上面跑過的正常大小平房，上面照舊看得到暴雨的天空。
    # 乾台的高度和平房屋頂齊平。門前都是空牆（廣播站前庭第 4 欄、門廊後門第 7 欄、往門廊的外街第 73 欄）。
    room.buildings = [(0, "street_brick", "33", [], "01"),              # 兩扇門：回廣播站前庭、門廊後門
                      (36, "street_depot", "2013", [], "0101"),         # 垃圾箱靠著鐵捲門
                      (68, "street_slate", "33", [], "01"),             # 往門廊的外街門，門上一盞路燈
                      (76, "across_shopfront", "00", ["01", "20"], "00")]  # 外街盡頭：矮牆後的樓
    room.features = {
        "landmark": "紅色市場招牌指向外街，屋簷下的粉筆箭頭指向三樓便門。",
        "loop": "外街、屋簷便門及門廊後門在市集路口相通。",
    }
    return room


def porch(kit, ground):
    room = kit.Area("ali_homefront", "阿梨家門廊", 34, ground, indoor=True)
    room.ceiling(1, 32, 12)
    room.zone(0, "residential")   # 阿梨家門口還有人顧，和她家裡同一種光（BG-140）
    room.stand(4, "ⅺ")
    room.stand(7, "◈")
    room.stand(10, "P")
    room.stand(28, "◇")
    room.prop("rain_chase_alley__ali_window", 16, y=17, support="wall")   # 窗台到腰，和門一樣是真的尺寸（BG-144）
    room.prop("anchor_phone_booth__leaning_bicycle", 12)     # 阿梨家的腳踏車，靠在窗邊（BG-124：門廊原本只有一扇窗）
    room.prop("harbor_street__umbrella_stand", 25, dx=8)            # 門邊放濕傘，在門燈正下方（地上那堆傘是廣場人群掉的，這裡沒有理由有）
    # 「亮門廊」的兩盞燈（NE-462）：原本是兩支日光燈管、整片過曝；換成門廊頂下垂著的暖色燈泡，發光壓低。
    room.fixed_lamps({(14, 14): "tin_shade_bulb"}, glow=0.45, color="#ffc878")
    room.fixed_lamps({(25, 14): "tin_shade_bulb"}, glow=0.45, color="#ffc878")   # 照著傘架與後門
    room.fixed_lamps({(6, 15): "bulkhead_wall"}, glow=0.45, color="#ffc878")   # 往外街那扇門邊的門燈，這一頭原本全黑
    room.features = {"landmark": "屋號與留傘的亮門廊。", "loop": "後門往市集路口，前門接外街及屋簷。"}
    return room


def write_spec(root: Path):
    destination = root / SPEC.removeprefix("res://")
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text("""[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://data/scripts/traversal_trial_data.gd" id="1"]

[resource]
script = ExtResource("1")
start_source = &"ch6_rain_route_board"
arrival_source = &"ch6_ali_eaves_door"
normal_scene = &"ch6_t_ali_run_arm"
guided_scene = &"ch6_t_ali_guide_arm"
gate_flag = &"knows_ali_address"
resolved_flag = &"ch6_ali_rain_arrival_resolved"
start_cell = Vector2i(20, 17)
normal_seconds = 23.0
guided_seconds = 58.0
text_path = "res://data/levels/features/ch6_rain_trial_ui.json"
""", encoding="utf8", newline="\n")
