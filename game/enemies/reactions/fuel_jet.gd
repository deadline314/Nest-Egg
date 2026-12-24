extends PartReaction
## 背後的管線破了：著火的燃料往後噴，推著他往前踉蹌、一下一下地被轉過去，火掃到誰就燒誰（同伴也燒得到，主角也是）。
## 設定：pose（動作）、seconds（噴多久）、push（推多快）、reach（火多長）、damage（燒到同伴每一下多少）。

const TURN_EVERY := 0.62
const TURN_FASTER := 0.88
const HEIGHT := 20.0
const BURN_EVERY := 0.3
const SPENT_SECONDS := 0.55
const SOUND_EVERY := 0.2
const HOLE := Vector2(-9.0, -35.0)  # 罐子的背緣（畫出來的位置，不是受擊框）

var _fire: FireFx
var _light: PointLight2D
var _to_foes: ContactHitbox
var _to_player: ContactHitbox
var _sound_left := 0.0
var _turn_left := TURN_EVERY * 0.8
var _turn_gap := TURN_EVERY
var _wave := 0.0


func _begin(_info: DamageInfo) -> void:
	_fire = FireFx.attach(enemy)
	_light = LightKit.create_point_light(Flamer.FLAME_COLOR, 80.0, 0.0, false, false)
	enemy.add_child(_light)
	_to_foes = _burner(Combat.Team.PLAYER, int(rule.get("damage", 1)), &"fuel_jet")
	_to_foes.repeat_every = BURN_EVERY
	_to_player = _burner(Combat.Team.ENEMY, maxi(1, enemy.data.contact_damage), &"flamer_burn")
	Sfx.play(&"vent", -3.0)
	Sfx.play(&"ignite", -3.0)
	_go(&"spin", StringName(str(rule.get("pose", "flamer.spin"))), TURN_EVERY * 2.0)


func _burner(team: Combat.Team, damage: int, source: StringName) -> ContactHitbox:
	var box := ContactHitbox.new()
	enemy.add_child(box)
	box.setup(team, damage, source, Vector2(_reach(), HEIGHT))
	box.knockback_force = 90.0
	box.spares = func(other: Hurtbox) -> bool: return enemy.is_ancestor_of(other)
	return box


func _reach() -> float:
	return float(rule.get("reach", 58.0))


func _tick(delta: float) -> void:
	if _phase == &"spent":
		_stand(delta)
		if _time >= maxf(SPENT_SECONDS, _dazed - _length()):
			_finish()
		return
	var left := 1.0 - _time / _length()
	if left <= 0.0:
		_put_out()
		_go(&"spent")
		return
	_turn_left -= delta
	var blocked := not enemy._can_step(enemy.facing)
	if _turn_left <= 0.0 or blocked and _turn_left < _turn_gap - 0.2:
		# 管子在背上一邊，推力不正，人一直被轉過去；越轉越急。
		enemy.facing = -enemy.facing
		_turn_gap *= TURN_FASTER
		_turn_left = _turn_gap
	var since := _turn_gap - _turn_left
	var push := float(rule.get("push", 88.0)) * smoothstep(0.0, 0.16, since) * lerpf(0.55, 1.0, left)
	enemy.velocity.x = 0.0 if blocked else move_toward(enemy.velocity.x, enemy.facing * push, 900.0 * delta)
	_burn(delta, left)


func pose_progress() -> float:
	return fposmod(_time / _pose_seconds, 1.0)


func _length() -> float:
	return float(rule.get("seconds", 2.3))


func _burn(delta: float, left: float) -> void:
	_wave += delta
	var turned := enemy.rig.turn.upper_width() if enemy.rig != null and enemy.rig.turn != null else 1.0
	var back := -enemy.facing * (1.0 if turned >= 0.0 else -1.0)  # 轉到一半時火還在原來那一邊
	var hole := enemy.global_position + Vector2(back * absf(HOLE.x), HOLE.y)
	var way := Vector2(back, 0.24 + 0.2 * sin(_wave * 9.0)).normalized()
	# 壓力不穩：一股一股地噴，最後剩一小截。
	var reach := _reach() * (0.82 + 0.18 * sin(_wave * 31.0)) * smoothstep(0.0, 0.25, left)
	_fire.jet(hole, way, reach)
	for box in [_to_foes, _to_player]:
		box.active = reach > 18.0
		box.resize(Vector2(reach, HEIGHT), enemy.to_local(hole + way * reach * 0.5))
	_light.global_position = hole + way * reach * 0.5
	_light.energy = 0.9 * lerpf(1.0, randf_range(0.8, 1.1), Settings.flash_scale()) * smoothstep(0.0, 0.25, left)
	_sound_left -= delta
	if _sound_left <= 0.0:
		_sound_left = SOUND_EVERY
		Sfx.play(&"flame", -8.0, 0.1)


func _put_out() -> void:
	for box in [_to_foes, _to_player]:
		if is_instance_valid(box):
			box.active = false
	if is_instance_valid(_light):
		_light.enabled = false


func stop() -> void:
	_put_out()
	for node: Node in [_to_foes, _to_player, _light]:
		if is_instance_valid(node):
			node.queue_free()
	# 火自己從噴口往外熄完再拿掉。
	if is_instance_valid(_fire):
		_fire.get_tree().create_timer(1.0, false).timeout.connect(_fire.queue_free)
