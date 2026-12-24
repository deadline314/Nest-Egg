extends PartReaction
## 腰上的彈袋被打到、裡面開始滴答響：他手忙腳亂解下來往面向的方向丟，落地就炸，站在旁邊的都會受傷。
## 設定：pose（解袋子再丟）、seconds（整段多久）、throw_at（第幾成脫手）、far（丟多遠）、flight（飛多久）。

const TICK_EVERY := 0.16

var _tick_left := 0.0
var _thrown := false


func _begin(_info: DamageInfo) -> void:
	_go(&"untie", StringName(str(rule.get("pose", ""))), maxf(float(rule.get("seconds", 1.3)), _dazed))


func _tick(delta: float) -> void:
	_stand(delta)
	_tick_left -= delta
	if not _thrown and _tick_left <= 0.0:
		_tick_left = TICK_EVERY
		Sfx.play(&"beep", -8.0)
	if not _thrown and pose_progress() >= float(rule.get("throw_at", 0.6)):
		_thrown = true
		_throw()
	if _time >= _pose_seconds:
		_finish()


func _throw() -> void:
	var spec := enemy.data.projectile
	var hand := enemy.anchor_node(&"hand_front")
	if spec == null or hand == null:
		return
	var from := hand.global_position
	var flight := maxf(0.2, float(rule.get("flight", 0.7)))
	var far := enemy.global_position + Vector2(enemy.facing * float(rule.get("far", 90.0)), 0.0)
	var floor_y := Fx.floor_y_below(far + Vector2(0.0, -20.0), 200.0)
	var landing := Vector2(far.x, floor_y if is_finite(floor_y) else far.y)
	var launch := (landing - from) / flight - Vector2(0.0, 0.5 * spec.gravity * flight)
	ProjectilePool.spawn(spec, from, launch, Combat.Team.ENEMY, launch.length() / maxf(1.0, spec.speed))
	# 砲彈自己只傷主角；同一個落點再炸一次給站在旁邊的同伴。
	enemy.get_tree().create_timer(flight, false).timeout.connect(
			func() -> void: Fx.explosion(landing, spec.explosion_radius, maxi(1, spec.explosion_damage), Combat.Team.PLAYER, spec.source_id, Palette.WARNING))
