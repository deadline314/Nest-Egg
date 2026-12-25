extends FilmShot
## 第一次死掉，鏡 3、4：她躺在貨車裡，後門開著，街往後退。灰衣服的人背對她坐著，把腿上的灰布撕下一角。

const HerEyes := preload("res://game/cutscene/film/her_eyes.gd")
const DOOR := Vector2(634, 246)                 ## 街道那張圖擺在哪裡
const VANISH := Vector2(975, 560)
const SPEED := 0.0032                           ## 每秒退多深（單位同 film_recede.gdshader）
const LAMPS := [0.2, 2.1, 4.0, 5.9, 7.8]          ## 路燈經過車尾的時間
const BUMPS := [1.7, 3.6, 6.3]
const RIPS := [4.35, 4.62, 4.95]                 ## 撕三下才斷；wake.py 對著這幾個時間
const SODIUM := Color(1.0, 0.66, 0.34)
const COLD := Vector3(0.24, 0.28, 0.36)
const SEAT := Vector2(420, 1500)                ## 他坐著晃的中心（他那張圖的原稿座標）

var _world: Node2D
var _street: Sprite2D
var _truck: Sprite2D
var _man: Node2D
var _body: Sprite2D
var _cloth: Sprite2D
var _corner: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_world = Node2D.new()
	add_child(_world)
	_street = Sprite2D.new()
	_street.centered = false
	_street.position = DOOR
	_street.texture = load_art("wake/street")
	var look := ShaderMaterial.new()
	look.shader = preload("res://game/cutscene/film/film_recede.gdshader")
	_street.material = look
	_world.add_child(_street)
	glowing_sketch(_world, _paint_lamps)
	_truck = plate(_world, "wake/truck", Vector2.ZERO, Vector2(960, 700))
	tune(_truck, {"nudge_count": 3, "nudge_at": [Vector4(1330, 560, 110, 330), Vector4(1290, 380, 90, 200), Vector4(1560, 880, 200, 90)]})
	_man = Node2D.new()
	_world.add_child(_man)
	_cloth = plate(_man, "wake/cloth", Vector2.ZERO, Vector2(30, 40))
	_corner = plate(_man, "wake/cloth", Vector2.ZERO, Vector2(30, 40))
	_body = plate(_man, "wake/man", Vector2(0, 360) - SEAT)
	tune(_body, {"nudge_count": 4, "nudge_at": [Vector4(560, 110, 190, 190), Vector4(730, 560, 130, 190), Vector4(600, 330, 260, 200), Vector4(330, 420, 260, 330)]})
	sketch(self, _paint_lids)


func _show(t: float) -> void:
	var bump := 0.0
	for at: float in BUMPS:
		if t > at:
			bump += sin((t - at) * 23.0) * exp(-(t - at) * 6.0)
	var roll := sin(t * 1.3) + 0.5 * sin(t * 2.9 + 1.0)
	_world.scale = Vector2.ONE * 1.05
	_world.rotation = 0.004 * roll + 0.003 * bump
	_world.position = Vector2(-48.0 + 3.0 * roll, -30.0 + 1.6 * sin(t * 17.0) + 9.0 * bump)
	tune(_street, {"travel": t * SPEED, "tint": Vector3(1.5, 1.5, 1.55)})

	var shine := 0.0
	var row := 700.0
	for at: float in LAMPS:
		var since := t - at
		if since > -0.2 and since < 1.5:
			var here := smoothstep(-0.2, 0.12, since) * smoothstep(1.4, 0.2, since)
			if here > shine:
				shine = here
				row = lerpf(690.0, 1260.0, smoothstep(-0.1, 1.2, since))
	var warm := Vector3(SODIUM.r, SODIUM.g, SODIUM.b)
	var flap := sin(t * 2.6) + 0.6 * sin(t * 4.7 + 0.8)
	tune(_truck, {"tint": Vector3.ONE * (0.95 + 0.25 * shine), "nudge_by": [Vector2(9.0 * flap, 0.0), Vector2(5.0 * sin(t * 3.1), 0.0), Vector2(0.0, 2.5 * bump)],
		"lit": Vector4(930, 640, 760, 520), "lit_color": Vector3.ONE * 0.95 + warm * 1.5 * shine, "sweep": Vector3(row + 200.0, 230.0, 0.75 * shine), "sweep_color": Vector3.ONE * 0.9 + warm * 1.9})

	var tug := 0.0
	for at: float in RIPS:
		if t > at - 0.10:
			tug += smoothstep(at - 0.10, at, t) * exp(-maxf(t - at, 0.0) * 7.0)
	var look := smoothstep(3.0, 3.7, t) * smoothstep(7.4, 6.6, t)
	var breath := sin(t * 1.6)
	_man.scale = Vector2.ONE * 0.62
	_man.position = Vector2(-6.0, 128.0) + SEAT * 0.62 + Vector2(1.5 * roll, -2.5 * bump)
	_man.rotation = 0.010 * roll + 0.006 * bump
	var cool := COLD + warm * 0.20 * shine
	tune(_body, {"tint": cool, "nudge_by": [Vector2(6.0 * look, 12.0 * look + 1.5 * breath), Vector2(16.0, -9.0) * tug, Vector2(6.0 * tug, -3.0 * breath - 6.0 * tug), Vector2(0.0, -2.0 * breath)],
		"lit": Vector4(700, 300, 300, 520), "lit_color": cool + warm * 0.38 * shine})
	_hold_cloth(t, tug, cool)


## 兩隻手拉著布的兩邊，撕三下，一角斷下來，收進懷裡。
func _hold_cloth(t: float, tug: float, light: Vector3) -> void:
	var torn := 0.0
	for at: float in RIPS:
		torn += smoothstep(at - 0.03, at + 0.08, t) / RIPS.size()
	var keep := smoothstep(5.7, 6.9, t)
	_cloth.position = Vector2(700, 978) - SEAT + Vector2(-4.0 * tug, 3.0 * sin(t * 1.9))
	_cloth.rotation = 0.42 + 0.03 * sin(t * 1.4) + 0.05 * tug
	_cloth.scale = Vector2(0.62, 0.72)
	_corner.position = Vector2(800, 1010) - SEAT + Vector2(30.0, -16.0) * torn + Vector2(9.0, -10.0) * tug + Vector2(-190.0, 30.0) * keep
	_corner.rotation = 0.52 + 0.30 * torn + 0.12 * tug - 0.5 * keep
	_corner.scale = Vector2(0.36, 0.50)
	tune(_cloth, {"tint": light * 0.95})
	tune(_corner, {"tint": light * 1.08})


## 路燈從車尾冒出來，越退越遠；路面是濕的，下面跟著一條倒影。
func _paint_lamps(canvas: Node2D, t: float) -> void:
	for at: float in LAMPS:
		var since := t - at
		if since < 0.0 or since > 7.0:
			continue
		var size := 1.0 / (0.0026 + since * SPEED)
		var seen := smoothstep(0.0, 0.12, since) * smoothstep(7.0, 3.0, since)
		var where := VANISH + Vector2(-0.62, -0.72) * size
		glow(canvas, where, 0.42 * size, Color(SODIUM, 0.20 * seen))
		canvas.draw_circle(where, 0.020 * size, Color(1.0, 0.86, 0.62, 0.70 * seen), true, -1.0, true)
		canvas.draw_set_transform(VANISH + Vector2(-0.36, 0.40) * size, 0.0, Vector2(0.20, 1.0))
		glow(canvas, Vector2.ZERO, 0.30 * size, Color(SODIUM, 0.22 * seen))
		canvas.draw_set_transform(Vector2.ZERO)


func _paint_lids(canvas: Node2D, t: float) -> void:
	var open := 0.80 * smoothstep(0.15, 1.3, t) * (1.0 - 0.75 * blink(t * 0.6, 1.25)) - 0.10 * smoothstep(5.0, 6.8, t)
	HerEyes.lids(canvas, maxf(open * smoothstep(8.0, 7.1, t), 0.0))
