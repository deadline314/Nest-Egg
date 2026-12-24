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
var _shard := PackedByteArray()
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
	_shard.resize(CAPACITY)
	_shape.resize(4)
	set_process(false)


## 放出一塊碎塊（世界座標）；floor_y 是它會落在的地面高度。回傳用到的格位。
func spawn(at: Vector2, velocity: Vector2, floor_y: float, size: float, color: Color, shard := false) -> int:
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
	_shard[i] = 1 if shard else 0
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
			if _rest[i] >= REST_TIME + FADE_TIME:
				_alive[i] = 0
				_active -= 1
			continue
		var v := _vel[i]
		v.y += GRAVITY * delta
		var p := _pos[i] + v * delta
		_angle[i] += _spin[i] * delta
		var ground := _floor[i] - _size[i] * 0.5
		if p.y >= ground and v.y > 0.0:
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


func _draw() -> void:
	for i in CAPACITY:
		if _alive[i] == 0:
			continue
		var fade := 1.0
		if _rest[i] > REST_TIME:
			fade = 1.0 - (_rest[i] - REST_TIME) / FADE_TIME
		var half := _size[i] * 0.5
		if _shard[i] == 1:
			_draw_shard(i, half, fade)
			continue
		# 不規則的四邊形（每塊依格位固定形狀），左上亮、其餘是本色，底下一條暗邊當影子。
		var rot := Transform2D(_angle[i], _pos[i])
		var k := float(i % 5) * 0.12
		_shape[0] = rot * Vector2(-half, -half * (0.6 + k))
		_shape[1] = rot * Vector2(half * (0.8 - k), -half)
		_shape[2] = rot * Vector2(half, half * (0.7 + k))
		_shape[3] = rot * Vector2(-half * (0.9 - k), half)
		var base := _color[i]
		draw_colored_polygon(_shape, Color(base, fade))
		draw_line(_shape[0], _shape[1], Color(base.lightened(0.25), fade), 1.0)
		draw_line(_shape[2], _shape[3], Color(base.darkened(0.5), fade), 1.0)


func _draw_shard(i: int, half: float, fade: float) -> void:
	var rot := Transform2D(_angle[i], _pos[i])
	var k := float(i % 5) * 0.14
	var a := rot * Vector2(-half * (1.5 - k), half * 0.35)
	var b := rot * Vector2(half * (0.5 + k), -half * 0.8)
	var c := rot * Vector2(half * 0.9, half * (0.2 + k))
	draw_primitive(PackedVector2Array([a, b, c]), PackedColorArray([Color(_color[i], fade * SHARD_ALPHA)]), PackedVector2Array())
	var glint := maxf(sin(_angle[i] * 2.0 + k), 0.0)
	draw_line(a, b, Color(_color[i].lightened(0.3), fade * (0.25 + 0.55 * glint * glint)), 0.6)
