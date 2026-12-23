class_name RigDebris
extends Node2D
## 脫落零件（裝甲片）：沿用原本的貼圖，帶重力、旋轉、彈地與淡出，時間到就回收到物件池重複使用。
## 用 RigDebris.spawn() 取得；同時在場上的數量有上限，超過就不產生（避免大量擊殺時節點暴增）。

const LIFETIME := 1.4
const GRAVITY := 900.0
const FLOOR_BOUNCE := 0.35
const FLAT_TURN := 9.0
## 同時在場上的上限，也是池子的容量。
const MAX_ACTIVE := 24
const LIGHT_SHADER := preload("res://art/shaders/character_light.gdshader")

static var _pool: Array[RigDebris] = []
static var _active := 0

var _velocity := Vector2.ZERO
var _spin := 0.0
var _age := 0.0
var _floor_y := INF
var _sprite: Sprite2D
var _live := false
var _lies_flat := false
var _tumbling := false
var _front_up := false
var _light_material: ShaderMaterial


## 取得一片脫落零件（從池子拿，沒有才新建）；場上已滿時回傳 null。region 是只用貼圖的哪一塊，不給就是整張。
static func spawn(texture: Texture2D, source: Transform2D, offset: Vector2, velocity: Vector2, tint := Color.WHITE, fill := 1.0, cap := -1.0, source_light_mask := 1, region := Rect2()) -> RigDebris:
	if _active >= MAX_ACTIVE:
		return null
	var debris: RigDebris = null
	while debris == null and not _pool.is_empty():
		var candidate: RigDebris = _pool.pop_back()
		if is_instance_valid(candidate):
			debris = candidate
	if debris == null:
		debris = RigDebris.new()
	debris.setup(texture, source, offset, velocity, tint, fill, cap, source_light_mask, region)
	return debris


func setup(texture: Texture2D, source: Transform2D, offset: Vector2, velocity: Vector2, tint := Color.WHITE, fill := 1.0, cap := -1.0, source_light_mask := 1, region := Rect2()) -> void:
	transform = source
	_velocity = velocity
	_spin = randf_range(-12.0, 12.0)
	_age = 0.0
	_floor_y = INF
	modulate.a = 1.0
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.centered = false
		add_child(_sprite)
	_sprite.texture = texture
	_sprite.offset = offset
	_sprite.region_enabled = region.has_area()
	_sprite.region_rect = region
	_sprite.self_modulate = tint
	_sprite.light_mask = source_light_mask
	# Keep a stable base-light response, not the source's transient flash/dissolve.
	# A pooled piece can next be a normally lit chain segment, so reset both paths.
	if is_finite(fill) and is_finite(cap) and fill > 0.0 and cap > 0.0:
		if _light_material == null:
			_light_material = ShaderMaterial.new()
			_light_material.shader = LIGHT_SHADER
		_light_material.set_shader_parameter("fill", fill)
		_light_material.set_shader_parameter("light_cap", cap)
		_sprite.material = _light_material
	else:
		_sprite.material = null
	set_physics_process(true)
	_lies_flat = false
	_tumbling = false
	_front_up = false
	_live = true
	_active += 1


func _enter_tree() -> void:
	# 以出生點下方的地面作為彈跳高度（找不到就自由落下）。
	var query := PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0, 200), Layers.SOLID)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		_floor_y = (hit["position"] as Vector2).y - 1.0


func _exit_tree() -> void:
	# 被容器一起釋放（換關）時也要把場上數量扣掉。
	if _live:
		_live = false
		_active = maxi(0, _active - 1)


func _physics_process(delta: float) -> void:
	_age += delta
	_velocity.y += GRAVITY * delta
	global_position += _velocity * delta
	rotation = rotate_toward(rotation, _flat_angle(), FLAT_TURN * delta) if _lies_flat and not _tumbling else rotation + _spin * delta
	var floor_y := _floor_y - (_reach_down() if _lies_flat else 0.0)
	if global_position.y > floor_y and _velocity.y > 0.0:
		global_position.y = floor_y
		_tumbling = false
		_velocity = Vector2(_velocity.x * 0.6, -_velocity.y * FLOOR_BOUNCE)
		_spin *= 0.5
	modulate.a = clampf((LIFETIME - _age) / 0.4, 0.0, 1.0)
	if _age >= LIFETIME:
		_recycle()


## 大片的東西（盾牌）不亂轉：邊掉邊轉到長邊貼地，並且用最低的一角碰地，不沉進地板。tumble_first 是在空中照樣翻滾，碰到地才躺平。
## front_up 是正面（圖的右邊）朝上：小腿落地時腳跟著地、腳尖朝天。
func lie_flat(tumble_first := false, front_up := false) -> void:
	_lies_flat = true
	_tumbling = tumble_first
	_front_up = front_up
	if front_up:
		_spin = absf(_spin) * signf(angle_difference(rotation, _flat_angle()))


func _flat_angle() -> float:
	if _front_up:
		return -PI * 0.5
	var size := _sprite.get_rect().size * scale.abs()
	var quarter := PI * 0.5 if size.y > size.x else 0.0
	return quarter + PI * roundf((rotation - quarter) / PI)


func _reach_down() -> float:
	var rect := _sprite.get_rect()
	var low := -INF
	for corner in 4:
		low = maxf(low, transform.basis_xform(rect.position + rect.size * Vector2(corner & 1, corner >> 1)).y)
	return low


## 釋放池子裡閒置的零件（程式結束時呼叫）。
static func clear_pool() -> void:
	for debris in _pool:
		if is_instance_valid(debris) and debris.get_parent() == null:
			debris.free()
	_pool.clear()


## 沒能放進場景（沒有綁定關卡，Fx 已經把它釋放）：撤銷這次取用。
func cancel() -> void:
	if _live:
		_live = false
		_active = maxi(0, _active - 1)


## 放回池子：離開場景樹、停止運算，下次 spawn 再用。
func _recycle() -> void:
	set_physics_process(false)
	if _live:
		_live = false
		_active = maxi(0, _active - 1)
	if _pool.size() < MAX_ACTIVE:
		_pool.append(self)
		var parent := get_parent()
		if parent != null:
			parent.remove_child.call_deferred(self)
	else:
		queue_free()
