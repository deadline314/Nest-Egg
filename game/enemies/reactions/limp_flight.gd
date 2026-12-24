extends PartReaction
## 一邊的旋翼壞了還在飛（NE-649）：先往下一沉，之後斜著飛、一直往壞的那邊偏，衝過來也越衝越歪。
## 撞到地、牆或人就摔爛；撞到同伴，同伴真的會受傷。到摔爛為止都是這樣，不會恢復。
## 設定：drift（往壞的那邊偏多快）、height（撐得住多高）、damage（撞到同伴的傷害）。

const DROP_TIME := 0.55
const DROP_SPEED := 150.0
const LEAN := 0.42
const WOBBLE := 0.13
const SPEED := 70.0
const TELL := 0.7
const DIVE_SPEED := 0.8  ## 是原本俯衝速度的幾成
const DIVE_TIME := 0.9
const VEER := 1.1  ## 俯衝時每秒往壞的那邊歪幾弧度
const REST := 1.1
const SPARK_EVERY := 0.16
const SCATTER := 90.0

var _side := 1
var _hit: ContactHitbox
var _dive := Vector2.DOWN
var _spark_left := 0.0
var _rest := REST


func _begin(info: DamageInfo) -> void:
	_side = 1 if info.knockback.x >= 0.0 else -1
	enemy.health.floor_health = 0
	enemy.velocity = Vector2(_side * float(rule.get("drift", 34.0)), DROP_SPEED * 0.4)
	_hit = ContactHitbox.new()
	enemy.add_child(_hit)
	_hit.setup(Combat.Team.PLAYER, int(rule.get("damage", 2)), &"crash_down", enemy.data.body_size)
	_hit.spares = func(other: Hurtbox) -> bool: return enemy.is_ancestor_of(other)
	_hit.active = false
	_hit.struck.connect(func(_other: Hurtbox) -> void: _wreck.call_deferred())
	if enemy.contact != null:
		enemy.contact.struck.connect(_on_touched)
	if rule.get("resumed", false):
		enemy.velocity = Vector2.ZERO
		_go(&"hover", &"limp")
		return
	Sfx.play(&"power_down", -8.0)
	_go(&"drop", &"limp", DROP_TIME)


func lean() -> float:
	var share := minf(1.0, _age / DROP_TIME)
	return _side * (LEAN * share + WOBBLE * sin(_age * 7.3) * sin(_age * 3.1))


func _tick(delta: float) -> void:
	_sparks(delta)
	match _phase:
		&"drop":
			enemy.velocity.y = move_toward(enemy.velocity.y, DROP_SPEED if _time < DROP_TIME * 0.5 else 0.0, 700.0 * delta)
			if _time >= maxf(DROP_TIME, _dazed):
				_go(&"hover", &"limp")
		&"hover":
			_hover(delta)
		&"lock":
			enemy.velocity = enemy.velocity.move_toward(Vector2(_side * 12.0, 0.0), 400.0 * delta)
			if not enemy.is_telegraphing():
				_dive = (enemy._target_point() - enemy._center()).normalized()
				_hit.active = true
				_go(&"dive", &"limp_dive")
		&"dive":
			_dive = _dive.rotated(-_side * VEER * delta) if _dive.y > 0.0 else _dive
			enemy.velocity = _dive * enemy.data.ability_speed * DIVE_SPEED
			if enemy.get_slide_collision_count() > 0:
				_wreck()
			elif _time >= DIVE_TIME:
				_hit.active = false
				_rest = REST
				_go(&"hover", &"limp")


## 撐在比平常低的地方，一沉一沉的；離目標太遠就追不上，只會往旁邊漂。
func _hover(delta: float) -> void:
	var target := enemy._target()
	var at := enemy._home if target == null else target.global_position - Vector2(0.0, float(rule.get("height", 62.0)))
	var way := (at - enemy.global_position).limit_length(SPEED)
	way.x += _side * float(rule.get("drift", 34.0))
	way.y += 26.0 * sin(_age * 4.6)
	enemy.velocity = enemy.velocity.move_toward(way, 260.0 * delta)
	enemy._face_target()
	_rest -= delta
	if _rest <= 0.0 and target != null and enemy._token_free() and enemy._distance_to_target() <= enemy.data.attack_range and enemy._has_line_of_sight():
		enemy._start_telegraph(TELL)
		_go(&"lock", &"limp")


func _sparks(delta: float) -> void:
	_spark_left -= delta
	if _spark_left > 0.0:
		return
	_spark_left = SPARK_EVERY * randf_range(0.6, 2.2)
	Fx.sparks(enemy.global_position + Vector2(_side * 5.0, -enemy.data.body_size.y * 0.8), Palette.WARNING, 2, 50.0, 0.3, Vector2(_side, -0.4), 1.0)


func _on_touched(_other: Hurtbox) -> void:
	if _phase == &"dive":
		_wreck.call_deferred()


## 摔爛：機身和翅膀散開掉在地上。剩下的生命一次扣完，走平常的死法，掉落與計數只算一次。
func _wreck() -> void:
	if enemy == null or enemy.is_dying() or enemy.reaction != self:
		return
	var push := signf(enemy.velocity.x) * SCATTER
	Fx.impact(enemy._center(), Vector2(-signf(push), -0.6), Palette.WARNING, 8)
	if enemy.creature != null:
		enemy.creature.drop_part("body", -push * 0.5)
	_finish()
	var wreck := DamageInfo.create(enemy.health.current, Combat.Team.PLAYER, &"crash_down")
	wreck.bypass_guard = true
	wreck.ignore_invulnerability = true
	enemy.hurtbox.receive(wreck)


func stop() -> void:
	if is_instance_valid(_hit):
		_hit.queue_free()
	_hit = null
	if enemy.contact != null and enemy.contact.struck.is_connected(_on_touched):
		enemy.contact.struck.disconnect(_on_touched)
