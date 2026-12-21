class_name ThornStorm
extends Node2D
## 棘召雷時在屋頂上的東西（NE-560 第 2 步）：線圈塔兩側的端子、他拋過去的夾子與銅纜、依序亮起的雷圈、落雷、主雷，
## 以及跟著變暗的探照燈、往上升的低鳴與掉在地上的鑰匙。什麼時候召、打中誰、他自己觸電，由 ThornBoss 決定，這裡只通知。
## 整場共用這一個節點：雷圈是固定長度的陣列，電弧、火花與閃光走 Fx 的物件池，戰鬥中不建立節點。

signal clamp_broken
## 一個圈打下來了（point 是那裡的地面）。
signal struck(point: Vector2)
## 主雷打在桿頂；grounded＝夾子還夾著，電從銅纜進了屋頂。
signal main_struck(grounded: bool)

const MAX_RINGS := 5
## 地面上的圈是壓扁的（和跳壓的影子同一個視角）；segments 決定圓不圓。
const RING_FLAT := 0.34
const RING_SEGMENTS := 28
## 雷從多高的地方下來，與從多高往下找最上面的地面（側道、天線座、屋頂）。
const SKY := 230.0
const SHEEN_TIME := 0.5
const BOLT_COLOR := Color(0.62, 0.86, 1.0)
## 夾子可以打的橙光：和胸口弱點同一個意思，比預警黃更偏橙，紅圈亮著時也分得出來。
const CLAMP_GLOW := Color(1.15, 0.56, 0.16)
const COPPER := Color("8a5434")
const COPPER_EDGE := Color("c98a56")
const IRON := Color("8f97a6")
const IRON_DARK := Color("363c49")
const BRASS := Color("c2a15a")
const CABLE_POINTS := 14
const CLAMP_SIZE := Vector2(18.0, 18.0)
## 拋出的時間點（佔預兆的比例）：手擺到前面時離手，到 BITE 時咬上端子。
const RELEASE := 0.45
const BITE := 0.8
## 收回銅纜的速度（像素／秒）。
const REEL_SPEED := 150.0
## 每個圈的短音比前一個高三個半音；閉著眼也數得出第幾個。
const TONE := &"telegraph"
const TONE_BASE := 2.0
const TONE_STEP := 1.189
const HUM := &"amb_generator"
const HUM_DB := -13.0

enum Clamp { STOWED, HAND, FLYING, BITING, LOOSE, REELING }

var clamp_state: Clamp = Clamp.STOWED
## 夾在哪一側的端子：-1 左、1 右。
var clamp_side := 1
var hurtbox: Hurtbox
var health: HealthComponent
## 鑰匙掉在地上的位置；還在他身上時是 Vector2.INF。
var keys_at := Vector2.INF

var _boss: ThornBoss
var _coil: PropNode
var _lamps: Array[PropNode] = []
var _terminals: PackedVector2Array = [Vector2.ZERO, Vector2.ZERO]
var _lamp_low := 0.4
var _dim := 0.0
var _dimming := false

var _rings := PackedVector2Array()
var _count := 0
var _gap := 0.4
var _fuse := 1.2
var _radius := 20.0
var _time := -1.0
var _lit := 0
var _landed := 0
var _main_done := true
var _sheen := PackedFloat32Array()

var _throw_t := 0.0
var _clamp_at := Vector2.ZERO
var _clamp_velocity := Vector2.ZERO
var _released_from := Vector2.ZERO
var _shake := 0.0
var _pulse_run := -1.0
var _spark_in := 0.0
var _anim := 0.0
var _keys_velocity := Vector2.ZERO
var _keys_falling := false

var _circle := PackedVector2Array()
var _line := PackedVector2Array()
var _arc_line := PackedVector2Array()
var _cable := PackedVector2Array()
var _ray := PhysicsRayQueryParameters2D.new()
## 不受光的那一層：雷圈、水痕、鑰匙的反光；夾子的橙光要在所有人前面，另外一層。
var _glow: Node2D
var _front: Node2D
var _hum: AudioStreamPlayer


func _init() -> void:
	name = "Storm"
	top_level = true
	z_index = WorldLayers.CHARACTERS_BOTTOM - 1
	_rings.resize(MAX_RINGS)
	_sheen.resize(MAX_RINGS)
	for i in RING_SEGMENTS + 1:
		_circle.append(Vector2.from_angle(TAU * i / RING_SEGMENTS - PI * 0.5) * Vector2(1.0, RING_FLAT))
	_line.resize(RING_SEGMENTS + 1)
	_cable.resize(CABLE_POINTS)


## 找出線圈塔、兩側的端子與探照燈。少了線圈塔或端子就記錄是哪個欄位並回傳 false：這一場照打，只是他不召雷。
func setup(boss: ThornBoss, hooks: Dictionary) -> bool:
	_boss = boss
	global_position = Vector2.ZERO
	var file := "data/bosses/%s.json" % boss.data.id
	health = HealthComponent.new()
	add_child(health)
	var durability := int(hooks.get("clamp_health", 0)) if hooks.get("clamp_health") is float or hooks.get("clamp_health") is int else 0
	if durability <= 0:
		push_error("[ThornStorm] %s 的 hooks.clamp_health 要是大於 0 的整數（目前 %s），改用 9" % [file, hooks.get("clamp_health")])
		durability = 9
	health.setup(durability, 0.0)
	hurtbox = Hurtbox.new()
	add_child(hurtbox)
	hurtbox.setup(Combat.Team.ENEMY, health, CLAMP_SIZE)
	hurtbox.hit_material = &"metal"
	hurtbox.enabled = false
	hurtbox.hit_received.connect(_on_clamp_hit)
	health.died.connect(func(_info: DamageInfo) -> void: _break_clamp())
	_glow = _layer(0, _draw_glow)
	_front = _layer(WorldLayers.ABOVE_CHARACTERS - z_index, _draw_front)
	_build_hum()
	var coil_id := StringName(str(hooks.get("coil_prop", "")))
	var lamp_id := StringName(str(hooks.get("lamp_prop", "")))
	for node: Node in get_tree().get_nodes_in_group(PropNode.GROUP):
		var prop := node as PropNode
		if prop == null or prop.data == null:
			continue
		if prop.data.id == coil_id:
			_coil = prop
		elif prop.data.id == lamp_id:
			_lamps.append(prop)
	if _coil == null and _lamps.is_empty():
		push_warning("[ThornStorm] 這裡沒有「%s」也沒有「%s」，不是他的屋頂，他不召雷" % [coil_id, lamp_id])  # 試招用的空場地
		return false
	if _lamps.is_empty():
		push_error("[ThornStorm] %s 的 hooks.lamp_prop「%s」在這一區找不到，召雷時沒有燈會變暗" % [file, lamp_id])
	if _coil == null:
		push_error("[ThornStorm] %s 的 hooks.coil_prop「%s」在這一區找不到，他不召雷" % [file, coil_id])
		return false
	var points: Variant = hooks.get("terminals")
	for i in 2:
		var point: Variant = points[i] if points is Array and (points as Array).size() == 2 else null
		if not (point is Array and (point as Array).size() == 2 and (point[0] is float or point[0] is int) and (point[1] is float or point[1] is int)):
			push_error("[ThornStorm] %s 的 hooks.terminals 要是左右兩個 [x, y]（目前 %s），他不召雷" % [file, points])
			return false
		_terminals[i] = _coil.to_global(Vector2(float(point[0]), float(point[1])))
	return true


func _layer(z: int, draw_call: Callable) -> Node2D:
	var node := Node2D.new()
	node.z_index = z
	LightKit.mark_emissive(node)
	node.draw.connect(draw_call)
	add_child(node)
	return node


func _build_hum() -> void:
	var variants := Sfx.bank().variants(HUM)
	if variants.is_empty():
		push_error("[ThornStorm] 音效庫沒有「%s」，召雷時沒有往上升的低鳴" % HUM)
		return
	var stream: AudioStream = variants[0]
	if &"loop" in stream:
		stream = stream.duplicate()
		stream.set(&"loop", true)
	_hum = AudioStreamPlayer.new()
	_hum.bus = Sfx.BUS
	_hum.stream = stream
	add_child(_hum)


func coil_x() -> float:
	return (_terminals[0].x + _terminals[1].x) * 0.5


func terminal(side: int) -> Vector2:
	return _terminals[0 if side < 0 else 1]


func clamp_point() -> Vector2:
	return _clamp_at


func is_calling() -> bool:
	return not _main_done


## 離主雷還有幾秒（沒有在召雷是 0）。
func main_in() -> float:
	return maxf(0.0, _main_time() - _time) if is_calling() and _time >= 0.0 else 0.0


func ring_points() -> PackedVector2Array:
	return _rings.slice(0, _count)


func lit_rings() -> int:
	return _lit


func _main_time() -> float:
	return (_count - 1) * _gap + _fuse * 2.0


# ---------------------------------------------------------------------------
# 一次召雷
# ---------------------------------------------------------------------------

## 預兆開始：夾子在手上，燈開始變暗。side 是要夾的那一側端子。
func begin(side: int) -> void:
	clamp_side = side
	clamp_state = Clamp.HAND
	health.setup(health.max_health, 0.0)
	_throw_t = 0.0
	_pulse_run = -1.0
	_dimming = true
	_main_done = false
	_time = -1.0
	_count = 0
	_lit = 0
	_landed = 0


## 預兆的進度 0～1：手擺到前面時離手，飛過線圈塔前面，咬上另一側的端子。
func throw_progress(t: float) -> void:
	_throw_t = clampf(t, 0.0, 1.0)
	if clamp_state == Clamp.HAND and _throw_t >= RELEASE:
		clamp_state = Clamp.FLYING
		_released_from = _clamp_at
		Sfx.play(&"melee_swing", -8.0, 0.05, 0, 0.8)
	if clamp_state == Clamp.FLYING and _throw_t >= BITE:
		clamp_state = Clamp.BITING
		_clamp_at = terminal(clamp_side)
		hurtbox.global_position = _clamp_at
		hurtbox.enabled = true
		Sfx.play(&"latch_bolt", 2.0, 0.0, 1, 1.15)
		Fx.sparks(_clamp_at, Palette.WARNING, 4, 110.0, 0.25)


## 圈從 from（玩家腳下）往夾子排過去，每 gap 秒亮一個，亮起 fuse 秒後落雷；最後一個打完再 fuse 秒是主雷。
func call_down(from: Vector2, count: int, spacing: float, radius: float, gap: float, fuse: float) -> void:
	_count = clampi(count, 1, MAX_RINGS)
	_gap = maxf(0.1, gap)
	_fuse = maxf(0.3, fuse)
	_radius = radius
	var direction := signf(terminal(clamp_side).x - from.x)
	if direction == 0.0:
		direction = -float(clamp_side)
	var x := _open_x(from, direction)
	for i in _count:
		_rings[i] = _surface(x + direction * spacing * i, from.y)
		_sheen[i] = 0.0
	_time = 0.0
	_lit = 0
	_landed = 0


## 頭上有側道就從側道的邊緣開始排：雷打最高的東西，打不到下面。
func _open_x(from: Vector2, direction: float) -> float:
	var x := from.x
	for i in 40:
		_ray.from = Vector2(x, from.y - 8.0)
		_ray.to = _ray.from + Vector2(0.0, -120.0)
		_ray.collision_mask = Layers.SOLID
		if get_world_2d().direct_space_state.intersect_ray(_ray).is_empty():
			return x if i == 0 else x + direction * _radius
		x += direction * 8.0
	return from.x


## 這個位置最上面的地面。
func _surface(x: float, near_y: float) -> Vector2:
	_ray.from = Vector2(x, _boss.global_position.y - SKY)
	_ray.to = _ray.from + Vector2(0.0, SKY * 2.0)
	_ray.collision_mask = Layers.SOLID
	var hit := get_world_2d().direct_space_state.intersect_ray(_ray)
	return hit["position"] if not hit.is_empty() else Vector2(x, near_y)


## 召雷中由頭目每物理影格呼叫。
func advance(delta: float) -> void:
	if _main_done or _time < 0.0:
		return
	_time += delta
	while _lit < _count and _time >= _lit * _gap:
		Sfx.play(TONE, -3.0, 0.0, 1, TONE_BASE * pow(TONE_STEP, _lit))
		_lit += 1
	while _landed < _count and _time >= _landed * _gap + _fuse:
		_land_bolt(_landed)
		_landed += 1
	if _time >= _main_time():
		_main_done = true
		_main_bolt()


func _land_bolt(index: int) -> void:
	var at := _rings[index]
	_sheen[index] = SHEEN_TIME
	if Settings.get_reduce_flashes():
		Fx.arc(at + Vector2(6.0, -SKY), at, Color(BOLT_COLOR, 0.5), 0.25, 1.0, 0.02, 0)
	else:
		Fx.arc(at + Vector2(randf_range(-24.0, 24.0), -SKY), at, BOLT_COLOR, 0.12, 2.0, 0.06, 1)
		Fx.flash_light(at + Vector2(0.0, -10.0), BOLT_COLOR, 60.0, 0.8, 0.14)
	Fx.sparks(at + Vector2(0.0, -1.0), Color(0.8, 0.92, 1.0), 4, 120.0, 0.22, Vector2.UP, 1.6)
	Sfx.play(&"zap", -1.0, 0.05, 1)
	Feel.shake_strength(1.6, 0.1)
	struck.emit(at)


func _main_bolt() -> void:
	var tip := _boss.mast_tip()
	var grounded := clamp_state == Clamp.BITING
	_dimming = false
	hurtbox.enabled = false
	if Settings.get_reduce_flashes():
		Fx.arc(tip + Vector2(8.0, -SKY), tip, Color(BOLT_COLOR, 0.6), 0.25, 2.0, 0.02, 0)
	else:
		Fx.arc(tip + Vector2(14.0, -SKY), tip, BOLT_COLOR, 0.16, 2.2, 0.05, 1)
		Fx.flash_light(tip, BOLT_COLOR, 80.0, 0.7, 0.18)
	Feel.shake_strength(3.5, 0.2)
	if grounded:
		_pulse_run = 0.0
	main_struck.emit(grounded)


## 收回夾子（收招、被打斷、倒下都會走到這裡）；沒打掉的損傷不留到下一次。
func finish() -> void:
	_dimming = false
	_main_done = true
	_count = 0
	hurtbox.enabled = false
	if clamp_state != Clamp.STOWED:
		clamp_state = Clamp.REELING


func _on_clamp_hit(_info: DamageInfo) -> void:
	_shake = 1.0
	Fx.sparks(_clamp_at, Palette.WARNING, 3, 130.0, 0.2)


func _break_clamp() -> void:
	if clamp_state != Clamp.BITING:
		return
	clamp_state = Clamp.LOOSE
	hurtbox.enabled = false
	_clamp_velocity = Vector2(clamp_side * 60.0, -150.0)
	Fx.sparks(_clamp_at, Palette.WARNING, 8, 200.0, 0.35)
	Sfx.play(&"parry", 2.0, 0.0, 2, 1.35)
	Feel.shake_strength(2.5, 0.12)
	clamp_broken.emit()


## 鑰匙從腰上掉下來，之後留在地上。
func drop_keys(from: Vector2) -> void:
	if keys_at != Vector2.INF:
		return
	keys_at = from
	_keys_velocity = Vector2(-_boss.facing * 34.0, -90.0)
	_keys_falling = true


# ---------------------------------------------------------------------------
# 每影格的樣子
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _boss == null:
		return
	_anim += delta
	_dim = move_toward(_dim, 1.0 if _dimming else 0.0, delta / (1.6 if _dimming else 0.7))
	for lamp in _lamps:
		if is_instance_valid(lamp):
			lamp.supply = lerpf(1.0, _lamp_low, _dim)
	if is_instance_valid(_coil):
		_coil.supply = 1.0 + 0.7 * _dim
	_update_hum()
	_shake = move_toward(_shake, 0.0, delta * 6.0)
	for i in MAX_RINGS:
		_sheen[i] = maxf(0.0, _sheen[i] - delta)
	if _pulse_run >= 0.0:
		_pulse_run += delta / 0.2
		if _pulse_run >= 1.0:
			_pulse_run = -1.0
			Fx.arc(_clamp_at, Vector2(_clamp_at.x + clamp_side * 6.0, _boss.global_position.y), BOLT_COLOR, 0.14, 1.8, 0.2, 1)
	_move_clamp(delta)
	_move_keys(delta)
	queue_redraw()
	_glow.queue_redraw()
	_front.queue_redraw()


func _update_hum() -> void:
	if _hum == null:
		return
	var level := _dim if Sfx.enabled else 0.0
	if level <= 0.02:
		if _hum.playing:
			_hum.stop()
		return
	_hum.volume_db = HUM_DB + linear_to_db(level)
	var rise := clampf(_time / _main_time(), 0.0, 1.0) if _time >= 0.0 and not _main_done else 0.0
	_hum.pitch_scale = 0.8 + 0.25 * _dim + 0.75 * rise
	if not _hum.playing:
		_hum.play()


func _move_clamp(delta: float) -> void:
	match clamp_state:
		Clamp.STOWED:
			_clamp_at = _boss.cable_root()
		Clamp.HAND:
			_clamp_at = _boss.hand_point()
		Clamp.FLYING:
			var t := clampf(inverse_lerp(RELEASE, BITE, _throw_t), 0.0, 1.0)
			_clamp_at = _released_from.lerp(terminal(clamp_side), t) + Vector2(0.0, -14.0 * sin(t * PI))
		Clamp.REELING:
			var home := _boss.cable_root()
			_clamp_at = _clamp_at.move_toward(home, REEL_SPEED * delta)
			if _clamp_at.distance_to(home) < 3.0:
				clamp_state = Clamp.STOWED
		Clamp.LOOSE:
			var floor_y := _boss.global_position.y - 3.0
			if _clamp_at.y < floor_y or _clamp_velocity.y < 0.0:
				_clamp_velocity.y += 700.0 * delta
				_clamp_at += _clamp_velocity * delta
				if _clamp_at.y >= floor_y:
					_clamp_at.y = floor_y
					_clamp_velocity = Vector2.ZERO
					Sfx.play(&"land_metal", -4.0, 0.05, 0, 1.4)


func _move_keys(delta: float) -> void:
	if not _keys_falling:
		return
	_keys_velocity.y += 600.0 * delta
	keys_at += _keys_velocity * delta
	var ground := _surface(keys_at.x, _boss.global_position.y).y
	if ground < keys_at.y - 24.0:
		ground = _boss.global_position.y  # 上面是側道：掉在他腳邊的屋頂上
	if keys_at.y >= ground - 2.0:
		keys_at.y = ground - 2.0
		_keys_falling = false
		Sfx.play(&"rattle", -2.0, 0.0, 1, 1.2)


# ---------------------------------------------------------------------------
# 畫
# ---------------------------------------------------------------------------

func _draw() -> void:
	if _boss == null:
		return
	if _coil != null:
		for i in 2:
			_draw_terminal(_terminals[i], -1.0 if i == 0 else 1.0)
	if clamp_state != Clamp.STOWED:
		_draw_cable()
		_draw_clamp()
	if keys_at != Vector2.INF:
		_draw_keys()


## 線圈塔底盤兩側的接線端子：一截瓷礙子接一根銅柱。
func _draw_terminal(at: Vector2, side: float) -> void:
	draw_line(at + Vector2(-side * 6.0, 2.0), at + Vector2(-side * 1.0, 1.0), IRON_DARK, 3.0)
	for i in 3:
		draw_line(at + Vector2(-side * (4.5 - i * 1.8), -1.4), at + Vector2(-side * (4.5 - i * 1.8), 3.0), IRON, 1.0)
	draw_line(at + Vector2(-side * 0.6, 0.6), at + Vector2(side * 3.0, 0.2), COPPER_EDGE, 1.8)


## 從他背後的桿尾垂到夾子；離得越遠垂得越少，掉下來時整條攤在地上。
func _draw_cable() -> void:
	var from := _boss.cable_root()
	var reach := absf(_clamp_at.x - from.x)
	var sag := clampf(22.0 - reach * 0.16, 4.0, 18.0)
	var floor_y := _boss.global_position.y - 1.0
	for i in CABLE_POINTS:
		var t := float(i) / (CABLE_POINTS - 1)
		var point := from.lerp(_clamp_at, t) + Vector2(0.0, sag * 4.0 * t * (1.0 - t))
		if clamp_state == Clamp.LOOSE:
			point.y = minf(floor_y, point.y + 10.0 * sin(t * PI))
		_cable[i] = Vector2(point.x, minf(point.y, floor_y))
	draw_polyline(_cable, COPPER, 1.8)
	draw_polyline(_cable, COPPER_EDGE, 0.6)


## 夾子：上下兩片帶齒的鉗口、後面兩根把手與彈簧。損傷越多鉗口張得越開。
func _draw_clamp() -> void:
	var side := float(clamp_side)
	var wear := 1.0 - float(health.current) / maxf(1.0, health.max_health)
	var open := 0.16 + 0.34 * wear if clamp_state == Clamp.BITING else 0.5
	var angle := (PI if side > 0.0 else 0.0) if clamp_state in [Clamp.BITING, Clamp.HAND] else _anim * 9.0 * float(clamp_state == Clamp.FLYING)
	var at := _clamp_at + Vector2(side * 4.0, sin(_anim * 70.0) * _shake * 1.2)
	for jaw: float in [-1.0, 1.0]:
		draw_set_transform(at, angle + jaw * open * 0.5)
		draw_line(Vector2(-6.0, jaw * 2.4), Vector2(0.0, jaw * 0.6), IRON_DARK, 2.0)
		draw_line(Vector2(0.0, jaw * 0.6), Vector2(6.0, jaw * 1.8), IRON, 2.0)
		for tooth in 3:
			var x := 1.8 + tooth * 1.7
			draw_line(Vector2(x, jaw * 1.4), Vector2(x + 0.5, jaw * 0.3), IRON, 0.8)
	draw_set_transform(at, angle)
	draw_circle(Vector2.ZERO, 1.5, BRASS)
	draw_set_transform(Vector2.ZERO)


## 鑰匙圈與三把長短不同的鑰匙，攤在地上。
func _draw_keys() -> void:
	draw_arc(keys_at + Vector2(0.0, -1.2), 2.4, 0.0, TAU, 12, BRASS, 0.8)
	for i in 3:
		var tip := keys_at + Vector2(3.0 + i * 1.6, 0.6 - i * 0.9)
		draw_line(keys_at + Vector2(1.8, -0.6), tip, BRASS if i != 1 else IRON, 0.9)
		draw_circle(tip, 0.8, BRASS if i != 1 else IRON)


func _draw_glow() -> void:
	for i in MAX_RINGS:
		if _sheen[i] > 0.0:
			var fade := _sheen[i] / SHEEN_TIME
			_glow.draw_texture_rect(LightKit.soft_texture(), Rect2(_rings[i] + Vector2(-_radius, -3.0), Vector2(_radius * 2.0, 6.0)), false, Color(BOLT_COLOR, 0.35 * fade))
	if _time < 0.0:
		return
	for i in range(_landed, _lit):
		_draw_ring(_rings[i], clampf((_time - i * _gap) / _fuse, 0.0, 1.0))
	if keys_at != Vector2.INF and not _keys_falling:
		var glint := pow(maxf(0.0, sin(_anim * 1.9)), 24.0)
		_glow.draw_circle(keys_at + Vector2(-1.4, -2.6), 0.9, Color(1.0, 0.95, 0.8, glint))


## 紅色粗框貼在地上，裡面一條線沿著圓周慢慢走滿，走滿就打；不閃爍。
func _draw_ring(at: Vector2, t: float) -> void:
	for i in RING_SEGMENTS + 1:
		_line[i] = at + _circle[i] * _radius
	_glow.draw_polyline(_line, Color(LightKit.glow(Palette.DANGER, 1.0), 0.85), 2.0)
	var steps := int(t * RING_SEGMENTS)
	if steps < 1:
		return
	_arc_line.resize(steps + 1)
	for i in steps + 1:
		_arc_line[i] = at + _circle[i] * (_radius - 4.5)
	_glow.draw_polyline(_arc_line, Color(LightKit.glow(Palette.DANGER, 1.12), 0.9), 2.0)


func _draw_front() -> void:
	if clamp_state == Clamp.BITING and hurtbox.enabled:
		var at := _clamp_at + Vector2(clamp_side * 2.0, 0.0)
		var pulse := 0.5 + 0.5 * sin(_anim * 9.0)
		_front.draw_arc(at, 8.0 + pulse, 0.0, TAU, 24, Color(CLAMP_GLOW, 0.65 + 0.3 * pulse), 1.4)
	if _pulse_run >= 0.0:
		var point := _cable[clampi(int(_pulse_run * (CABLE_POINTS - 1)), 0, CABLE_POINTS - 1)]
		_front.draw_circle(point, 1.6, LightKit.glow(BOLT_COLOR, 1.2))


func _exit_tree() -> void:
	for lamp in _lamps:
		if is_instance_valid(lamp):
			lamp.supply = 1.0
	if is_instance_valid(_coil):
		_coil.supply = 1.0
