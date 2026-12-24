class_name HandCart
extends CharacterBody2D
## 押運手停在旁邊的手推車（NE-610）：打中橘色的煞車桿，或把整車貨打到鬆動，車就自己滑出去，順著坡加速、撞倒路上的敵人。
## 撞停時前輪脫落。車不擋人；滑出去以後子彈也不再打到它。

signal released(info: DamageInfo)

const ART := "res://art/props/handcart/%s.png"
const PIXEL := 0.0625
const SIZE := Vector2(36.0, 38.0)
const WHEEL_RADIUS := 4.5
const REAR := Vector2(-13.5, -4.5)
const FRONT := Vector2(14.0, -4.5)
const BRAKE := Vector2(-9.4, -8.6)  # 煞車桿的根部
const BRAKE_REACH := 7.0
const HANDLE := Vector2(-14.0, -36.0)
const GRAVITY := 900.0
const DRAG := 72.0
const HELD_DRAG := 420.0
const PUSH := 165.0
const FASTEST := 260.0
const HURTS_FROM := 60.0
const TIP := 0.07  # 前輪掉了，前面的底板落到地上
const TOUGH := 3

## 把手在左邊是 1，在右邊是 -1。
var side := 1
var rolling := false
var broken := false

var _look := Node2D.new()
var _wheels: Array[Sprite2D] = []
var _lever: Sprite2D
var _hurtbox := Hurtbox.new()
var _ram := ContactHitbox.new()
var _shake := 0.0
var _held := false
var _beside: Array[Hurtbox] = []  # 車的主人，和煞車斷的時候就站在車邊的人：車不撞他們


## 在 beside 前方找一塊放得下的平地停車；沒有地方就不放，回傳 null。
static func park(beside: Enemy) -> HandCart:
	var space := beside.get_world_2d().direct_space_state
	for way: int in [beside.facing, -beside.facing]:
		var at := beside.global_position + Vector2(way * 32.0, 0.0)
		if _fits(space, at):
			var cart := HandCart.new()
			cart.side = way
			cart._beside.append(beside.hurtbox)
			cart.position = (beside.get_parent() as Node2D).to_local(at) if beside.get_parent() is Node2D else at
			return cart
	return null


static func _fits(space: PhysicsDirectSpaceState2D, at: Vector2) -> bool:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(SIZE.x + 6.0, SIZE.y)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, at - Vector2(0.0, SIZE.y * 0.5 + 3.0))
	query.collision_mask = Layers.WORLD
	if not space.intersect_shape(query, 1).is_empty():
		return false
	for x: float in [-SIZE.x * 0.5, SIZE.x * 0.5]:
		var ray := PhysicsRayQueryParameters2D.create(at + Vector2(x, -6.0), at + Vector2(x, 6.0), Layers.SOLID)
		if space.intersect_ray(ray).is_empty():
			return false
	return true


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.SOLID
	floor_snap_length = 6.0
	var body := RectangleShape2D.new()
	body.size = SIZE
	var solid := CollisionShape2D.new()
	solid.shape = body
	solid.position.y = -SIZE.y * 0.5
	add_child(solid)
	add_child(_look)
	_look.scale.x = side
	_piece("cart", Vector2(320.0, 704.0), Vector2.ZERO)
	_lever = _piece("brake", Vector2(8.0, 54.0), BRAKE)
	_wheels = [_piece("wheel", Vector2(72.0, 72.0), REAR), _piece("wheel", Vector2(72.0, 72.0), FRONT)]
	var health := HealthComponent.new()
	health.setup(TOUGH, 0.0)
	add_child(health)
	add_child(_hurtbox)
	_hurtbox.setup(Combat.Team.ENEMY, health, SIZE, Vector2(0.0, -SIZE.y * 0.5))
	_hurtbox.hit_material = &"wood"
	_hurtbox.lets_bullets_through = true  # 車不替站在後面的人擋子彈：直接打他一樣有效
	health.damaged.connect(_on_damaged)
	add_child(_ram)
	_ram.setup(Combat.Team.PLAYER, 2, &"runaway_cart", Vector2(SIZE.x, 30.0), Vector2(0.0, -18.0))
	_ram.repeat_every = INF
	_ram.active = false
	_ram.spares = func(other: Hurtbox) -> bool: return other in _beside or other.main in _beside
	_ram.launch = LaunchData.new()
	_ram.launch.speed = 170.0
	_ram.launch.lift = 95.0
	_ram.launch.wall_damage = 1
	_ram.launch.body_damage = 1
	_ram.launch.fall_damage = 1


func handle_point() -> Vector2:
	return _look.to_global(HANDLE)


func brake_point() -> Vector2:
	return _look.to_global(BRAKE + Vector2(2.5, -1.0))


## 有人抓住把手：很快停下來。
func grab() -> void:
	_held = true


func _piece(art: String, pivot: Vector2, at: Vector2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = RigLibrary.optional_texture(ART % art)
	if sprite.texture == null:
		RigLibrary.report_once("handcart:" + art, "[HandCart] 讀不到 %s，推車少了這一塊" % (ART % art))
	sprite.centered = false
	sprite.offset = -pivot
	sprite.scale = Vector2.ONE * PIXEL
	sprite.position = at
	_look.add_child(sprite)
	return sprite


func _on_damaged(info: DamageInfo) -> void:
	_shake = 1.0
	var on_brake := info.contact_point.is_finite() and info.contact_point.distance_to(brake_point()) <= BRAKE_REACH
	if not rolling and (on_brake or _hurtbox.health.current <= 0):
		_release(info)


func _release(info: DamageInfo) -> void:
	rolling = true
	_hurtbox.enabled = false
	_ram.active = true
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var near := node as Enemy
		if near != null and absf(near.global_position.x - global_position.x) < (SIZE.x + near.data.body_size.x) * 0.5 + 2.0:
			_beside.append(near.hurtbox)
	var way := signf(info.knockback.x) if info.knockback.x != 0.0 else float(side)
	velocity.x = way * PUSH
	Fx.sparks(_lever.global_position, Palette.WARNING, 7, 150.0, 0.3)
	Sfx.play(&"latch_bolt", -3.0, 0.05)
	_throw(_lever, Vector2(-way * 70.0, -170.0))
	released.emit(info)


func _physics_process(delta: float) -> void:
	_shake = move_toward(_shake, 0.0, delta * 5.0)
	_look.position.x = sin(_shake * 26.0) * _shake * 0.8
	velocity.y += GRAVITY * delta
	if rolling and not broken and is_on_floor():
		velocity.x += get_floor_normal().x * GRAVITY * 0.5 * delta
		velocity.x = clampf(move_toward(velocity.x, 0.0, (HELD_DRAG if _held else DRAG) * delta), -FASTEST, FASTEST)
	elif is_on_floor():
		velocity.x = move_toward(velocity.x, 0.0, 700.0 * delta)
	var speed := velocity.x
	move_and_slide()
	_ram.active = rolling and absf(velocity.x) > HURTS_FROM
	for wheel in _wheels:
		wheel.rotation += velocity.x * side * delta / WHEEL_RADIUS
	if rolling and not broken and is_on_wall() and absf(speed) > HURTS_FROM:
		_crash(speed)


## 撞上牆：彈回一點，前輪脫落滾走，車頭落地。
func _crash(speed: float) -> void:
	broken = true
	_shake = 1.0
	velocity.x = -speed * 0.25
	Sfx.play(&"mat_metal", -2.0, 0.06)
	Fx.dust(global_position + Vector2(signf(speed) * SIZE.x * 0.5, 0.0), 6, 70.0)
	_throw(_wheels.pop_back(), Vector2(-speed * 0.6, -120.0))
	var tip := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tip.tween_property(_look, ^"rotation", TIP * side, 0.12)


func _throw(piece: Sprite2D, push: Vector2) -> void:
	var loose := LoosePiece.new()
	loose.velocity = push
	loose.z_index = z_index + 1
	get_parent().add_child(loose)
	loose.global_position = piece.to_global(piece.get_rect().get_center())
	piece.reparent(loose)
	loose.radius = minf(piece.get_rect().size.x, piece.get_rect().size.y) * PIXEL * 0.5


## 從車上掉下來的東西：輪子會滾、桿子會翻，停下來以後淡掉。
class LoosePiece:
	extends Node2D
	const LASTS := 4.0
	var velocity := Vector2.ZERO
	var radius := 4.0
	var _left := LASTS

	func _physics_process(delta: float) -> void:
		velocity.y += GRAVITY * delta
		var step := velocity * delta
		var hit := get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0.0, radius + maxf(0.0, step.y)), Layers.SOLID)) if velocity.y >= 0.0 else {}
		if not hit.is_empty():
			step.y = (hit["position"] as Vector2).y - radius - global_position.y
			velocity = Vector2(move_toward(velocity.x, 0.0, 45.0 * delta), -velocity.y * 0.35 if velocity.y > 90.0 else 0.0)
		if not get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(signf(step.x) * radius + step.x, 0.0), Layers.WORLD)).is_empty():
			velocity.x *= -0.4
			step.x = 0.0
		global_position += step
		rotation += step.x / radius
		_left -= delta
		modulate.a = clampf(_left / 0.5, 0.0, 1.0)
		if _left <= 0.0:
			queue_free()
