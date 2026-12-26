extends FilmShot
## 第一次死掉，鏡 6：她轉過頭，護理師低著頭寫字，跟她說話也沒抬頭。蓋章、換一張，繼續寫。後面還躺著兩個人。

const HerEyes := preload("res://game/cutscene/film/her_eyes.gd")
const SPEAKS := [[0.95, 1.45], [1.75, 2.5], [2.8, 4.1]]       ## 對著 wake.json 的字幕
const STAMP := 4.95                            ## 蓋下去；wake.py 對著這兩個時間
const TURN_PAGE := 5.55
const ELBOW := Vector2(1206, 952)
const FAR_ELBOW := Vector2(1668, 895)
const WRIST := Vector2(1848, 928)               ## 那隻手的手腕（前臂那張圖的座標）
const KNOB := Vector2(62, -2)                   ## 印章的頭離手腕多遠
const NIB := Vector2(1613, 1006)
const SEAL := Vector2(1838, 986)
const LINE := Vector2(0.99, -0.13)              ## 紙上一行字的方向

var _world: Node2D
var _ward: Sprite2D
var _mouth: Sprite2D
var _lids: Sprite2D                             ## 閉上的眼睛，眨眼時直接換上
var _page: Sprite2D
var _stamp: Sprite2D
var _far: Sprite2D
var _fist: Sprite2D
var _arm: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_world = Node2D.new()
	add_child(_world)
	_ward = plate(_world, "wake/ward")
	tune(_ward, {"nudge_count": 5, "nudge_at": [Vector4(1440, 640, 260, 220), Vector4(150, 330, 110, 520), Vector4(640, 520, 170, 420), Vector4(1586, 492, 70, 40), Vector4(330, 610, 150, 60)]})
	_mouth = plate(_world, "wake/nurse_talk", Vector2(1564, 440))
	_lids = plate(_world, "wake/nurse_shut", Vector2(1536, 346))
	_page = plate(_world, "wake/page", Vector2(1428, 950))
	sketch(_page, _paint_ink)
	_stamp = plate(_world, "wake/stamp", Vector2(384, 912), Vector2(445, 930))
	_far = plate(_world, "wake/nurse_far", Vector2(1636, 840), FAR_ELBOW)
	_far.scale = Vector2(0.70, 1.0)          # 前臂朝這邊抬，看起來比較短
	_fist = plate(_world, "wake/nurse_fist", Vector2(1440, 870), Vector2(1474, 962))
	_fist.scale = Vector2.ONE * 0.80
	_stamp.scale = Vector2.ONE * 0.74
	_arm = plate(_world, "wake/nurse_arm", Vector2(1160, 796), ELBOW)
	sketch(self, _paint_lids)


func _show(t: float) -> void:
	var down := smoothstep(4.0, 4.8, t)            # 她的視線跟著印章往下
	var turn := smoothstep(0.55, 0.0, t)
	var away := smoothstep(6.6, 7.0, t)
	_world.scale = Vector2.ONE * 1.06
	_world.position = Vector2(-70.0 - 40.0 * down + 60.0 * turn + 3.0 * sin(t * 0.7) - 6.0 * away, lerpf(-16.0, -126.0, down) + 2.0 * sin(t * 0.9))
	var tube := 1.0 - 0.012 * absf(sin(t * 40.0))
	var look := {"soft": 9.0 * turn + 7.0 * away, "tint": Vector3(0.80, 0.82, 0.80) * tube}
	for sprite: Sprite2D in [_ward, _mouth, _lids, _page, _stamp, _far, _fist, _arm]:
		tune(sprite, look)
	var says := mouth(t)
	_lids.visible = maxf(blink(t, 1.6), maxf(blink(t, 3.4), blink(t, 5.9))) > 0.9
	var chin := Vector2(-0.6, 3.0) * says
	tune(_ward, {"nudge_by": [Vector2(0.0, -2.4 * sin(t * 1.7)), Vector2(6.0 * sin(t * 0.8), 0.0), Vector2(5.0 * sin(t * 0.8 + 1.0), 0.0), chin, Vector2(0.0, -2.6 * sin(t * 1.2))]})
	_mouth.modulate.a = smoothstep(0.25, 0.6, says)
	_mouth.position = chin * 0.7

	_write(t)
	_press(t)


static func mouth(t: float) -> float:
	for span: Array in SPEAKS:
		if t >= span[0] and t <= span[1]:
			return absf(sin((t - span[0]) * 11.0 + 1.2 * sin(t * 4.3)))
	return 0.0


## 寫到這一行的哪裡（0～1）；提筆換下一行的時候 lift 是 1。
static func pen(t: float) -> Vector2:
	var turn := fposmod(t, 1.15) / 1.15
	return Vector2(minf(turn / 0.80, 1.0) * smoothstep(1.0, 0.86, turn), smoothstep(0.80, 0.86, turn) * smoothstep(1.0, 0.95, turn))


func _write(t: float) -> void:
	var busy := smoothstep(4.95, 4.7, t) + smoothstep(6.15, 6.4, t)
	var at := pen(t)
	var jot := Vector2(1.3 * sin(t * 31.0), 1.9 * sin(t * 43.0)) * (1.0 - at.y)
	var slide := smoothstep(TURN_PAGE - 0.18, TURN_PAGE, t) * smoothstep(TURN_PAGE + 0.75, TURN_PAGE + 0.35, t)
	_arm.position = ELBOW + (LINE * 22.0 * at.x + jot) * busy
	_arm.rotation = -0.010 * at.y * busy - 0.018 * smoothstep(4.75, 5.0, t) * smoothstep(TURN_PAGE, TURN_PAGE - 0.2, t) + 0.045 * slide
	# 蓋好的那張往她這邊推走，底下是下一張。
	var gone := smoothstep(TURN_PAGE, TURN_PAGE + 0.55, t)
	_page.position = Vector2(-250.0, 190.0) * gone * gone
	_page.rotation = -0.03 * gone
	_page.visible = gone < 1.0
	_page.self_modulate.a = 1.0 if gone > 0.0 else 0.0      # 還沒推走之前看的是底圖上那張，紙邊的墨線才在


## 另一隻手按著印章：提起來，蓋下去，壓一下。
func _press(t: float) -> void:
	var lift := smoothstep(STAMP - 0.75, STAMP - 0.25, t) * smoothstep(STAMP, STAMP - 0.09, t)
	lift += 0.75 * smoothstep(STAMP + 0.30, STAMP + 0.55, t)
	var thud := exp(-(t - STAMP) * 14.0) if t > STAMP else 0.0
	_far.rotation = -0.30 - 0.16 * lift + 0.012 * thud + 0.003 * sin(t * 1.7)
	_fist.position = _far.transform * (WRIST - FAR_ELBOW)
	_fist.rotation = _far.rotation * 0.55 + 0.02
	_stamp.position = _fist.position + KNOB + Vector2(0.0, 2.0 * thud)
	_stamp.rotation = 0.03 * lift
	if thud > 0.05:
		_world.position.y += 2.2 * thud * sin((t - STAMP) * 60.0)


## 紙上的字跟著筆長出來；章蓋過的地方留一個紅印。畫在那張紙上，紙推走就跟著走。
func _paint_ink(canvas: Node2D, t: float) -> void:
	var line := int(t / 1.15)
	for row in line + 1:
		var full := pen(t).x if row == line and pen(t).y <= 0.0 else 1.0
		var word := PackedVector2Array()
		for k in int(20.0 * minf(full, 1.0)) + 1:
			word.append(NIB + Vector2(-9.0 * (line - row), 6.0 * (row - line)) + LINE * 1.1 * k + Vector2(0.0, 1.5 * sin(k * 1.15 + row * 3.0) * sin(k * 0.47 + row) - 0.8 * pick(k, row)))
		if word.size() > 1:
			canvas.draw_polyline(word, Color(0.10, 0.10, 0.14, 0.75), 1.3, true)
	if t > STAMP:
		canvas.draw_set_transform(SEAL, -0.12, Vector2(1.0, 0.42))
		canvas.draw_arc(Vector2.ZERO, 25.0, 0.0, TAU, 40, Color(0.62, 0.10, 0.09, 0.80), 4.0, true)
		for bar: float in [-9.0, 0.0, 9.0]:
			canvas.draw_line(Vector2(-13, bar), Vector2(13, bar), Color(0.62, 0.10, 0.09, 0.62), 3.2, true)
		canvas.draw_set_transform(Vector2.ZERO)


func _paint_lids(canvas: Node2D, t: float) -> void:
	HerEyes.lids(canvas, smoothstep(0.0, 0.28, t) * (1.0 - blink(t, 4.35)) * smoothstep(7.0, 6.8, t))
