class_name SteamBurst
extends StaticBody2D
## 打破熱水管、人孔時噴的一陣蒸汽（BG-146）：擋住視線與雙方的子彈（和蒸汽閥同一個碰撞層），站在裡面的人會燙到。
## 原點在噴口。時間到自己散掉。

const EVERY := 0.045
const BURN_EVERY := 0.7

var _size := Vector2.ZERO
var _left := 0.0
var _puff_in := 0.0
var _burns: Array[ContactHitbox] = []
var _shape := CollisionShape2D.new()


func setup(size: Vector2, seconds: float, damage: int) -> void:
	_size = size
	_left = seconds
	collision_layer = Layers.SCREEN
	collision_mask = 0
	var box := RectangleShape2D.new()
	box.size = size
	_shape.shape = box
	_shape.position = Vector2(0.0, -size.y * 0.5)
	add_child(_shape)
	for team: Combat.Team in [Combat.Team.ENEMY, Combat.Team.PLAYER]:
		var burn := ContactHitbox.new()
		add_child(burn)
		burn.setup(team, damage, &"steam_burst", size * Vector2(0.8, 0.9), Vector2(0.0, -size.y * 0.45))
		burn.bypass_guard = true
		burn.environmental = true
		burn.repeat_every = BURN_EVERY
		burn.knockback_force = 90.0
		_burns.append(burn)


## 子彈撞上時被蒸汽吃掉（Projectile 呼叫）。
func absorbs_projectile(at: Vector2) -> void:
	Fx.steam(at)


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	_puff_in -= delta
	if _puff_in <= 0.0:
		_puff_in = EVERY / clampf(_left, 0.3, 1.0)
		Fx.steam_jet(global_position + Vector2(randf_range(-4.0, 4.0), -2.0))
		Fx.steam(global_position + Vector2(randf_range(-0.5, 0.5) * _size.x, -randf_range(0.2, 0.9) * _size.y))
