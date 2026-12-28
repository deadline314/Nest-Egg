extends FilmShot
## 鏡 7：巷子底往上看。屋頂上兩下槍火，她從左邊的屋簷衝出來，跳到右邊的屋頂；追的人只照到空的夜空，然後片名出來。
## 送件的人跳的是同一種縫：他手滑摔下去，她過去了。

const PICTURE := FRAME.x / 1792.0      ## 原稿寬 1792
const UP := Vector2(960, 420)          ## 正上方：雨和掉下來的東西都從這裡往四周散開
const SHOTS_AT := [0.55, 0.92]
const LEFT_EAVE := Vector2(688, 560)
const RIGHT_EAVE := Vector2(1232, 580)
## 她的三個姿勢：[圖, 左上角, 從第幾秒, 到第幾秒, 八個會動的地方, 整段時間裡各自慢慢移動多少]（座標是去背腳本印出來的那張 1200 寬的圖）。
## 會動的地方依序是：馬尾尾端、馬尾中段、外套下襬、鐵手、另一隻手、綁帶那隻腳、另一隻腳、頭；[中心 xy, 半徑 xy]。
const POSES := [
	["opening/s7_go", Vector2(75, 49), 1.70, 2.32,
		[Vector4(292, 135, 170, 120), Vector4(453, 102, 130, 90), Vector4(453, 419, 130, 90), Vector4(260, 373, 130, 130), Vector4(849, 362, 130, 90), Vector4(249, 951, 260, 230), Vector4(770, 623, 190, 170), Vector4(656, 136, 120, 100)],
		[Vector2(-20, -30), Vector2(-6, -14), Vector2(-16, -22), Vector2(30, 26), Vector2(-14, 26), Vector2(-14, 46), Vector2(44, -26), Vector2(6, 0)]],
	["opening/s7_over", Vector2(173, 83), 2.32, 2.88,
		[Vector4(260, 249, 170, 120), Vector4(373, 193, 130, 90), Vector4(407, 464, 130, 90), Vector4(940, 294, 150, 130), Vector4(271, 424, 130, 110), Vector4(736, 883, 300, 230), Vector4(238, 895, 170, 180), Vector4(600, 140, 110, 90)],
		[Vector2(-10, -60), Vector2(0, -26), Vector2(-14, -40), Vector2(10, 64), Vector2(-24, -44), Vector2(56, 30), Vector2(-10, -64), Vector2(8, 6)]],
	["opening/s7_land", Vector2(176, 30), 2.88, 3.66,
		[Vector4(271, 170, 170, 120), Vector4(385, 102, 130, 90), Vector4(385, 373, 130, 90), Vector4(220, 419, 130, 130), Vector4(849, 509, 130, 110), Vector4(396, 929, 260, 230), Vector4(1030, 883, 200, 170), Vector4(634, 113, 120, 100)],
		[Vector2(-10, 40), Vector2(0, 20), Vector2(0, 24), Vector2(50, 20), Vector2(-40, -20), Vector2(70, -20), Vector2(0, 0), Vector2(20, 0)]],
]
const HIPS := [Vector2(600, 407), Vector2(600, 407), Vector2(498, 396)]      ## 三張圖的骨盆：接圖時對齊的地方
const CARRY := 70.0                    ## 換圖前後，手腳最多往另一張的位置帶多遠
const SMEAR := 0.07                    ## 換姿勢那一兩格手腳往外拉出殘影
const STEP := Vector2(1236, 588)        ## 前腳踩到右邊牆頂的地方
const SWAP := 0.12                     ## 帶過去、帶回來各花幾秒
## 骨盆的路線：[秒, x, y, 大小, 轉多少]。左邊屋簷後面衝出來，2.04 秒蹬牆頂，2.88 秒前腳踩到右邊牆頂，再跨進屋頂。
const PATH := [
	[1.70, 500.0, 452.0, 0.33, 0.08], [1.88, 640.0, 395.0, 0.34, 0.02], [2.04, 803.0, 372.0, 0.36, -0.05], [2.32, 910.0, 306.0, 0.41, -0.09],
	[2.60, 970.0, 296.0, 0.445, -0.03], [2.88, 1010.0, 372.0, 0.40, 0.0], [3.04, 1030.0, 392.0, 0.40, 0.06], [3.20, 1110.0, 372.0, 0.39, 0.10], [3.66, 1720.0, 352.0, 0.37, 0.12]]
const SEARCH := [3.25, 4.0]            ## 追的人的手電筒
const NIGHT := Vector3(0.40, 0.46, 0.66)      ## 天空在她後面，人偏暗
const TITLE := 4.0
const NAME := "res://art/title/name.png"             ## 跟主選單同一份
const NAME_WIDTH := 1086.0
const DROPS := [[1.52, 0], [1.60, 0], [1.71, 0], [1.90, 0], [1.97, 0], [2.88, 1], [2.93, 1], [2.99, 1], [3.10, 1], [3.24, 1]]   ## [什麼時候掉, 哪一邊]

var _sky: Sprite2D
var _flash: Sprite2D
var _rin: Array[Sprite2D] = []
var _walls: Sprite2D
var _name: Texture2D


func _build() -> void:
	fade_out = false
	_sky = plate(self, "opening/s7_gap", Vector2.ZERO, UP / PICTURE)
	_flash = lamp(self, Vector2(640, 470), Vector2(620, 420), Color(1.0, 0.70, 0.38))
	glowing_sketch(self, _paint_search)
	for i in POSES.size():
		var body := plate(self, POSES[i][0], POSES[i][1], HIPS[i])
		var origin: Vector2 = POSES[i][1]
		tune(body, {"nudge_count": 8, "nudge_at": (POSES[i][4] as Array).map(func(part: Vector4) -> Vector4: return part - Vector4(origin.x, origin.y, 0, 0))})
		if body.texture != null:
			tune(body, {"blur_centre": (HIPS[i] - origin) / body.texture.get_size()})
		_rin.append(body)
	_walls = plate(self, "opening/s7_walls", Vector2.ZERO, UP / PICTURE)
	tune(_walls, {"lit": Vector4(LEFT_EAVE.x / PICTURE, 440, 260, 420)})
	sketch(self, _paint_falling)
	sketch(self, _paint_splash)
	sketch(self, _paint_rain)
	_name = _load_name(NAME)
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


## 第 t 秒骨盆在哪裡：x、y、大小、轉多少。各點之間速度連續。
static func body_at(t: float) -> Vector4:
	var last := PATH.size() - 1
	var i := 0
	while i < last - 1 and t >= PATH[i + 1][0]:
		i += 1
	var at := func(k: int) -> Vector4: return Vector4(PATH[k][1], PATH[k][2], PATH[k][3], PATH[k][4])
	var before := maxi(i - 1, 0)
	var after := mini(i + 2, last)
	var from: float = PATH[i][0]
	var span: float = PATH[i + 1][0] - from
	return at.call(i).cubic_interpolate_in_time(at.call(i + 1), at.call(before), at.call(after), clampf((t - from) / span, 0.0, 1.0),
		span, PATH[before][0] - from if before < i else -span, PATH[after][0] - from if after > i + 1 else span * 2.0)


## 第 pose 張圖上，第 part 個地方現在要推多少：自己慢慢動，換圖前往下一張帶、換圖後從上一張帶回來，頭髮和衣服再跟著風。
static func limb(pose: int, part: int, t: float) -> Vector2:
	var from: float = POSES[pose][2]
	var to: float = POSES[pose][3]
	var push: Vector2 = POSES[pose][5][part] * smoothstep(from, to, t)
	if pose + 1 < POSES.size():
		push += _toward(pose, pose + 1, part) * smoothstep(to - SWAP, to, t)
	if pose > 0:
		push += _toward(pose, pose - 1, part) * smoothstep(from + SWAP, from, t)
	if part < 3:
		var wind := t * 15.0 + part * 0.9
		push += Vector2(5.0 * sin(wind), 13.0 * sin(wind + 0.4)) * (1.0 - 0.3 * part)
	return push


static func _limbs(pose: int, t: float) -> Array:
	return range(8).map(func(part: int) -> Vector2: return limb(pose, part, t))


static func _toward(pose: int, other: int, part: int) -> Vector2:
	var here: Vector4 = POSES[pose][4][part]
	var there: Vector4 = POSES[other][4][part]
	return ((Vector2(there.x, there.y) - HIPS[other]) - (Vector2(here.x, here.y) - HIPS[pose])).limit_length(CARRY)


func _show(t: float) -> void:
	var push := 1.03 + 0.035 * smoothstep(0.0, seconds, t)
	for layer: Sprite2D in [_sky, _walls]:
		layer.position = UP
		layer.scale = Vector2.ONE * PICTURE * push
	var flash := flash_at(t)
	_flash.modulate.a = 0.30 * flash
	tune(_walls, {"lit_color": Vector3.ONE + Vector3(3.6, 2.4, 1.3) * flash})
	var body := body_at(t)
	var give := smoothstep(2.88, 2.99, t) * smoothstep(3.2, 3.03, t)      # 落地那一下身體往下沉，腳留在原地
	for i in _rin.size():
		_rin[i].visible = t >= POSES[i][2] and t < POSES[i][3]
		if not _rin[i].visible:
			continue
		_rin[i].position = UP + (Vector2(body.x, body.y + 26.0 * give) - UP) * push
		_rin[i].scale = Vector2(1.0 + 0.03 * give, 1.0 - 0.09 * give) * body.z * push
		_rin[i].rotation = body.w
		tune(_rin[i], {"tint": NIGHT + Vector3(0.5, 0.32, 0.16) * flash, "nudge_by": _limbs(i, t),
			"blur": SMEAR * exp(-24.0 * minf(absf(t - POSES[1][2]), absf(t - POSES[1][3])))})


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


## 踩到牆頂積水的那一下：水往外、往下濺開。
func _paint_splash(canvas: Node2D, t: float) -> void:
	for i in 16:
		var age := (t - 2.89) / lerpf(0.22, 0.42, pick(i, 41))
		if age <= 0.0 or age >= 1.0:
			continue
		var way := Vector2.from_angle(lerpf(-2.9, 2.6, pick(i, 42)) + PI * 0.5) * lerpf(50.0, 150.0, pick(i, 43))
		var at := STEP + Vector2(lerpf(-60.0, 26.0, pick(i, 44)), 0.0) + way * (0.5 + 0.9 * (1.0 - pow(1.0 - age, 2.0))) + Vector2(0.0, 90.0 * age * age)
		canvas.draw_line(at, at - way * 0.16 * (1.0 - age), Color(0.70, 0.80, 0.94, 0.42 * (1.0 - age)), lerpf(1.6, 3.4, pick(i, 45)), true)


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


## 片名由上往下被天光照亮。
func _paint_name(canvas: Node2D, t: float) -> void:
	if _name == null or t < TITLE:
		return
	const STRIPS := 24
	var size := _name.get_size() * (NAME_WIDTH / _name.get_width())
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
