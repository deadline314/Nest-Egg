class_name DebrisPool
extends Node2D
## 可破壞物的碎塊（BG-83）：飛出、落地彈一兩下、停住後淡出。一關一個，所有碎塊由這一個節點畫，
## 存在固定大小的陣列裡循環使用（不每次建立節點）；滿了就覆蓋最舊的。沒有碎塊時不更新也不重畫。
## 只是外觀：沒有碰撞、不影響玩法與存檔。「減少動態」時不生成（破壞的結果由可破壞物自己的殘骸表現）。

const CAPACITY := 64
const GRAVITY := 620.0
## 落地反彈保留的垂直速度比例、每次落地保留的水平速度比例。
const BOUNCE := 0.32
const FRICTION := 0.55
## 彈到比這個慢就停住。
const REST_SPEED := 22.0
## 停住後留在地上幾秒再淡出、淡出幾秒。
const REST_TIME := 0.9
const FADE_TIME := 0.5
## 玻璃片：尖的三角形，透得過去，轉到某個角度才反一下光。
const SHARD_ALPHA := 0.42
const GROUP := &"debris_pool"
## 碎塊的樣子：塊、玻璃片、一張紙、一片葉子、一滴水。紙和葉子輕，左右飄著慢慢落；水滴落地就沒了。
enum Look {CHUNK, SHARD, SHEET, LEAF, DROP}
## 紙與葉子最快落多快、左右飄多遠（像素／秒）、多久飄一個來回（弧度／秒）。
const DRIFT_FALL := {Look.SHEET: 42.0, Look.LEAF: 34.0}
const DRIFT_SIDE := 26.0
const DRIFT_RATE := 4.2
## 飄下來的留久一點。
const DRIFT_REST := 2.6

var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _floor := PackedFloat32Array()
var _size := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _angle := PackedFloat32Array()
## 停住後經過的秒數；< 0 表示還在飛。
var _rest := PackedFloat32Array()
var _color := PackedColorArray()
var _alive := PackedByteArray()
var _look := PackedByteArray()
var _age := PackedFloat32Array()
var _next := 0
var _active := 0
var _shape := PackedVector2Array()


## 這個節點所在關卡的碎塊池（第一次用時建立在 near 的父節點底下）。near 不在樹裡時回傳 null。
static func near(owner: Node2D) -> DebrisPool:
	if owner == null or not owner.is_inside_tree():
		return null
	var existing := owner.get_tree().get_first_node_in_group(GROUP) as DebrisPool
	if existing != null and is_instance_valid(existing) and existing.is_inside_tree():
		return existing
	var pool := DebrisPool.new()
	pool.name = "DebrisPool"
	pool.z_index = owner.z_index + 1
	owner.get_parent().add_child(pool)
	return pool


func _init() -> void:
	add_to_group(GROUP)
	# 緊湊陣列是值型別：逐一 resize（放進 Array 迴圈裡只會改到複本）。
	_pos.resize(CAPACITY)
	_vel.resize(CAPACITY)
	_floor.resize(CAPACITY)
	_size.resize(CAPACITY)
	_spin.resize(CAPACITY)
	_angle.resize(CAPACITY)
	_rest.resize(CAPACITY)
	_color.resize(CAPACITY)
	_alive.resize(CAPACITY)
	_look.resize(CAPACITY)
	_age.resize(CAPACITY)
	_shape.resize(4)
	set_process(false)


## 放出一塊碎塊（世界座標）；floor_y 是它會落在的地面高度。回傳用到的格位。
func spawn(at: Vector2, velocity: Vector2, floor_y: float, size: float, color: Color, look := Look.CHUNK) -> int:
	var i := _next
	_next = (_next + 1) % CAPACITY
	if _alive[i] == 0:
		_active += 1
	_alive[i] = 1
	_pos[i] = at - global_position
	_vel[i] = velocity
	_floor[i] = floor_y - global_position.y
	_size[i] = size
	_spin[i] = velocity.x * 0.05
	_angle[i] = float(i) * 0.7
	_rest[i] = -1.0
	_color[i] = color
	_look[i] = look
	_age[i] = float(i) * 1.3
	set_process(true)
	return i


func active_count() -> int:
	return _active


func _process(delta: float) -> void:
	for i in CAPACITY:
		if _alive[i] == 0:
			continue
		if _rest[i] >= 0.0:
			_rest[i] += delta
			if _rest[i] >= _rest_time(i) + FADE_TIME:
				_alive[i] = 0
				_active -= 1
			continue
		var v := _vel[i]
		if DRIFT_FALL.has(_look[i]):
			_drift(i, v, delta)
			continue
		v.y += GRAVITY * delta
		var p := _pos[i] + v * delta
		_angle[i] += _spin[i] * delta
		var ground := _floor[i] - _size[i] * 0.5
		if p.y >= ground and v.y > 0.0:
			if _look[i] == Look.DROP:
				_alive[i] = 0
				_active -= 1
				continue
			p.y = ground
			v = Vector2(v.x * FRICTION, -v.y * BOUNCE)
			_spin[i] *= FRICTION
			if absf(v.y) < REST_SPEED:
				v = Vector2.ZERO
				_rest[i] = 0.0
		_pos[i] = p
		_vel[i] = v
	if _active <= 0:
		_active = 0
		set_process(false)
	queue_redraw()


func _rest_time(i: int) -> float:
	return DRIFT_REST if DRIFT_FALL.has(_look[i]) else REST_TIME


## 紙和葉子：被帶起來的速度很快被空氣吃掉，然後左右飄著落下，到地上就平躺。
func _drift(i: int, v: Vector2, delta: float) -> void:
	_age[i] += delta
	v.x = lerpf(v.x, cos(_age[i] * DRIFT_RATE) * DRIFT_SIDE, 1.0 - exp(-3.0 * delta))
	v.y = lerpf(v.y, DRIFT_FALL[_look[i]] * (0.55 + 0.45 * absf(cos(_age[i] * DRIFT_RATE))), 1.0 - exp(-4.0 * delta))
	_pos[i] += v * delta
	_vel[i] = v
	_angle[i] = sin(_age[i] * DRIFT_RATE) * 0.6
	if _pos[i].y >= _floor[i] - 0.6 and v.y > 0.0:
		_pos[i].y = _floor[i] - 0.6
		_angle[i] = 0.0
		_rest[i] = 0.0


func _draw() -> void:
	for i in CAPACITY:
		if _alive[i] == 0:
			continue
		var fade := 1.0
		if _rest[i] > _rest_time(i):
			fade = 1.0 - (_rest[i] - _rest_time(i)) / FADE_TIME
		var half := _size[i] * 0.5
		match _look[i]:
			Look.SHARD:
				_draw_shard(i, half, fade)
				continue
			Look.SHEET, Look.LEAF:
				_draw_drifting(i, half, fade)
				continue
			Look.DROP:
				draw_line(_pos[i], _pos[i] - _vel[i].normalized() * clampf(_vel[i].length() * 0.022, 1.2, 3.4), Color(_color[i], 0.8), _size[i], true)
				continue
		# 扁而長短不一的四邊形（每塊依格位固定形狀；接近正方形的看起來像方塊），左上亮、其餘是本色，底下一條暗邊當影子。
		var rot := Transform2D(_angle[i], _pos[i])
		var k := float(i % 5) * 0.12
		var tall := half * (0.34 + float(i % 4) * 0.12)
		_shape[0] = rot * Vector2(-half, -tall * (0.6 + k))
		_shape[1] = rot * Vector2(half * (0.8 - k), -tall)
		_shape[2] = rot * Vector2(half, tall * (0.7 + k))
		_shape[3] = rot * Vector2(-half * (0.9 - k), tall)
		var base := _color[i]
		draw_colored_polygon(_shape, Color(base, fade))
		draw_line(_shape[0], _shape[1], Color(base.lightened(0.25), fade), 1.0)
		draw_line(_shape[2], _shape[3], Color(base.darkened(0.5), fade), 1.0)


## 飄著的時候一直翻面，看得到正面與背面；躺在地上時只剩薄薄一片。
func _draw_drifting(i: int, half: float, fade: float) -> void:
	var turn := cos(_age[i] * DRIFT_RATE * 0.7)
	var flat := 0.14 if _rest[i] >= 0.0 else signf(turn) * maxf(absf(turn), 0.16)
	var rot := Transform2D(_angle[i], _pos[i])
	var leaf := _look[i] == Look.LEAF
	var tall := half * flat * (0.55 if leaf else 1.3)
	# 紙不是硬板：飛的時候兩個對角翹起來，四邊不平行。
	var curl := 0.0 if leaf or _rest[i] >= 0.0 else half * 0.45 * absf(flat) * sin(_age[i] * DRIFT_RATE * 1.3)
	_shape[0] = rot * Vector2(-half, 0.0 if leaf else -tall + curl)
	_shape[1] = rot * Vector2(half * (0.1 if leaf else 0.9), -tall)
	_shape[2] = rot * Vector2(half, 0.0 if leaf else tall + curl)
	_shape[3] = rot * Vector2(half * (0.1 if leaf else -0.8), tall)
	draw_primitive(_shape, PackedColorArray([Color(_color[i] if flat > 0.0 else _color[i].darkened(0.3), fade)]), PackedVector2Array())
	if leaf:
		draw_line(_shape[0], _shape[2], Color(_color[i].darkened(0.45), fade), 0.4)


func _draw_shard(i: int, half: float, fade: float) -> void:
	var rot := Transform2D(_angle[i], _pos[i])
	var k := float(i % 5) * 0.14
	var a := rot * Vector2(-half * (1.5 - k), half * 0.35)
	var b := rot * Vector2(half * (0.5 + k), -half * 0.8)
	var c := rot * Vector2(half * 0.9, half * (0.2 + k))
	draw_primitive(PackedVector2Array([a, b, c]), PackedColorArray([Color(_color[i], fade * SHARD_ALPHA)]), PackedVector2Array())
	var glint := maxf(sin(_angle[i] * 2.0 + k), 0.0)
	draw_line(a, b, Color(_color[i].lightened(0.3), fade * (0.25 + 0.55 * glint * glint)), 0.6)
