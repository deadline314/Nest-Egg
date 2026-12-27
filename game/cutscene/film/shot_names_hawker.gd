extends "res://game/cutscene/film/names_shot.gd"
## 名字傳出去，鏡 7：小販的臉。嘴唇跟著念一次，沒有出聲；手把申請單捏成一團，走出隊伍。鏡頭不跟。

const SAYS := [[0.75, "close"], [0.98, "open"], [1.26, "round"], [1.44, "open"], [1.86, "close"]]      ## 嘴唇跟著念她的名字
const CRUSH := 2.45                ## 捏下去；names.py 對著這兩個時間
const LEAVES := 3.15
const STEP := 0.56
const HAND := Vector2(1230, 800)

## 訊號斷掉的那一版：他還在等，單子拿得好好的。
var waits := false
var _plaza: Sprite2D
var _man: Node2D
var _loose: Sprite2D
var _tight: Sprite2D
var _close: Sprite2D
var _round: Sprite2D
var _shut: Sprite2D


func _build() -> void:
	fade_in = false
	_plaza = plate(world, "names/plaza")
	tune(_plaza, {"water": Vector2(120, 900), "water_sway": 1.6, "soft": 5.0})
	sketch(world, _paint_far)
	_man = Node2D.new()
	world.add_child(_man)
	_loose = plate(_man, "names/hawker_loose", Vector2(240, 0))
	_tight = plate(_man, "names/hawker_tight", Vector2(240, 0))
	for body: Sprite2D in [_loose, _tight]:
		tune(body, {"nudge_count": 4, "nudge_at": [Vector4(520, 850, 420, 230), Vector4(240, 310, 150, 170), HAND_AREA, Vector4(1000, 700, 170, 130)]})
	_close = plate(_man, "names/hawker_close", Vector2(928, 256))
	_round = plate(_man, "names/hawker_round", Vector2(928, 256))
	_shut = plate(_man, "names/hawker_shut", Vector2(832, 128))
	sketch(_man, _paint_face)
	sketch(self, _paint_rain)


const HAND_AREA := Vector4(990, 790, 190, 210)


func _show(t: float) -> void:
	var push := smoothstep(0.0, LEAVES, t) if not waits else smoothstep(0.0, seconds + 0.5, t)
	aim(Vector2(900, 505), 1.05 + 0.05 * push)
	var squeeze := pow(clampf((t - (CRUSH - 0.16)) / 0.16, 0.0, 1.0), 1.6) if not waits else 0.0
	_loose.visible = squeeze < 1.0
	_tight.visible = squeeze >= 1.0
	var age := t - CRUSH
	var grip := 0.0 if age < 0.0 or waits else exp(-age * 9.0) * cos(age * 38.0)
	var breath := sin(t * (2.1 if t < CRUSH else 3.0))
	var hand := Vector2(-6.0, 34.0) * squeeze if _loose.visible else Vector2(-5.0, 9.0) * grip
	for body: Sprite2D in [_loose, _tight]:
		tune(body, {"nudge_by": [Vector2(0, -4.0) * breath, Vector2(3.0 * sin(t * 1.9), 1.5 * sin(t * 2.7)), hand + Vector2(0, -2.0) * breath, Vector2(0, -1.5) * breath]})
	var mouth := "open"
	for beat: Array in SAYS:
		if t >= float(beat[0]) and not waits:
			mouth = beat[1]
	if waits:
		mouth = "open" if t < 1.6 else "close"
	_close.visible = mouth == "close"
	_round.visible = mouth == "round"
	_shut.visible = blink(t, 0.42) > 0.6 or blink(t, 2.02) > 0.6 or (waits and blink(t, 3.5) > 0.6)
	_walk(t - LEAVES if not waits else -1.0)


## 他往右走出去：每一步身體沉一下再起來，離鏡頭近一點。
func _walk(t: float) -> void:
	if t < 0.0:
		_man.position = Vector2.ZERO
		_man.scale = Vector2.ONE
		return
	var gone := t * t * 300.0 / (0.35 + t) + 420.0 * t
	var pace := smoothstep(0.0, 0.4, t)
	_man.scale = Vector2.ONE * (1.0 + 0.05 * smoothstep(0.0, 1.6, t))
	_man.position = Vector2(gone * 1.55, 14.0 * pace * absf(sin(PI * t / STEP)) + 10.0 * pace - 26.0 * smoothstep(0.0, 1.6, t))
	_man.rotation = 0.0


func _paint_far(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 110, 0.10, Color(0.50, 0.66, 0.80, 0.26), 0)


## 臉上的水往下流，下巴滴下來。
func _paint_face(canvas: Node2D, t: float) -> void:
	for path: Array in [[Vector2(884, 262), Vector2(902, 505), 0.0, 2.7], [Vector2(818, 105), Vector2(826, 290), 0.9, 3.2], [Vector2(846, 300), Vector2(850, 385), 1.4, 2.2], [Vector2(803, 540), Vector2(800, 612), 0.3, 2.9]]:
		var u := fposmod((t + path[2]) / path[3], 1.0)
		var slide := (floorf(u * 4.0) + pow(fposmod(u * 4.0, 1.0), 2.4)) / 4.0
		var at: Vector2 = (path[0] as Vector2).lerp(path[1], slide)
		var fade := smoothstep(0.0, 0.1, u) * smoothstep(1.0, 0.9, u)
		_smooth_lines(canvas, PackedVector2Array([at - Vector2(0.0, 6.0 + 30.0 * minf(slide * 3.0, 1.0)), at]), PackedColorArray([Color(0.94, 0.90, 0.82, 0.0), Color(0.94, 0.90, 0.82, 0.38 * fade)]), 3.4)
	drip(canvas, t, Vector2(1112, 470), 1200.0, 1.25, 3.4, Color(0.86, 0.88, 0.90, 0.6), 4)
	splashes(canvas, t, PackedVector2Array([Vector2(420, 800), Vector2(500, 730), Vector2(640, 650)]), 14.0, Color(0.74, 0.84, 0.94, 0.55), 11.0, 150)
	splashes(canvas, t, PackedVector2Array([Vector2(600, 110), Vector2(720, 55), Vector2(860, 48)]), 10.0, Color(0.74, 0.84, 0.94, 0.5), 9.0, 160)


func _paint_rain(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 44, 0.65, Color(0.60, 0.72, 0.84, 0.26), 20)
	near_drops(canvas, t, 4, Color(0.52, 0.62, 0.78, 0.17))
