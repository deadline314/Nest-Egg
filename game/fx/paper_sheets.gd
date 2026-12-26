class_name PaperSheets
extends MultiMeshInstance2D
## 會彎的紙（NE-651）：從帳本抽出來、飄著、飛出去、打到牆、落地，從頭到尾是同一張紙。
## 一關一個，全部的紙一次畫完，照場景的光。子彈的判定跟著紙的外形；浮著和飛著的打得掉。

enum State { OFF, OUT, HOVER, BACK, FLY, STUCK, FALL, REST }

const SHADER := preload("res://game/fx/paper_sheet.gdshader")
const ART := "res://art/projectiles/paper_sheets.png"
const GROUP := &"paper_sheets"
const CAPACITY := 40
## 一格圖在遊戲裡多大；每一種紙在格子裡實際多大（像素）。和著色器的 size 一致。
const CELL := Vector2(17.0, 11.6875)
const SIZES: Array[Vector2] = [Vector2(15.7, 10.4), Vector2(15.9, 6.9), Vector2(15.7, 10.4), Vector2(15.7, 10.4), Vector2(15.7, 10.4)]
const COLUMNS := 10
const ROWS := 3
const STRIDE := 16
## 抽出來要多久、收回去要多久（秒）。
const OUT_TIME := 0.42
const BACK_TIME := 0.3
## 落地後留幾秒、淡出幾秒；多快的人從多近走過會掀起來。
const REST_TIME := 6.0
const FADE_TIME := 0.8
const PASSING := Vector2(15.0, 70.0)
## 判定比看到的紙小一圈；側過去的紙最窄到多少（半徑，像素）。
const HIT_SHARE := 0.7
const THINNEST := 1.0
const FLOOR_REACH := 420.0
## 躺在地上時往後倒多少（弧度）：看得到一點正面，不是一條線。
const LYING := 1.18


class Sheet:
	extends RefCounted
	var pool: PaperSheets
	var state := State.OFF
	var time := 0.0
	var at := Vector2.ZERO
	var velocity := Vector2.ZERO
	var from := Vector2.ZERO
	var goal := Vector2.ZERO
	var grow := 1.0
	## 平面上轉多少、左右翻、前後翻，和它們的速度。
	var turn := Vector3.ZERO
	var spin := Vector3.ZERO
	var bend := 0.0
	var bend_to := 0.0
	var curl := 0.0
	var flap := 0.0
	var beat := 0.0
	## 這張紙自己的脾氣：快慢、相位、哪一種。
	var pace := 1.0
	var phase := 0.0
	var kind := 0
	var tear := 0
	var tear_at := 0.5
	var fade := 1.0
	var floor_y := INF
	var shot: Projectile
	var box: Hurtbox
	## 浮著的時候被打掉：通知帳本少一張。
	var on_broken := Callable()

	## 從 along 看過去有多寬（一半，像素）：紙側過去、彎起來就變窄。
	func half_across(along: Vector2) -> float:
		var half := half_size()
		var across := along.orthogonal()
		var right := Vector2.from_angle(turn.x)
		return absf(across.dot(right)) * half.x + absf(across.dot(right.orthogonal())) * half.y

	func half_size() -> Vector2:
		var size := SIZES[kind] * grow
		var k := maxf(absf(bend), 0.02) * 0.5
		var flat := size.x * sin(minf(k, PI * 0.5)) / k
		var deep := size.x * (1.0 - cos(minf(k, PI))) / (2.0 * k)
		return Vector2(absf(cos(turn.y)) * flat + absf(sin(turn.y)) * deep, absf(cos(turn.z)) * size.y + absf(sin(turn.z)) * deep) * 0.5

	func half_height() -> float:
		var half := half_size()
		return absf(sin(turn.x)) * half.x + absf(cos(turn.x)) * half.y

	func is_live() -> bool:
		return state in [State.OUT, State.HOVER, State.FLY]

	## 子彈結束了（撞到牆、打到人、時間到）。normal 是撞到的面朝哪邊，沒撞到是 ZERO。
	func leave(normal: Vector2) -> void:
		shot = null
		if state == State.FLY:
			pool._land_on(self, normal)


## 下一發紙頁子彈就是這一張（帳本先指定，再開火）。
var offered: Sheet

var _sheets: Array[Sheet] = []
var _buffer := PackedFloat32Array()
var _next := 0
var _rng := RandomNumberGenerator.new()
var _time := 0.0

static var _material: ShaderMaterial
static var _mesh_shape: ArrayMesh


## 這一關的紙；還沒有關卡時回傳 null。
static func here() -> PaperSheets:
	var container := ProjectilePool.container()
	if container == null or not container.is_inside_tree():
		return null
	var found := container.get_parent().get_node_or_null(^"PaperSheets") as PaperSheets
	if found == null:
		found = PaperSheets.new()
		found.name = "PaperSheets"
		container.get_parent().add_child(found)
	return found


func _init() -> void:
	z_index = WorldLayers.PROJECTILES
	top_level = true
	_rng.seed = 651
	_buffer.resize(CAPACITY * STRIDE)
	for i in CAPACITY:
		var sheet := Sheet.new()
		sheet.pool = self
		_sheets.append(sheet)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = _shape()
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = 0
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.set_shader_parameter(&"size", CELL)
		if ResourceLoader.exists(ART):
			_material.set_shader_parameter(&"sheets", load(ART))
		else:
			push_error("[PaperSheets] 紙的圖遺失：%s；改畫白紙" % ART)
	material = _material
	set_physics_process(false)


func _exit_tree() -> void:
	for sheet in _sheets:
		sheet.shot = null
		sheet.on_broken = Callable()


## 一張細分過的紙放兩份，後一份的格子順序相反（uv.x 加 2 當記號）。
static func _shape() -> ArrayMesh:
	if _mesh_shape != null:
		return _mesh_shape
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for copy in 2:
		var first := points.size()
		for x in COLUMNS + 1:
			for y in ROWS + 1:
				var uv := Vector2(float(x) / COLUMNS, float(y) / ROWS)
				points.append((uv - Vector2(0.5, 0.5)) * CELL)
				uvs.append(uv + Vector2(2.0 * copy, 0.0))
		for step in COLUMNS:
			var x := step if copy == 0 else COLUMNS - 1 - step
			for y in ROWS:
				var a := first + x * (ROWS + 1) + y
				var b := a + ROWS + 1
				indices.append_array([a, b, a + 1, b, b + 1, a + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	_mesh_shape = ArrayMesh.new()
	_mesh_shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return _mesh_shape


## 從帳本裡抽出一張，捲著飛出來、在 goal 攤開飄著。之後每一格把 goal 改成它該在的地方。
func draw_out(from: Vector2, goal: Vector2) -> Sheet:
	var sheet := _take(State.OUT, from)
	sheet.goal = goal
	sheet.bend = _rng.randf_range(5.2, 6.4)
	sheet.grow = 0.35
	return sheet


## 收回帳本裡。
func put_back(sheet: Sheet, to: Vector2) -> void:
	if sheet.is_live() and sheet.shot == null:
		sheet.on_broken = Callable()
		sheet.from = sheet.at
		sheet.goal = to
		_go(sheet, State.BACK)


## 子彈就是這張紙：有指定的就接手，沒有就新拿一張。
func follow(shot: Projectile) -> Sheet:
	var sheet := offered
	offered = null
	if sheet == null:
		sheet = _take(State.FLY, shot.global_position)
		sheet.bend = 2.2
	sheet.on_broken = Callable()
	sheet.shot = shot
	_go(sheet, State.FLY)
	return sheet


## 一把紙散出去，各自飄下來。
func burst(at: Vector2, amount: int, speed: float) -> void:
	for i in amount:
		var sheet := _take(State.FALL, at + Vector2(_rng.randf_range(-4.0, 4.0), _rng.randf_range(-4.0, 4.0)))
		sheet.velocity = Vector2.from_angle(-PI * _rng.randf_range(0.08, 0.92)) * speed * _rng.randf_range(0.5, 1.0)
		sheet.bend = _rng.randf_range(-3.0, 3.0)
		sheet.grow = 0.8


## 一陣風：附近沒有在飛的紙被推開、掀起來。
func gust(at: Vector2, radius: float, push: Vector2) -> void:
	for sheet in _sheets:
		var near := 1.0 - sheet.at.distance_to(at) / radius
		if near <= 0.0 or sheet.state not in [State.OUT, State.HOVER, State.FALL, State.REST]:
			continue
		_blow(sheet, push * (0.35 + 0.65 * near) * _rng.randf_range(0.7, 1.3))


func _blow(sheet: Sheet, push: Vector2) -> void:
	sheet.velocity += push
	sheet.spin += Vector3(_rng.randf_range(-3.0, 3.0), _rng.randf_range(-6.0, 6.0), _rng.randf_range(-6.0, 6.0))
	sheet.bend += _rng.randf_range(0.8, 1.6) * signf(push.x if push.x != 0.0 else 1.0)
	if sheet.state == State.REST:
		_go(sheet, State.FALL)


func count(state: State) -> int:
	return _sheets.filter(func(sheet: Sheet) -> bool: return sheet.state == state).size()


func _take(state: State, at: Vector2) -> Sheet:
	var sheet: Sheet = null
	for i in CAPACITY:  # 先用空的，再搶最舊的落地紙；浮著和飛著的不搶
		var other := _sheets[(_next + i) % CAPACITY]
		if other.state == State.OFF:
			sheet = other
			break
		if sheet == null and not other.is_live():
			sheet = other
	if sheet == null:
		sheet = _sheets[_next]
	var slot := _sheets.find(sheet)
	_next = (slot + 1) % CAPACITY
	sheet.at = at
	sheet.from = at
	sheet.velocity = Vector2.ZERO
	sheet.grow = 1.0
	sheet.fade = 1.0
	sheet.tear = 0
	sheet.kind = slot % SIZES.size()
	sheet.pace = _rng.randf_range(0.72, 1.35)
	sheet.phase = _rng.randf() * TAU
	sheet.turn = Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.9, 0.9), _rng.randf_range(-0.7, 0.7))
	sheet.spin = Vector3.ZERO
	sheet.curl = _rng.randf_range(-0.55, 0.55)
	sheet.flap = 0.2
	sheet.shot = null
	sheet.on_broken = Callable()
	_go(sheet, state)
	return sheet


func _go(sheet: Sheet, state: State) -> void:
	sheet.state = state
	sheet.time = 0.0
	if state in [State.FALL, State.STUCK]:
		var y := Fx.floor_y_below(sheet.at, FLOOR_REACH)
		sheet.floor_y = y if y < INF else sheet.at.y + FLOOR_REACH
	set_physics_process(true)


func _land_on(sheet: Sheet, normal: Vector2) -> void:
	if normal == Vector2.ZERO:
		sheet.velocity *= 0.4
		_go(sheet, State.FALL)
		return
	sheet.at += normal * 1.5
	sheet.velocity = Vector2.ZERO
	sheet.bend = 2.9 * (1.0 if sheet.bend >= 0.0 else -1.0)  # 撞上去對折
	_go(sheet, State.STUCK if absf(normal.x) > 0.6 else State.FALL)


## 被打中：子彈穿一個洞、刀劃成兩半，都不再傷人。
func _break(info: DamageInfo, sheet: Sheet) -> void:
	if not sheet.is_live():
		return
	var push := info.knockback.limit_length(60.0) if info.knockback.is_finite() else Vector2.ZERO
	var told := sheet.on_broken
	sheet.on_broken = Callable()
	if sheet.shot != null:
		var shot := sheet.shot
		sheet.shot = null
		shot.drop_sheet()
	sheet.tear_at = _rng.randf_range(0.36, 0.64)
	sheet.velocity = push + Vector2(0.0, -18.0)
	sheet.spin += Vector3(_rng.randf_range(-5.0, 5.0), _rng.randf_range(4.0, 9.0), _rng.randf_range(-5.0, 5.0))
	sheet.bend = 1.9
	sheet.tear = 3 if info.is_projectile else 1
	_go(sheet, State.FALL)
	if not info.is_projectile:
		var half := _take(State.FALL, sheet.at)
		half.kind = sheet.kind
		half.turn = sheet.turn
		half.bend = -sheet.bend
		half.curl = sheet.curl
		half.tear = 2
		half.tear_at = sheet.tear_at
		half.spin = -sheet.spin
		var side := Vector2.from_angle(sheet.turn.x) * 34.0
		half.velocity = sheet.velocity + side
		sheet.velocity -= side
	if told.is_valid():
		told.call(sheet)


func _physics_process(delta: float) -> void:
	_time += delta
	var shown := 0
	var bounds := Rect2()
	var player := get_tree().get_first_node_in_group(&"player") as CharacterBody2D
	for sheet in _sheets:
		if sheet.state == State.OFF:
			continue
		sheet.time += delta
		_step(sheet, delta, player)
		_guard(sheet)
		if sheet.state == State.OFF:
			continue
		_write(sheet, shown)
		var reach := Rect2(sheet.at, Vector2.ZERO).grow(CELL.x)
		bounds = bounds.merge(reach) if shown > 0 else reach
		shown += 1
	multimesh.visible_instance_count = shown
	if shown > 0:
		multimesh.buffer = _buffer
		RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), true, bounds)  # 只找照得到這些紙的燈
	else:
		set_physics_process(false)


func _step(sheet: Sheet, delta: float, player: CharacterBody2D) -> void:
	var own := _time * sheet.pace + sheet.phase
	var ease_in := 1.0 - exp(-7.0 * delta)
	match sheet.state:
		State.OUT:
			var t := minf(1.0, sheet.time / OUT_TIME)
			var rise := 1.0 - pow(1.0 - t, 3.0)
			sheet.at = sheet.from.lerp(sheet.goal, rise) + Vector2(sin(rise * PI) * 7.0 * (sheet.pace - 1.0) * 3.0, 0.0)
			sheet.grow = lerpf(0.35, 1.0, minf(1.0, t * 1.6))
			sheet.bend_to = lerpf(6.0, 1.1, smoothstep(0.35, 1.0, t))
			sheet.turn.x += (sheet.pace * 5.0 - 3.0) * delta
			sheet.flap = 0.35
			if t >= 1.0:
				_go(sheet, State.HOVER)
		State.HOVER:
			var drift := Vector2(sin(own * 1.9) * 2.6 + sin(own * 3.1) * 1.1, cos(own * 2.3) * 2.2)
			sheet.velocity += ((sheet.goal + drift - sheet.at) * 46.0 - sheet.velocity * 6.5) * delta
			sheet.at += sheet.velocity * delta
			_swing(sheet, Vector3(sin(own * 1.3) * 0.5, sin(own * 1.7 + 1.0) * 1.15, sin(own * 1.1) * 0.75), 26.0, 4.0, delta)
			sheet.bend_to = 0.9 + sin(own * 2.1) * 0.75
			sheet.flap = 0.22 + 0.16 * sin(own * 1.4)
		State.BACK:
			var t := minf(1.0, sheet.time / BACK_TIME)
			sheet.at = sheet.from.lerp(sheet.goal, t * t)
			sheet.grow = lerpf(1.0, 0.3, t)
			sheet.bend_to = 6.0
			if t >= 1.0:
				_go(sheet, State.OFF)
		State.FLY:
			_step_flight(sheet, own, delta)
		State.STUCK:
			sheet.at.y += 130.0 * sheet.time * delta
			_swing(sheet, Vector3(PI * 0.5, 0.9, 0.0), 160.0, 18.0, delta)
			sheet.bend_to = 2.2
			sheet.flap = 0.0
			if sheet.time > 0.3 or sheet.at.y > sheet.floor_y - sheet.half_height():
				sheet.velocity = Vector2.ZERO
				_go(sheet, State.FALL)
		State.FALL:
			# 落葉一樣左右盪著掉：滑到哪邊就往哪邊翹。
			var sway := sheet.time * 3.4 * sheet.pace + sheet.phase
			var to := Vector2(cos(sway) * 34.0, 30.0 + 26.0 * absf(sin(sway)))
			sheet.velocity = sheet.velocity.lerp(to, 1.0 - exp(-3.2 * delta))
			sheet.at += sheet.velocity * delta
			_swing(sheet, Vector3(cos(sway) * 0.45, sin(sway * 0.7) * 1.2, 0.75 + sin(sway) * 0.45), 18.0, 3.2, delta)
			sheet.bend_to = 1.2 + 0.6 * sin(sway * 1.3)
			sheet.flap = 0.25
			if sheet.at.y >= sheet.floor_y - sheet.half_height():
				_go(sheet, State.REST)
		State.REST:
			# 角先碰到地，再整張壓平；不會沉進地板。
			_swing(sheet, Vector3(0.0, 0.0, LYING), 70.0, 13.0, delta)
			sheet.velocity = Vector2(sheet.velocity.x * exp(-6.0 * delta), 0.0)
			sheet.at.x += sheet.velocity.x * delta
			sheet.at.y = sheet.floor_y - sheet.half_height()
			sheet.bend_to = 0.5
			sheet.flap = move_toward(sheet.flap, 0.0, delta)
			sheet.fade = clampf((REST_TIME + FADE_TIME - sheet.time) / FADE_TIME, 0.0, 1.0)
			if sheet.fade <= 0.0:
				_go(sheet, State.OFF)
			elif player != null and absf(player.velocity.x) > PASSING.y and player.global_position.distance_to(sheet.at) < PASSING.x:
				_blow(sheet, Vector2(player.velocity.x * 0.3, -46.0))
	sheet.bend = lerpf(sheet.bend, sheet.bend_to * (1.0 if sheet.phase < PI else -1.0), ease_in)
	sheet.beat = fposmod(sheet.beat + delta * sheet.pace * (3.4 if sheet.state == State.FLY else 1.3), 1.0)


## 飛出去：越快越平，後緣跟著拍；有些一路翻滾。
func _step_flight(sheet: Sheet, own: float, delta: float) -> void:
	if sheet.shot == null or not sheet.shot.active:
		sheet.leave(Vector2.ZERO)
		return
	sheet.at = sheet.shot.global_position
	sheet.velocity = sheet.shot.velocity
	var fast := clampf(sheet.velocity.length() / 260.0, 0.0, 1.0)
	var heading := sheet.velocity.angle()
	heading = sheet.turn.x + angle_difference(sheet.turn.x, heading)
	var tilt := lerpf(0.95, 0.35, fast)
	_swing(sheet, Vector3(heading + sin(own * 4.0) * 0.22, sin(own * 5.0) * tilt, sheet.turn.z if sheet.kind % 2 == 0 else sin(own * 3.4) * tilt), 60.0, 9.0, delta)
	if sheet.kind % 2 == 0:
		sheet.turn.z = fposmod(sheet.turn.z + sheet.pace * lerpf(4.5, 2.0, fast) * delta, TAU)
	sheet.bend_to = lerpf(1.3, 0.3, fast) + sin(own * 4.4) * 0.4
	sheet.flap = lerpf(0.55, 0.9, fast) * minf(1.0, sheet.time * 5.0)
	sheet.grow = minf(1.0, sheet.grow + delta * 4.0)
	sheet.shot.set_reach(clampf(sheet.half_across(sheet.velocity.normalized()) * HIT_SHARE, THINNEST, sheet.shot.spec.radius))


## 往 goal 轉過去，會稍微轉過頭再回來。
func _swing(sheet: Sheet, goal: Vector3, pull: float, drag: float, delta: float) -> void:
	sheet.spin += ((goal - sheet.turn) * pull - sheet.spin * drag) * delta
	sheet.turn += sheet.spin * delta


## 打得到的範圍跟著紙的外形；只有浮著與飛著的打得到。
func _guard(sheet: Sheet) -> void:
	var live := sheet.is_live() and (sheet.shot == null or sheet.shot.team == Combat.Team.ENEMY)
	if sheet.box == null:
		if not live:
			return
		var health := HealthComponent.new()
		var box := Hurtbox.new()
		box.name = "Sheet"
		box.lets_bullets_through = true
		box.hit_material = &"paper"
		box.add_child(health)
		add_child(box)
		box.setup(Combat.Team.ENEMY, health, CELL)
		box.collision_layer = Layers.ENEMY_BULLET_TARGET
		health.damaged.connect(_break.bind(sheet))
		sheet.box = box
	if sheet.box.enabled != live:
		sheet.box.enabled = live
		if live:
			sheet.box.health.setup(1, 0.0)
	if not live:
		return
	sheet.box.global_position = sheet.at
	var half := sheet.half_size()
	var c := absf(cos(sheet.turn.x))
	var s := absf(sin(sheet.turn.x))
	sheet.box.resize(Vector2(half.x * c + half.y * s, half.x * s + half.y * c).max(Vector2(3.0, 3.0)) * 2.0, Vector2.ZERO)


func _write(sheet: Sheet, slot: int) -> void:
	var i := slot * STRIDE
	var right := Vector2.from_angle(sheet.turn.x) * sheet.grow
	_buffer[i] = right.x
	_buffer[i + 1] = -right.y
	_buffer[i + 3] = sheet.at.x
	_buffer[i + 4] = right.y
	_buffer[i + 5] = right.x
	_buffer[i + 7] = sheet.at.y
	_buffer[i + 8] = float(sheet.kind + 8 * sheet.tear + (32 if sheet.state in [State.FLY, State.STUCK] else 0)) + sheet.tear_at
	_buffer[i + 9] = sheet.flap
	_buffer[i + 10] = sheet.beat
	_buffer[i + 11] = sheet.fade
	_buffer[i + 12] = sheet.turn.y
	_buffer[i + 13] = sheet.turn.z
	_buffer[i + 14] = sheet.bend
	_buffer[i + 15] = sheet.curl
