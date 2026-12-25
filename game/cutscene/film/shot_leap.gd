extends FilmShot
## 鏡 2-2：他跳過兩棟樓之間那條很寬的巷子。收帳人追到屋頂邊，開了兩槍。

const EDGE := Vector2(905, 520)      ## 起跳的屋簷（s2_bg 的座標）
const LAND := Vector2(1240, 506)     ## 對面的屋簷
const SHORT := Vector2(-82.0, 34.0)   ## 到對面時身體在屋簷的哪裡：只有手碰得到
const JUMP := 0.12                   ## 第幾秒離地
const FLIGHT := 2.7                  ## 在空中多久：看得清楚他差了一點
const HIGH := 120.0
const SHOTS_AT := [1.15, 1.75]
const TORCH := Color(0.86, 0.93, 1.0)
const CELL := Vector2(420, 440)

var _camera: Node2D
var _roof: Sprite2D
var _man: Sprite2D
var _men: Array[Sprite2D] = []


func _build() -> void:
	fade_in = false
	fade_out = false
	_camera = Node2D.new()
	add_child(_camera)
	_roof = plate(_camera, "opening/s2_bg")
	for art: String in ["opening/s2_gunner", "opening/s2_brute"]:
		var sprite := plate(_camera, art)
		sprite.region_enabled = true
		sprite.offset = Vector2(-CELL.x * 0.5, -CELL.y + 24.0)
		sprite.scale = Vector2.ONE * 0.31
		tune(sprite, {"tint": Vector3(0.22, 0.27, 0.36)})
		_men.append(sprite)
	_man = plate(_camera, "opening/s2_leap", Vector2.ZERO, Vector2(784, 528))
	glowing_sketch(_camera, _paint_light)
	sketch(_camera, func(canvas: Node2D, t: float) -> void:
		rain(canvas, t * 0.55, 260, 0.1, Color(0.6, 0.72, 0.86, 0.32))
		rain(canvas, t * 0.55, 90, 0.7, Color(0.68, 0.80, 0.94, 0.32), 20)
		near_drops(canvas, t * 0.55, 4, Color(0.72, 0.82, 0.94, 0.16)))


func _flight(t: float) -> Vector2:
	var along := (t - JUMP) / FLIGHT
	if along <= 0.0:
		return EDGE + Vector2((t - JUMP) * 300.0, -70.0)
	return EDGE.lerp(LAND + SHORT, along) + Vector2(0.0, -70.0 - HIGH * 4.0 * along * (1.0 - along) * (1.0 if along < 0.5 else 1.0 - 0.35 * (along - 0.5)) + 70.0 * smoothstep(0.55, 1.0, along))


func _man_at(index: int, t: float) -> Vector2:
	var stop := EDGE.x - 60.0 - index * 105.0
	return Vector2(stop - 420.0 * (1.0 - smoothstep(-1.2, 1.25 + index * 0.25, t)), EDGE.y + 16.0 + 14.0 * index)


func _show(t: float) -> void:
	var push := smoothstep(0.0, seconds, t)
	var zoom := lerpf(1.35, 1.85, push)
	var focus := Vector2(lerpf(850.0, 1090.0, push), lerpf(470.0, 500.0, push))
	_camera.scale = Vector2.ONE * zoom
	_camera.position = (FRAME * 0.5 - focus * zoom).clamp(FRAME - FRAME * zoom, Vector2.ZERO)
	for shot: float in SHOTS_AT:
		if t > shot:
			_camera.position += Vector2(sin((t - shot) * 90.0), cos((t - shot) * 70.0)) * 7.0 * exp(-(t - shot) * 14.0)
	for i in _men.size():
		var running := 1.0 - smoothstep(0.95 + i * 0.25, 1.25 + i * 0.25, t)
		var frame := int(fposmod((t if running > 0.0 else 1.25) / 0.52 + i * 0.37, 1.0) * 12.0)
		_men[i].region_rect = Rect2(Vector2(frame % 6, frame / 6) * CELL, CELL)
		_men[i].position = _man_at(i, t)
	_man.position = _flight(t)
	_man.scale = Vector2.ONE * 0.185
	_man.rotation = lerpf(-0.16, 0.30, smoothstep(JUMP, JUMP + FLIGHT, t))
	tune(_man, {"tint": Vector3(0.66, 0.74, 0.86)})


func _paint_light(canvas: Node2D, t: float) -> void:
	for i in 2:
		var hand := _man_at(i, t) + Vector2(23.0, -81.0)
		beam(canvas, hand, (_flight(t) - hand).angle() + 0.10 * sin(t * 5.0 + i * 2.0), 760.0, 0.12, Color(TORCH, 0.40))
		glow(canvas, hand, 9.0, Color(TORCH, 1.0))
		glow(canvas, hand, 40.0, Color(TORCH, 0.22))
	for shot: float in SHOTS_AT:
		var age := t - shot
		if age >= 0.0 and age < 0.09:
			var hand := _man_at(0, t) + Vector2(26.0, -84.0)
			var way := (_flight(t) - hand).normalized()
			glow(canvas, hand + way * 12.0, 26.0, Color(1.0, 0.78, 0.46, 1.0))
			glow(canvas, hand, 170.0, Color(1.0, 0.62, 0.28, 0.35))
			canvas.draw_line(hand + way * 60.0, hand + way * 900.0, Color(1.0, 0.85, 0.6, 0.5), 1.6, true)
