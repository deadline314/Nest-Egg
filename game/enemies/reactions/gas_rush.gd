extends PartReaction
## 背上的氣瓶破了：高壓氣體往後噴，把他整個人往前推出去，撞到的同伴會被撞倒；撞牆或氣漏完才停。
## 設定：pose（動作）、seconds（漏多久）、push（最快多快）、damage（撞到同伴的傷害）、
## throw（同伴被撞飛的速度與往上抬的速度 [x, y]）、hole（破洞在身體後面多遠、離地多高 [x, y]）。

const SPENT_SECONDS := 0.6
const PUFF_EVERY := 0.05
const SOUND_EVERY := 0.24

var _ram: ContactHitbox
var _hole := Vector2.ZERO
var _puff_left := 0.0
var _sound_left := 0.0


func _begin(_info: DamageInfo) -> void:
	_hole = RigLibrary.vec2(rule.get("hole", [13.0, -48.0]))
	_ram = ContactHitbox.new()
	enemy.add_child(_ram)
	_ram.setup(Combat.Team.PLAYER, int(rule.get("damage", 1)), &"gas_rush", enemy.data.body_size)
	_ram.resize(enemy.data.body_size, Vector2(0.0, -enemy.data.body_size.y * 0.5))
	_ram.knockback_force = 190.0
	var thrown := RigLibrary.vec2(rule.get("throw", [190.0, 95.0]))
	_ram.launch = LaunchData.new()
	_ram.launch.speed = thrown.x
	_ram.launch.lift = thrown.y
	_ram.launch.wall_damage = 1
	_ram.launch.body_damage = 1
	_ram.launch.fall_damage = 1
	_ram.spares = func(other: Hurtbox) -> bool: return enemy.is_ancestor_of(other)
	_ram.repeat_every = INF  # 撞到同一個人只算一次
	_ram.active = true
	Sfx.play(&"vent", -1.0)
	_go(&"rush", StringName(str(rule.get("pose", ""))), maxf(0.4, float(rule.get("seconds", 1.3))))


func _tick(delta: float) -> void:
	if _phase == &"spent":
		_stand(delta)
		if _time >= maxf(SPENT_SECONDS, _dazed - float(rule.get("seconds", 1.3))):
			_finish()
		return
	var left := 1.0 - _time / _pose_seconds
	if left <= 0.0 or enemy.is_on_wall():
		_ram.active = false
		_go(&"spent")
		return
	# 壓力越來越小：一開始最猛，後面只剩小跑。平台邊緣不會停，人是被推著走的。
	enemy.velocity.x = move_toward(enemy.velocity.x, enemy.facing * float(rule.get("push", 210.0)) * lerpf(0.35, 1.0, left), 1300.0 * delta)
	_puff_left -= delta
	if _puff_left <= 0.0:
		_puff_left = PUFF_EVERY
		Fx.steam(enemy.global_position + Vector2(-enemy.facing * _hole.x, _hole.y))
	_sound_left -= delta
	if _sound_left <= 0.0:
		_sound_left = SOUND_EVERY
		Sfx.play(&"vent", -9.0, 0.1)


func stop() -> void:
	if is_instance_valid(_ram):
		_ram.active = false
		_ram.queue_free()
