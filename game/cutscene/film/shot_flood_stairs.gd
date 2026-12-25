extends FilmShot
## 洪水那一夜，鏡 1：從地下室往樓梯上看。水一階一階流下來，老K抱著她從雨裡走進來，一步一步往下。

const EDGE: Array[float] = [574.0, 611.0, 653.0, 701.0, 758.0, 828.0, 911.0, 1011.0, 1131.0]   ## 每一階的邊（量圖）
const CENTRE := 957.0
const HALF := 200.0            ## 最上面那一階的半寬，往下每個像素多 SPREAD
const SPREAD := 0.519
const SIZE := 0.262            ## 站在最上面那一階時，圖要縮多少
const DOOR := Rect2(850, 180, 198, 394)
const BULB := Vector2(951, 56)
const LOW_BULB := Vector2(1500, 974)
const FIRST := -1.7            ## 開頭還在門外一步半
const STEP_TIME := 1.08
const COLD := Color(0.60, 0.74, 0.90)
## 圖裡的地面參考點，和兩隻鞋底。
const GROUND := Vector2(545, 1424)
const SOLE := {"front": Vector2(505, 1424), "back": Vector2(625, 1312)}
## 會晃的地方（身體那張圖的座標）：她垂著的手、兩隻雨鞋、外套左右下襬、他的頭。
const LOOSE := [Vector4(92, 625, 78, 130), Vector4(190, 735, 85, 120), Vector4(316, 735, 75, 120), Vector4(70, 930, 170, 210), Vector4(445, 940, 170, 210), Vector4(295, 115, 170, 190)]

var _camera: Node2D
var _stairs: Sprite2D
var _water: Polygon2D
var _window: Control
var _man: Node2D
var _lining: Sprite2D
var _body: Sprite2D
var _legs: Dictionary[String, Sprite2D] = {}
var _halo: Sprite2D
var _low: Sprite2D


func _build() -> void:
	_camera = Node2D.new()
	add_child(_camera)
	_stairs = plate(_camera, "flood/stairs")
	var outside := Control.new()
	outside.clip_contents = true
	outside.position = DOOR.position
	outside.size = DOOR.size
	outside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camera.add_child(outside)
	sketch(outside, _paint_outside).scale = Vector2.ONE * 0.4
	_water = Polygon2D.new()
	var wider := func(y: float) -> float: return HALF + (y - EDGE[0]) * SPREAD
	_water.polygon = PackedVector2Array([Vector2(CENTRE - wider.call(EDGE[0]), EDGE[0]), Vector2(CENTRE + wider.call(EDGE[0]), EDGE[0]), Vector2(CENTRE + wider.call(EDGE[8]), EDGE[8]), Vector2(CENTRE - wider.call(EDGE[8]), EDGE[8])])
	var look := ShaderMaterial.new()
	look.shader = preload("res://game/cutscene/film/film_cascade.gdshader")
	look.set_shader_parameter("edge", PackedFloat32Array(EDGE))
	_water.material = look
	_camera.add_child(_water)
	_halo = lamp(_camera, BULB, Vector2(520, 460), Color(1.0, 0.78, 0.42))
	sketch(_camera, _paint_shadow)
	# 還在門外的時候，腳被最上面那一階擋住。
	_window = Control.new()
	_window.clip_contents = true
	_window.position = Vector2(-600, -600)
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camera.add_child(_window)
	_man = Node2D.new()
	_man.position = Vector2(600, 600)
	_window.add_child(_man)
	_lining = plate(_man, "flood/carry_lining", Vector2(395, 765), GROUND)
	_legs["back"] = plate(_man, "flood/carry_back", Vector2(410, 684), SOLE["back"])
	_legs["front"] = plate(_man, "flood/carry_front", Vector2(410, 684), SOLE["front"])
	_body = plate(_man, "flood/carry_body", Vector2(290, 110), GROUND)
	tune(_body, {"nudge_count": LOOSE.size(), "nudge_at": LOOSE})
	_low = lamp(_camera, LOW_BULB, Vector2(420, 380), Color(1.0, 0.76, 0.42))
	sketch(_camera, _paint_near)


## 第 level 階的邊在哪一列；小於 0 是門外的地面，越遠越低，被門檻擋住。
static func edge_at(level: float) -> float:
	if level <= 0.0:
		return EDGE[0] - level * 9.0
	var below := mini(int(level), EDGE.size() - 2)
	return lerpf(EDGE[below], EDGE[below + 1], level - below)


static func size_at(level: float) -> float:
	return SIZE * (1.0 + 0.05 * level if level < 0.0 else (HALF + (edge_at(level) - EDGE[0]) * SPREAD) / HALF)


## 走到第幾階（小數是這一步走到哪）。腳剛踩穩時身體停一下，換腳時往下得快。
static func level_at(t: float) -> float:
	var walked := FIRST + t / STEP_TIME
	return walked - 0.10 * sin(TAU * walked)


func _show(t: float) -> void:
	var pull := smoothstep(0.0, seconds, t)
	var zoom := lerpf(1.42, 1.02, pull)
	var aim := Vector2(957.0, lerpf(400.0, 545.0, pull))
	_camera.scale = Vector2.ONE * zoom
	_camera.position = (FRAME * 0.5 - aim * zoom).clamp(FRAME - FRAME * zoom, Vector2.ZERO) + Vector2(2.0 * sin(t * 0.7), 1.5 * sin(t * 1.1))
	var flicker := 1.0 + 0.05 * sin(t * 13.0) * sin(t * 3.7) - 0.30 * smoothstep(0.97, 1.0, sin(t * 1.9 + 1.0))
	tune(_stairs, {"tint": Vector3.ONE * lerpf(1.25, 1.4, pull) * flicker})
	(_water.material as ShaderMaterial).set_shader_parameter("clock", t)
	_halo.modulate.a = 0.075 * flicker
	_low.modulate.a = 0.055 * (1.0 + 0.04 * sin(t * 9.0))
	_pose(t)


func _pose(t: float) -> void:
	var level := level_at(t)
	var step := floorf(level)
	var into := level - step                        # 這一步走到哪
	var size := size_at(level)
	# 踩穩那一下身體往下沉，重心落在踩著的那隻腳上。
	var turn := fposmod(FIRST + t / STEP_TIME, 1.0)
	var sink := sin(PI * minf(turn * 2.6, 1.0)) * 20.0
	var side := cos(PI * (FIRST + t / STEP_TIME)) * 16.0
	var root := Vector2(CENTRE + side * size, edge_at(level) + sink * size)
	_window.size = Vector2(FRAME.x + 1200.0, (EDGE[0] if level < -0.35 else FRAME.y + 400.0) + 600.0)
	var lean := 0.012 * cos(PI * (FIRST + t / STEP_TIME))
	for part: Sprite2D in [_body, _lining]:
		part.position = root
		part.scale = Vector2(size, size * (1.0 - sink * 0.0006))
		part.rotation = lean
	var even := posmod(int(step), 2) == 0
	var stand := "front" if even else "back"         # 踩在第 step 階的那隻腳
	var swing := "back" if even else "front"         # 從 step-1 跨到 step+1 的那隻腳
	var over := smoothstep(0.06, 0.94, into)
	_place(stand, step, 0.0, root.x, size)
	_place(swing, lerpf(step - 1.0, step + 1.0, over), sin(PI * over) * 46.0, root.x, size)
	_man.move_child(_legs[stand if into < 0.5 else swing], 2)
	_light(t, level, size)
	var step_way := cos(PI * (FIRST + t / STEP_TIME) - 0.5)       # 垂著的東西慢半拍
	var drop := sin(TAU * turn - 0.9)
	tune(_body, {"nudge_by": [
		Vector2(15.0 * step_way, 5.0 * drop), Vector2(12.0 * step_way, 5.0 * drop), Vector2(9.0 * cos(PI * (FIRST + t / STEP_TIME) - 0.9), 6.0 * drop),
		Vector2(-10.0 + 15.0 * step_way, 6.0 * drop), Vector2(10.0 + 15.0 * step_way, 6.0 * drop), Vector2(-3.0 * step_way, 4.0 * sin(TAU * turn - 0.5))]})


func _place(leg: String, level: float, lift: float, x: float, size: float) -> void:
	var own := size_at(level)
	var sprite := _legs[leg]
	# 圖裡後面那隻腳本來就畫得比較小；踩到前面來的時候跟著變大。
	var grown := 1.0 if leg == "front" else 1.06
	sprite.scale = Vector2.ONE * own * grown
	sprite.position = Vector2(x + (SOLE[leg].x - GROUND.x) * size, edge_at(level) - lift * own + 3.0)


## 在門口只看得到輪廓；走到燈下，頭和肩膀先亮；再往下，右邊那顆燈泡照到半邊。
func _light(_t: float, level: float, _size: float) -> void:
	var under := smoothstep(-0.6, 1.2, level) * smoothstep(5.2, 2.4, level)
	var near_low := smoothstep(2.6, 5.6, level)
	var dark := Vector3(0.10, 0.14, 0.22).lerp(Vector3(0.30, 0.38, 0.48), smoothstep(-0.4, 3.0, level))
	var warm := dark.lerp(Vector3(1.05, 0.88, 0.62), maxf(under, near_low))
	var centre := Vector4(300, 90, 420, 560) if near_low < 0.5 else Vector4(300, 90, 420, 560).lerp(Vector4(560, 560, 520, 760), (near_low - 0.5) * 2.0)
	tune(_body, {"tint": dark, "lit": centre, "lit_color": warm})
	for leg: Sprite2D in _legs.values():
		tune(leg, {"tint": dark * 1.15, "lit": Vector4(200, 420, 260, 460), "lit_color": dark.lerp(warm, 0.35 + 0.35 * near_low)})


func _paint_outside(canvas: Node2D, t: float) -> void:
	# 門外：遠處閃了一下，雨整片亮起來。
	var flash := maxf(exp(-absf(t - 1.05) * 16.0), 0.7 * exp(-maxf(t - 1.25, 0.0) * 5.0) * float(t > 1.25))
	canvas.draw_rect(Rect2(0, 0, 500, 1000), Color(0.36, 0.50, 0.72, 0.42 * flash))
	canvas.draw_set_transform(Vector2(-700, 0))
	rain(canvas, t, 420, 0.2, Color(0.56, 0.70, 0.90, 0.45 + 0.4 * flash), 4)
	canvas.draw_set_transform(Vector2.ZERO)


func _paint_shadow(canvas: Node2D, t: float) -> void:
	var level := level_at(t)
	if level < 0.0:
		return
	var size := size_at(level)
	canvas.draw_set_transform(Vector2(CENTRE, edge_at(level) + 30.0 * size), 0.0, Vector2(1.0, 0.34))
	glow(canvas, Vector2.ZERO, 520.0 * size, Color(0.0, 0.005, 0.015, 0.75 * smoothstep(0.0, 0.8, level)))
	canvas.draw_set_transform(Vector2.ZERO)


func _paint_near(canvas: Node2D, t: float) -> void:
	var walked := FIRST + t / STEP_TIME
	var now := int(floorf(walked))
	for back in 2:
		var landed := now - back
		if landed < 0:
			continue
		var age := t - (landed - FIRST) * STEP_TIME
		var size := size_at(landed)
		var foot: Vector2 = SOLE["front" if landed % 2 == 0 else "back"]
		var at := Vector2(CENTRE + (foot.x - GROUND.x) * size, edge_at(landed))
		burst(canvas, at, age, 190.0 * size, 14, Color(COLD, 0.6), landed * 11)
		ring(canvas, at, 330.0 * size, age / 1.1, Color(COLD, 0.3), 0.12, 1.6)
	var level := level_at(t)
	if level > 0.0:
		var size := size_at(level)
		var below := edge_at(floorf(level) + 1.0)
		var hand := _body.position + (Vector2(378, 792) - GROUND) * size
		drip(canvas, t, hand, below, 0.85, 2.0 + 2.0 * size, Color(COLD, 0.85), 3)
		drip(canvas, t + 0.4, _body.position + (Vector2(404, 1116) - GROUND) * size, below, 0.6, 1.8 + 1.6 * size, Color(COLD, 0.7), 9)
		drip(canvas, t + 0.1, _body.position + (Vector2(696, 1130) - GROUND) * size, below, 0.7, 1.8 + 1.6 * size, Color(COLD, 0.7), 14)
	# 門框上沿滴下來的水。
	for i in 3:
		drip(canvas, t + i * 0.37, Vector2(858.0 + 92.0 * i, 184.0), 574.0, 0.7 + 0.13 * i, 1.6, Color(COLD, 0.6), 20 + i)
	near_drops(canvas, t, 2, Color(0.60, 0.72, 0.86, 0.10))
