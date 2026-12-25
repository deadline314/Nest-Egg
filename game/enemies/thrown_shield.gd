class_name ThrownShield
extends Node2D
## 丟出去的破盾（NE-649）：平平飛出去、慢慢往下掉，打到人或牆就彈開，落在地上躺平。
## 主角可以格擋或蹲下躲開；丟的人自己不會被打到，他的同伴會。

const FALL := 130.0
const TILT := 1.1  ## 飛的時候每秒往前傾多少弧度
const LASTS := 1.6
const HIT_SIZE := Vector2(14.0, 20.0)

var velocity := Vector2.ZERO

var _sprite := Sprite2D.new()
var _left := LASTS
var _fill := 1.0
var _light_cap := -1.0  ## 掉到地上之後還是同一塊盾，受光和拿在手上時一樣，不會突然發白
var _hits: Array[ContactHitbox] = []


## 從骨架手上拿走盾的零件，往 push 丟；沒有這個零件就回傳 null。
static func from_rig(rig: CharacterRig, thrower: Hurtbox, push: Vector2, parent: Node) -> ThrownShield:
	var part := rig.contact_surface(&"riot_shield")
	if part == null:
		return null
	var shield := ThrownShield.new()
	shield.velocity = push
	shield.z_index = rig.z_index + 1
	shield._sprite.texture = part.get(&"texture")
	shield._sprite.centered = false
	shield._sprite.offset = (part as RigPartMesh).pivot_offset if part is RigPartMesh else (part as Sprite2D).offset
	shield._sprite.material = part.material
	shield._sprite.self_modulate = part.self_modulate
	shield._sprite.light_mask = part.light_mask
	shield._fill = rig._fill
	shield._light_cap = rig._light_cap
	shield.add_child(shield._sprite)
	parent.add_child(shield)
	shield.global_position = part.global_position
	shield._sprite.global_transform = part.global_transform
	shield.reset_physics_interpolation()
	part.visible = false
	for team: Combat.Team in [Combat.Team.ENEMY, Combat.Team.PLAYER]:
		var hit := ContactHitbox.new()
		shield.add_child(hit)
		hit.setup(team, 1 if team == Combat.Team.ENEMY else 2, &"thrown_shield", HIT_SIZE)
		hit.knockback_force = 190.0
		hit.repeat_every = INF
		hit.spares = func(other: Hurtbox) -> bool: return other == thrower or other.main == thrower
		hit.struck.connect(shield._on_struck)
		shield._hits.append(hit)
	return shield


func _on_struck(_other: Hurtbox) -> void:
	_drop.call_deferred()


func _physics_process(delta: float) -> void:
	velocity.y += FALL * delta
	var step := velocity * delta
	var ahead := PhysicsRayQueryParameters2D.create(global_position, global_position + step + velocity.normalized() * 6.0, Layers.WORLD)
	_left -= delta
	if _left <= 0.0 or not get_world_2d().direct_space_state.intersect_ray(ahead).is_empty():
		_drop()
		return
	global_position += step
	rotation += signf(velocity.x) * TILT * delta


## 彈開、掉到地上躺平；只算一次。
func _drop() -> void:
	if is_queued_for_deletion():
		return
	Sfx.play(&"mat_metal", -3.0, 0.08)
	Fx.impact(global_position, Vector2(-signf(velocity.x), -0.4), Palette.WARNING, 6)
	var debris := RigDebris.spawn(_sprite.texture, _sprite.global_transform, _sprite.offset, Vector2(-signf(velocity.x) * 55.0, -120.0), _sprite.self_modulate, _fill, _light_cap, _sprite.light_mask)
	if debris != null:
		debris.lie_flat(true)
		if not Fx.add_world_node(debris):
			debris.cancel()
	queue_free()
