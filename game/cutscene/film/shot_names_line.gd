extends "res://game/cutscene/film/names_shot.gd"
## 名字傳出去，鏡 8：小販的位置空著。申請機叫下一位，螢幕亮一下，沒有人回頭；鏡頭才往後拉。

const CALLS := 2.30                 ## 申請機叫號；names.py 對著這個時間
const SCREEN := Vector2(137, 490)
## 每個人站在哪一段（圖上從哪一欄到哪一欄）。
const PEOPLE := [[195, 285], [318, 424], [455, 540], [568, 688], [712, 812], [825, 1075], [1366, 1482], [1494, 1600]]
## 中斷版：誰先轉回去看申請機。
const TURNS := [2.9, 3.5, 3.2, 3.8, 4.15, 4.4, 5.2, 4.7]
## 蹲著的女人自己一層；阿梨來的時候她往撐黑傘的人那邊靠，兩個人的頭才不會疊成一直線。
const NURSE := Vector2(1050, 500)
const NURSE_ASIDE := Vector2(-76, 0)
const NURSE_TURNS := 4.9

## 訊號斷掉的那一版：他還站在隊伍裡抬著頭，別人一個一個轉回去等叫號。
var waits := false
var _line: Sprite2D
var _glow: Sprite2D
var _bright: Sprite2D
var _back: Array[Sprite2D] = []
var _ali: Sprite2D
var _nurse: Sprite2D
var _nurse_back: Sprite2D


func _build() -> void:
	fade_in = false
	_line = plate(world, "names/line")
	tune(_line, {"nudge_count": 4, "nudge_at": [Vector4(945, 350, 130, 60), Vector4(625, 560, 70, 90), Vector4(372, 580, 60, 130), Vector4(1428, 560, 60, 110)], "water": Vector2(735, 1000), "water_sway": 1.4})
	if waits:
		for i in PEOPLE.size():
			_back.append(_turned(PEOPLE[i][0], PEOPLE[i][1]))
	if came():
		_ali = plate(world, "names/line_ali", Vector2(1057, 303))
		tune(_ali, {"nudge_count": 1, "nudge_at": [Vector4(100, 50, 90, 45)]})
	var nurse_at := NURSE + (NURSE_ASIDE if _ali != null else Vector2.ZERO)
	_nurse = plate(world, "names/line_nurse", nurse_at)
	tune(_nurse, {"nudge_count": 1, "nudge_at": [Vector4(85, 140, 70, 90)]})
	if waits:
		_nurse_back = plate(world, "names/line_nurse_turned", nurse_at)
		plate(world, "names/line_hawker", Vector2(1236, 366))
	_bright = plate(world, "names/line_screen", Vector2(60, 430))
	_glow = lamp(world, SCREEN, Vector2(170, 170), Color(0.36, 0.92, 0.86, 0.0))
	lamp(world, Vector2(706, 372), Vector2(150, 130), Color(0.66, 0.82, 1.0, 0.04))
	lamp(world, Vector2(1258, 368), Vector2(150, 130), Color(0.66, 0.82, 1.0, 0.04))
	sketch(world, _paint_ground)
	sketch(self, _paint_rain)


## 這一段的人轉回去看申請機的樣子。
func _turned(from: float, to: float) -> Sprite2D:
	var turned := plate(world, "names/line_turned", Vector2(from - 8.0, 296.0))
	turned.region_enabled = true
	turned.region_rect = Rect2(from - 8.0, 0, to - from + 16.0, 456)
	return turned


## 陪阿梨走到路口的人才看得到她。
static func came() -> bool:
	return GameState.has_flag(&"ali_call_relayed") and GameState.has_flag(&"ch6_ali_rain_arrived_on_time") or OS.get_cmdline_user_args().has("--ali")


func _show(t: float) -> void:
	# 先看得到申請機和前面的人；叫完號沒有人回頭，再往後退，露出他空下來的位置和喇叭。
	var back := smoothstep(CALLS + 0.9, seconds + 0.2, t)
	aim(Vector2(640, 520).lerp(Vector2(896, 490), back), lerpf(1.42 - 0.02 * t, 1.04, back))
	var gust := sin(t * 1.2) + 0.5 * sin(t * 2.7)
	tune(_line, {"clock": t, "nudge_by": [Vector2(1.6 * gust, 1.0 * sin(t * 1.7)), Vector2(1.3 * gust, 0), Vector2(1.6 * gust, 0), Vector2(1.6 * sin(t * 1.2 - 0.6), 0)]})
	tune(_nurse, {"nudge_by": [Vector2(0, -1.4) * sin(t * 1.7)]})
	if _ali != null:
		tune(_ali, {"nudge_by": [Vector2(1.4 * sin(t * 1.2 - 0.9), 0.8 * sin(t * 1.5))]})
	# 叫號：螢幕亮起來，停一下，慢慢暗回去。
	var on := smoothstep(CALLS, CALLS + 0.05, t) * lerpf(1.0, 0.0, smoothstep(CALLS + 1.15, CALLS + 1.8, t))
	_bright.modulate.a = on
	_glow.modulate.a = 0.015 + 0.13 * on
	for i in _back.size():
		_back[i].modulate.a = smoothstep(TURNS[i], TURNS[i] + 0.12, t)
	if _nurse_back != null:
		_nurse_back.modulate.a = smoothstep(NURSE_TURNS, NURSE_TURNS + 0.12, t)
		_nurse.modulate.a = 1.0 - _nurse_back.modulate.a


func _paint_ground(canvas: Node2D, t: float) -> void:
	rain_rings(canvas, t, Rect2(0, 735, 1792, 270), 60, Color(0.62, 0.74, 0.86, 0.26))
	splashes(canvas, t, PackedVector2Array([Vector2(832, 375), Vector2(880, 335), Vector2(950, 318), Vector2(1020, 340), Vector2(1066, 378)]), 16.0, Color(0.74, 0.84, 0.94, 0.5), 6.0, 140)
	for i in 3:
		drip(canvas, t + 0.5 * i, Vector2([834.0, 1066.0, 880.0][i], [380.0, 384.0, 390.0][i]), 722.0, [1.0, 1.3, 1.6][i], 2.0, Color(0.74, 0.84, 0.94, 0.55), 20 + i)


func _paint_rain(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 230, 0.12, Color(0.56, 0.68, 0.84, 0.24), 0, [[world.transform * Vector2(706, 390), 190.0, Color(0.80, 0.90, 1.0)], [world.transform * Vector2(1258, 386), 190.0, Color(0.80, 0.90, 1.0)]])
	rain(canvas, t, 36, 0.60, Color(0.60, 0.70, 0.84, 0.24), 20)
