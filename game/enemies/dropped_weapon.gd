class_name DroppedWeapon
extends Node2D
## 從敵人手裡掉下來的槍（NE-610）：彈一下、滑一小段，之後躺在地上；主角跑過去會把它踢開。
## 不是掉落物，撿不起來也不算數；沒有人要它之後自己淡掉。圖用 art/weapons/weapons.json 的那一張。

const GRAVITY := 900.0
const BOUNCE := 0.32
const GRIP_FRICTION := 260.0
const SPIN_SETTLE := 16.0
## 主角離這麼近（左右、上下）而且跑得比這個快就算踢到；踢過之後這麼久內不會再被踢。
const KICK_REACH := Vector2(11.0, 12.0)
const KICK_FROM := 55.0
const KICK := Vector2(215.0, -95.0)
const KICK_AGAIN := 0.45
const LEFT_BEHIND := 5.0
const FADE := 0.5

var velocity := Vector2.ZERO
var weapon_id := ""
## 還有人要回來撿；沒有人要就開始倒數淡掉。
var wanted := true

var _sprite := Sprite2D.new()
var _spin := 0.0
var _rest_angle := 0.0
var _rest_depth := 3.0
var _resting := false
var _kick_wait := 0.2
var _left := LEFT_BEHIND


## rests_on：平放時碰到地的兩個點（武器貼圖像素，前後各一個）；沒寫就平躺在圖的最下緣。
static func drop(from: CharacterRig, id: String, rests_on: Array, push: Vector2, parent: Node) -> DroppedWeapon:
	var gun := DroppedWeapon.new()
	var def := RigLibrary.weapon(id)
	var root := from.weapon_root()
	var scale_now := from.weapon_scale()
	var grip := RigLibrary.vec2(def.get("grip"))
	var size := RigLibrary.vec2(def.get("size"), Vector2(64, 24))
	var a := RigLibrary.vec2(rests_on[0]) if rests_on.size() == 2 else Vector2(0.0, size.y)
	var b := RigLibrary.vec2(rests_on[1]) if rests_on.size() == 2 else size
	gun.weapon_id = id
	gun._rest_angle = -(b - a).angle()
	gun._rest_depth = ((a - grip) * scale_now).rotated(gun._rest_angle).y
	gun._sprite.texture = LitTextures.load_texture(RigLibrary.WEAPONS_PATH.get_base_dir().path_join(str(def.get("file", ""))), Vector2i(size))
	gun._sprite.centered = false
	gun._sprite.offset = -grip
	gun._sprite.scale = Vector2.ONE * scale_now
	var held := root.get_child(0) as CanvasItem  # 和手上那把用同一種受光與底色，掉下去才不會突然變黑
	gun._sprite.material = held.material
	gun._sprite.self_modulate = held.self_modulate
	gun._sprite.light_mask = held.light_mask
	gun.add_child(gun._sprite)
	gun.velocity = push
	gun._spin = signf(push.x) * 9.0
	gun.z_index = from.z_index + 1
	parent.add_child(gun)
	gun.global_transform = root.global_transform
	gun.reset_physics_interpolation()
	return gun


## 手要伸到哪裡才拿得到（握把的位置）。
func grip_point() -> Vector2:
	return global_position


func is_resting() -> bool:
	return _resting


func _physics_process(delta: float) -> void:
	_kick_wait = maxf(0.0, _kick_wait - delta)
	_watch_feet()
	if not _resting:
		_fall(delta)
	if wanted:
		return
	_left -= delta
	modulate.a = clampf(_left / FADE, 0.0, 1.0)
	if _left <= 0.0:
		queue_free()


func _watch_feet() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as CharacterBody2D
	if player == null or _kick_wait > 0.0:
		return
	var gap := player.global_position - global_position
	if absf(gap.x) > KICK_REACH.x or absf(gap.y) > KICK_REACH.y or absf(player.velocity.x) < KICK_FROM:
		return
	var way := signf(player.velocity.x)
	velocity = Vector2(way * KICK.x, KICK.y)
	_spin = way * 11.0
	_resting = false
	_kick_wait = KICK_AGAIN
	Sfx.play(&"mat_metal", -7.0, 0.08)


func _fall(delta: float) -> void:
	velocity.y += GRAVITY * delta
	var space := get_world_2d().direct_space_state
	var side := Vector2(signf(velocity.x) * 5.0 + velocity.x * delta, 0.0)
	if not is_zero_approx(velocity.x) and not space.intersect_ray(PhysicsRayQueryParameters2D.create(global_position, global_position + side, Layers.WORLD)).is_empty():
		velocity.x *= -0.4
	global_position.x += velocity.x * delta
	var below := Vector2(0.0, _rest_depth + maxf(0.0, velocity.y * delta))
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(global_position - Vector2(0.0, 4.0), global_position + below, Layers.SOLID)) if velocity.y >= 0.0 else {}
	if floor_hit.is_empty():
		global_position.y += velocity.y * delta
		rotation += _spin * delta
		return
	global_position.y = (floor_hit["position"] as Vector2).y - _rest_depth
	if velocity.y > 90.0:
		Sfx.play(&"mat_metal", linear_to_db(clampf(velocity.y / 420.0, 0.15, 0.6)), 0.1)
		velocity.y *= -BOUNCE
		_spin *= 0.4
		return
	# 貼著地滑到停，同時倒平。
	velocity.y = 0.0
	velocity.x = move_toward(velocity.x, 0.0, GRIP_FRICTION * delta)
	var flat := _rest_angle if global_transform.determinant() > 0.0 else PI - _rest_angle  # 朝左的槍是鏡像
	rotation = lerp_angle(rotation, flat, 1.0 - exp(-SPIN_SETTLE * delta))
	_resting = is_zero_approx(velocity.x) and absf(angle_difference(rotation, flat)) < 0.02
