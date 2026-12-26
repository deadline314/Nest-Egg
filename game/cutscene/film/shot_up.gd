extends FilmShot
## 鏡 7：巷子底往上看。屋頂上兩下槍火，她從左邊的屋簷衝出來，跳到右邊的屋頂；追的人只照到空的夜空，然後片名出來。
## 送件的人跳的是同一種縫：他手滑摔下去，她過去了。

const PICTURE := FRAME.x / 1792.0      ## 原稿寬 1792
const UP := Vector2(960, 420)          ## 正上方：雨和掉下來的東西都從這裡往四周散開
const SHOTS_AT := [0.55, 0.92]
const LEFT_EAVE := Vector2(688, 560)
const RIGHT_EAVE := Vector2(1232, 580)
const GO := 1.9
const FLIGHT := 1.0
const FROM := 450.0                    ## 起跳前、落地後整個人都在屋簷後面
const TO := 1535.0
const SLOWEST := 0.72                  ## 跳到最高的時候慢下來多少
const SEARCH := [3.25, 4.0]            ## 追的人的手電筒
const TITLE := 4.0
const WINDOW := 5.75                   ## 片名都亮了，那扇窗才亮
const NAME := "res://art/title/name.png"             ## 跟主選單同一份
const NAME_WINDOW := "res://art/title/name_window.png"
const DROPS := [[1.52, 0], [1.60, 0], [1.71, 0], [1.90, 0], [1.97, 0], [2.88, 1], [2.93, 1], [2.99, 1], [3.10, 1], [3.24, 1]]   ## [什麼時候掉, 哪一邊]
## 馬尾三段、外套下襬、往後甩的手（她那張圖的座標）：中心 xy、半徑 xy。
const LOOSE := [Vector4(110, 170, 110, 90), Vector4(200, 110, 110, 90), Vector4(285, 70, 80, 60), Vector4(265, 350, 90, 70), Vector4(125, 385, 80, 90)]

var _sky: Sprite2D
var _flash: Sprite2D
var _rin: Sprite2D
var _walls: Sprite2D
var _name: Texture2D
var _name_window: Texture2D


func _build() -> void:
	fade_out = false
	_sky = plate(self, "opening/s7_gap", Vector2.ZERO, UP / PICTURE)
	_flash = lamp(self, Vector2(640, 470), Vector2(620, 420), Color(1.0, 0.70, 0.38))
	glowing_sketch(self, _paint_search)
	_rin = plate(self, "opening/s7_leap", Vector2.ZERO, Vector2(400, 380))
	tune(_rin, {"nudge_count": LOOSE.size(), "nudge_at": LOOSE})
	_walls = plate(self, "opening/s7_walls", Vector2.ZERO, UP / PICTURE)
	tune(_walls, {"lit": Vector4(LEFT_EAVE.x / PICTURE, 440, 260, 420)})
	sketch(self, _paint_falling)
	sketch(self, _paint_rain)
	_name = _load_name(NAME)
	_name_window = _load_name(NAME_WINDOW)
	sketch(self, _paint_name)


func _load_name(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	push_error("[Film] 找不到片名 %s，這裡不畫" % path)
	return null


static func flash_at(t: float) -> float:
	var flash := 0.0
	for shot: float in SHOTS_AT:
		if t >= shot:
			flash += exp(-(t - shot) * 20.0)
	return minf(flash, 1.0)


## 她跳到哪裡了：0＝左邊屋頂，1＝右邊屋頂。兩頭快、最高點慢。
static func across(t: float) -> float:
	var u := clampf((t - GO) / FLIGHT, 0.0, 1.0)
	return u + SLOWEST * sin(TAU * u) / TAU


func _show(t: float) -> void:
	var push := 1.03 + 0.035 * smoothstep(0.0, seconds, t)
	for layer: Sprite2D in [_sky, _walls]:
		layer.position = UP
		layer.scale = Vector2.ONE * PICTURE * push
	var flash := flash_at(t)
	_flash.modulate.a = 0.30 * flash
	tune(_walls, {"lit_color": Vector3.ONE + Vector3(3.6, 2.4, 1.3) * flash})
	var way := across(t)
	_rin.visible = way > 0.0 and way < 1.0
	_rin.position = UP + (Vector2(lerpf(FROM, TO, way), 575.0 - 4.0 * 105.0 * way * (1.0 - way)) - UP) * push
	_rin.scale = Vector2.ONE * 0.49 * push
	_rin.rotation = lerpf(-0.13, 0.15, way)
	var wind := t * 9.0
	tune(_rin, {"tint": Vector3(0.085, 0.115, 0.23), "nudge_by": [
		Vector2(6.0 * sin(wind - 1.6), 20.0 * sin(wind - 1.2)),
		Vector2(4.0 * sin(wind - 0.7), 11.0 * sin(wind - 0.5)),
		Vector2(0.0, 4.0 * sin(wind)),
		Vector2(5.0 * sin(wind * 0.8 + 1.0), 8.0 * sin(wind * 0.8)),
		Vector2(10.0 * (way - 0.5), -16.0 * (way - 0.5))]})


## 追的人跑到屋簷邊，手電筒掃過夜空，沒照到人就關掉。
func _paint_search(canvas: Node2D, t: float) -> void:
	var on := smoothstep(SEARCH[0], SEARCH[0] + 0.05, t) * smoothstep(SEARCH[1], SEARCH[1] - 0.05, t)
	if on <= 0.0:
		return
	var turn := smoothstep(SEARCH[0], SEARCH[1] - 0.1, t)
	var angle := lerpf(0.35, -0.85, turn) + 0.03 * sin(t * 19.0)
	beam(canvas, Vector2(560, 610), angle, 1250.0, 0.085, Color(0.72, 0.84, 1.0, 0.16 * on))
	beam(canvas, Vector2(560, 610), angle, 700.0, 0.045, Color(0.86, 0.93, 1.0, 0.14 * on))


## 屋簷掉下來的碎石和水：往鏡頭這邊掉，越來越大、往外散。
func _paint_falling(canvas: Node2D, t: float) -> void:
	for i in DROPS.size():
		for piece in 3:
			var age: float = t - DROPS[i][0] - 0.035 * piece
			if age <= 0.0:
				continue
			var gone := 0.55 * age * age * 1.9       # 掉了多少：1＝到鏡頭
			if gone >= 0.93:
				continue
			var salt := i * 3 + piece
			var eave: Vector2 = LEFT_EAVE if DROPS[i][1] == 0 else RIGHT_EAVE
			eave += Vector2(lerpf(-14.0, 30.0, pick(salt, 1)) * (1.0 if DROPS[i][1] == 0 else -1.0), lerpf(-120.0, 90.0, pick(salt, 2)))
			var near := 1.0 / (1.0 - gone)
			var at := UP + (eave - UP) * near + Vector2(lerpf(-30.0, 30.0, pick(salt, 3)), lerpf(0.0, 40.0, pick(salt, 4))) * age
			var size := lerpf(3.0, 7.5, pick(salt, 5)) * near
			var show := minf(age * 12.0, 1.0) * smoothstep(0.93, 0.8, gone)
			if DROPS[i][1] == 1 and piece == 2:      # 水
				canvas.draw_line(at, at + (at - UP) * 0.05 * near, Color(0.66, 0.78, 0.92, 0.5 * show), minf(1.2 * near, 5.0), true)
				continue
			var shape := PackedVector2Array()
			for corner in 6:
				shape.append(at + Vector2.from_angle(corner * TAU / 6.0 + age * lerpf(-7.0, 7.0, pick(salt, 6))) * size * lerpf(0.62, 1.15, pick(salt * 7 + corner, 8)))
			canvas.draw_colored_polygon(shape, Color(0.012, 0.016, 0.026, show))
			canvas.draw_colored_polygon(PackedVector2Array([shape[0], shape[1], shape[2], at]), Color(0.034, 0.046, 0.074, show))


## 雨從正上方掉下來，往四周散開；槍火那一下，靠左邊的雨會亮。
func _paint_rain(canvas: Node2D, t: float) -> void:
	var flash := flash_at(t)
	for i in 230:
		var life := lerpf(0.5, 1.1, pick(i, 1))
		var turn := t / life + pick(i, 2)
		var at := i + int(floorf(turn)) * 409
		var age := fposmod(turn, 1.0)
		var way := Vector2.from_angle(pick(at, 3) * TAU)
		var reach := 50.0 * exp(age * 3.4)
		var from := UP + way * reach
		var warm := flash * smoothstep(520.0, 80.0, from.distance_to(Vector2(700, 460)))
		canvas.draw_line(from, UP + way * reach * lerpf(1.10, 1.24, pick(i, 4)), Color(0.66, 0.78, 0.92, 0.20 * smoothstep(0.1, 0.8, age)).lerp(Color(1.0, 0.80, 0.54, 0.8), warm), 0.8 + age * age * 2.4, true)


## 片名由上往下被天光照亮；都亮了，那扇窗閃兩下才亮起來。
func _paint_name(canvas: Node2D, t: float) -> void:
	if _name == null or t < TITLE:
		return
	const STRIPS := 24
	var size := _name.get_size()
	var corner := Vector2((FRAME.x - size.x) * 0.5, 415.0 - 6.0 * smoothstep(TITLE, seconds, t))
	var front := lerpf(-0.36, 1.0, smoothstep(TITLE, TITLE + 1.5, t))
	for strip in STRIPS:
		var top := float(strip) / STRIPS
		var low := float(strip + 1) / STRIPS
		var high_ink := Color(1, 1, 1, clampf((front - top) / 0.35 + 1.0, 0.0, 1.0))
		var low_ink := Color(1, 1, 1, clampf((front - low) / 0.35 + 1.0, 0.0, 1.0))
		canvas.draw_polygon(
			PackedVector2Array([corner + Vector2(0, top * size.y), corner + Vector2(size.x, top * size.y), corner + Vector2(size.x, low * size.y), corner + Vector2(0, low * size.y)]),
			PackedColorArray([high_ink, high_ink, low_ink, low_ink]),
			PackedVector2Array([Vector2(0, top), Vector2(1, top), Vector2(1, low), Vector2(0, low)]), _name)
	var since := t - WINDOW
	if _name_window == null or since < 0.0:
		return
	var lit := 1.0 if since > 0.42 or since < 0.06 or (since > 0.20 and since < 0.28) else 0.12
	canvas.draw_texture(_name_window, corner, Color(1, 1, 1, lit * (0.96 + 0.04 * sin(t * 13.0))))
