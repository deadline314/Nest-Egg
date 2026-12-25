class_name EnemyWreck
extends RefCounted
## 沒有骨架的機器被打死之後往哪裡掉、怎麼落地（NE-659）；身體怎麼垂由 CreatureWreck 演。所有這類敵人共用，差別寫在 art/creatures/<id>.json 的 wreck：
##   weight  掉得多快（1＝平常的重力）     fall   最快掉多快
##   slide   落地後每秒慢多少，越小滑越遠   bounce 彈起來是落地速度的幾成
##   glide   往前滑下去的速度（還有一邊翅膀在拍時）
##   hold    true＝固定在原地，只有零件垂下來
##   pop     倒下那一刻往上彈多快
##   lies    停穩後躺幾秒才淡出
##   burnt   燒黑到剩幾成亮（1＝沒燒）
##   damage  砸到下面的同伴扣多少（0＝不砸人）
## 停穩之後躺一會再淡出。

const LIES := 0.9
const LONGEST := 4.0
const REACH := 420.0
const HEADROOM := 10.0  ## 找地板從身體上方這麼高開始：小的一格就能整隻掉到地板線以下
const BOUNCE := 0.2
const SCRAPE_EVERY := 0.05
const SPARK_EVERY := 0.11
const ROLL_OFF := 90.0  ## 固定在原地的那種，鬆掉的零件滾開
const DARK := Color(0.74, 0.74, 0.78)  ## 沒電了：暗一點
const HARD := 90.0  ## 落地快過這個才有砸到地的聲音與火花

var done := false

var _enemy: Enemy
var _body: CreatureWreck
var _spec: Dictionary
var _velocity: Vector2
var _hit: ContactHitbox
var _ray := PhysicsRayQueryParameters2D.new()
var _time := 0.0
var _landed_at := INF
var _spark_left := 0.0


func _init(enemy: Enemy, spec: Dictionary, broken: StringName, velocity: Vector2, kick: float) -> void:
	_enemy = enemy
	_spec = spec
	enemy.creature.finish_turn(enemy.facing)
	_velocity = velocity if not bool(spec.get("hold", false)) else Vector2.ZERO
	_body = CreatureWreck.new(enemy.creature, spec, broken, kick * enemy.facing)
	_ray.collision_mask = Layers.SOLID
	enemy.creature.wreck = _body
	enemy.creature.set_wear(DARK * Color(1.0, 1.0, 1.0).darkened(1.0 - float(spec.get("burnt", 1.0))))
	_velocity.y -= float(spec.get("pop", 0.0))
	if bool(spec.get("hold", false)):
		_shed(ROLL_OFF)
	if float(spec.get("cut", 0.0)) > 0.0:
		Sfx.play(&"power_down", -8.0)
	if int(spec.get("damage", 0)) > 0:
		_hit = ContactHitbox.new()
		enemy.add_child(_hit)
		_hit.setup(Combat.Team.PLAYER, int(spec["damage"]), &"crash_down", enemy.data.body_size)
		_hit.spares = func(other: Hurtbox) -> bool: return enemy.is_ancestor_of(other)
		_hit.repeat_every = INF  # 砸到同一個人只算一次
		_hit.active = true


## 從空中掉下來的等砸到地才爆開。
func bursts_on_landing() -> bool:
	return not _enemy.data.uses_gravity and not bool(_spec.get("hold", false))


## 還剩多少動力（1～0）與機身歪了多少：身上的燈跟著暗、跟著甩用。
func power() -> float:
	return _body.power


func tilt() -> float:
	return _body.tilt() * _enemy.facing


func tick(delta: float) -> void:
	_enemy.creature.animate(delta, &"", Vector2.ZERO, _enemy.facing)  # 只剩受擊的一閃要收掉
	if done:
		return
	_time += delta
	var face := float(_enemy.facing)
	if bool(_spec.get("hold", false)):
		_body.tick(delta, Vector2.ZERO, INF)
	else:
		_move(delta)
		var floor_y := _floor_below()
		var deep := _body.tick(delta, _velocity * Vector2(face, 1.0), floor_y - _enemy.global_position.y)
		if deep >= 0.0 and is_finite(deep):
			_enemy.global_position.y -= deep
			_touch_down(floor_y)
	_sparks(delta)
	var settled := _body.still() and _velocity.length() < 6.0 and (_landed_at < INF or bool(_spec.get("hold", false)))
	if settled and _time > 0.35 or _time > LONGEST:
		done = true
		_close()
		_enemy.fade_wreck(float(_spec.get("lies", LIES)))


func _move(delta: float) -> void:
	if _body.hanging():
		_velocity = Vector2.ZERO
		return
	if _landed_at < INF:
		_velocity.x = move_toward(_velocity.x, 0.0, float(_spec.get("slide", 420.0)) * delta)
	elif _spec.has("glide"):
		_velocity.x = move_toward(_velocity.x, _enemy.facing * float(_spec["glide"]), 260.0 * delta)
	var pull := CreatureWreck.GRAVITY * float(_spec.get("weight", 1.0)) * (1.0 - 0.85 * _body.power)
	_velocity.y = minf(_velocity.y + pull * delta, float(_spec.get("fall", 420.0)))
	var step := _velocity * delta
	if step.x != 0.0 and _wall_ahead(signf(step.x)):
		_velocity.x *= -0.25
		step.x = 0.0
	_enemy.global_position += step


## 從身上高的地方量：有的外觀原點就在腳底，有的原點會跟著躺下來沉到地板底下，從那裡量會漏掉地板。
func _middle() -> Vector2:
	var at := _enemy._center()
	at.y = minf(at.y, _enemy.creature.to_global(_body.center()).y)
	return at


func _floor_below() -> float:
	var from := _middle() - Vector2(0.0, HEADROOM)
	_ray.from = from
	_ray.to = from + Vector2(0.0, REACH)
	var hit := _enemy.get_world_2d().direct_space_state.intersect_ray(_ray)
	return (hit["position"] as Vector2).y if not hit.is_empty() else INF


func _wall_ahead(way: float) -> bool:
	_ray.from = _middle()
	_ray.to = _ray.from + Vector2(way * _enemy.data.body_size.x * 0.5, 0.0)
	return not _enemy.get_world_2d().direct_space_state.intersect_ray(_ray).is_empty()


func _touch_down(floor_y: float) -> void:
	var speed := _velocity.y
	var first := _landed_at == INF
	if first:
		_landed_at = _time
		_close()
		_shed(speed)
	_velocity.y = -speed * float(_spec.get("bounce", BOUNCE)) if speed > HARD else 0.0
	if speed <= HARD:
		return
	var at := Vector2(_enemy.global_position.x, floor_y)
	Fx.dust(at, clampi(roundi(speed / 60.0), 2, 7), _enemy.data.body_size.x * 0.7)
	if first:
		if bursts_on_landing():
			_enemy.burst_apart()
		Sfx.play(&"land_metal", lerpf(-12.0, -3.0, clampf(speed / 420.0, 0.0, 1.0)), 0.1)
		Fx.sparks(at, Palette.WARNING, 5, 90.0, 0.35, Vector2(signf(_velocity.x), -0.8), 1.2)


## 撞得夠重，鬆掉的零件飛開。
func _shed(speed: float) -> void:
	for part in _body.land(speed):
		_enemy.creature.drop_part(part, _velocity.x * 0.5 + randf_range(-70.0, 70.0), minf(speed * 0.4, 120.0))


## 掉的時候斷口冒火花；肚子擦著地滑的時候揚起灰。
func _sparks(delta: float) -> void:
	_spark_left -= delta
	if _spark_left > 0.0:
		return
	if _landed_at < INF:
		if absf(_velocity.x) > 40.0:
			_spark_left = SCRAPE_EVERY
			var at := Vector2(_enemy.global_position.x, _floor_below())
			if is_finite(at.y):
				Fx.dust(at, 1, 6.0)
				Fx.sparks(at, Palette.WARNING, 1, 60.0, 0.2, Vector2(-signf(_velocity.x), -0.3), 0.6)
		return
	if _time < 1.2:
		_spark_left = SPARK_EVERY * randf_range(0.6, 2.0)
		Fx.sparks(_enemy.creature.to_global(_body.center()), Palette.WARNING, 2, 55.0, 0.3, Vector2(0.0, -1.0), 1.2)


func _close() -> void:
	if is_instance_valid(_hit):
		_hit.active = false
		_hit.queue_free()
	_hit = null
