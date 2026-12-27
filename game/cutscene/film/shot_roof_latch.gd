extends FilmShot
## 上屋頂，鏡 6：他把玻璃門推回去、扣上，再拉一下看有沒有扣好。喀一聲，她的歌聽不見了。

const WetGlass := preload("res://game/cutscene/film/wet_glass.gd")
const MEETS := 1.55                 ## 門碰到框；roof.py 對著這三個時間
const CLICK := 2.25
const TESTS := [3.0, 3.38]
const KNEE := Vector2(560, 945)
const HAND := 540.0                 ## 他的手在哪一列
const INSIDE := Rect2(1010, 70, 540, 830)       ## 罩子裡面
const WIDE := 118.0                 ## 門開頭離框多遠

var _world: Node2D
var _dome: Sprite2D
var _door: Sprite2D
var _man: Sprite2D
var _halo: Sprite2D


func _build() -> void:
	fade_in = false
	_world = Node2D.new()
	add_child(_world)
	_dome = plate(_world, "roof/dome")
	tune(_dome, {"nudge_count": 5, "water": Vector2(900, 1040), "water_sway": 2.0, "lit": Vector4(1280, 420, 420, 520),
		"nudge_at": [Vector4(1085, 575, 62, 62), Vector4(1165, 585, 74, 60), Vector4(1215, 380, 110, 90), Vector4(1290, 560, 130, 140), Vector4(1095, 690, 70, 90)]})
	_halo = lamp(_world, Vector2(1220, 190), Vector2(420, 380), Color(1.0, 0.80, 0.42))
	_door = plate(_world, "roof/dome_door", Vector2(880, 80), Vector2(996, 945))
	_man = plate(_world, "roof/latch_man", Vector2(300, 240), KNEE)
	tune(_man, {"nudge_count": 4, "nudge_at": [Vector4(300, 240, 260, 220), Vector4(490, 130, 120, 110), Vector4(655, 300, 60, 70), Vector4(600, 200, 130, 130)]})
	sketch(_world, _paint_wet)


## 門離框多遠。先慢慢推，快碰到時放輕；扣上以後拉兩下只動一點。
static func _gap(t: float) -> float:
	var way := clampf(t / MEETS, 0.0, 1.0)
	var gap := WIDE * (1.0 - way * way * (3.0 - 2.0 * way))
	gap += 9.0 * smoothstep(MEETS, MEETS + 0.12, t) * smoothstep(CLICK, CLICK - 0.10, t)       # 碰到框會先彈開一點，要壓才扣得上
	for at: float in TESTS:
		gap += 4.0 * smoothstep(at, at + 0.10, t) * smoothstep(at + 0.24, at + 0.12, t)
	return gap


func _show(t: float) -> void:
	_world.scale = Vector2.ONE * lerpf(1.02, 1.07, smoothstep(0.0, seconds, t))
	_world.position = Vector2(1040, 520) * (1.0 - _world.scale.x) + Vector2(1.5 * sin(t * 0.6), 1.2 * sin(t * 0.9))
	var gap := _gap(t)
	_door.position = Vector2(996.0 - gap, 945.0)
	_door.scale = Vector2(1.0 + 0.0042 * minf(gap, WIDE), 1.0)
	# 膝蓋跪著不動，上身跟著門往前傾；手一直在門上。
	var lean := atan(gap / (KNEE.y - HAND))
	_man.skew = lean
	_man.scale = Vector2(1.0, 1.0 / cos(lean))
	var breath := sin(t * 1.8)
	var press := smoothstep(CLICK - 0.30, CLICK - 0.04, t) * smoothstep(CLICK + 0.35, CLICK + 0.05, t)
	var rest := smoothstep(TESTS[1] + 0.35, seconds, t)
	tune(_man, {"nudge_by": [Vector2(-0.6, -2.6) * breath, Vector2(3.0, 5.0) * rest + Vector2(2.0, 0.0) * press, Vector2(3.0, 5.0) * press, Vector2(0.27 * gap, 0.0)], "tint": Vector3.ONE * 1.05})
	var stitch := fposmod(t + 0.3, 1.6) / 1.6
	var pull := smoothstep(0.0, 0.45, stitch) * smoothstep(1.0, 0.62, stitch)
	tune(_dome, {"clock": t, "tint": Vector3.ONE * 1.05, "lit_color": Vector3(1.05, 1.02, 0.96) * (1.0 + 0.02 * sin(t * 1.3)),
		"nudge_by": [Vector2(-10, -19) * pull, Vector2(9, 7) * pull, Vector2(0.0, 1.6) * sin(t * 0.9), Vector2(0.0, -2.0) * sin(t * 1.4), Vector2(3.0 * sin(t * 1.7), 0.0)]})
	_halo.modulate.a = 0.040 * (1.0 + 0.03 * sin(t * 2.7))


func _paint_wet(canvas: Node2D, t: float) -> void:
	var warm := [[Vector2(1270, 330), 330.0, Color(0.95, 0.80, 0.52)]]
	rain(canvas, t, 150, 0.12, Color(0.52, 0.64, 0.78, 0.28), 0, warm, RAIN_TILT, INSIDE)
	rain(canvas, t, 44, 0.55, Color(0.62, 0.72, 0.84, 0.30), 20, warm, RAIN_TILT, INSIDE)
	var top := PackedVector2Array()
	for k in 15:
		top.append(Vector2(1280, 330) + Vector2.from_angle(PI + 0.2 + (PI - 0.4) * k / 14.0) * Vector2(272, 278))
	splashes(canvas, t, top, 56.0, Color(0.80, 0.88, 0.96, 0.62), 11.0)
	var lean := _gap(t) * 0.9
	splashes(canvas, t, PackedVector2Array([Vector2(470 - lean * 0.6, 460), Vector2(560 - lean * 0.8, 380), Vector2(660 - lean, 335), Vector2(720 - lean * 1.2, 290), Vector2(790 - lean * 1.3, 268)]), 26.0, Color(0.74, 0.84, 0.94, 0.58), 9.0, 140)
	WetGlass.runs(canvas, t, Rect2(1350, 160, 160, 660), 4, 4.5, Color(0.90, 0.88, 0.78, 0.45), 7)
	rain_rings(canvas, t, Rect2(0, 900, 1920, 160), 40, Color(0.60, 0.72, 0.84, 0.30))
