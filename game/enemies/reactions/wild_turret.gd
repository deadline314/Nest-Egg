extends PartReaction
## 砲管被打歪，轉向的馬達失控：砲塔左右甩，轉到背對主角的那一側就亂射，打到自己人。
## 敵人要有 turn_to(方向)。設定：seconds（失控多久）、swing（甩一趟幾秒）、every（隔多久一發）。

var _swing := 0.0
var _shot_left := 0.0


func _begin(_info: DamageInfo) -> void:
	_swing = 0.0 if enemy.facing > 0 else PI
	Sfx.play(&"rattle", -3.0)
	_go(&"wild", &"", maxf(float(rule.get("seconds", 2.4)), _dazed))


func _tick(delta: float) -> void:
	enemy.velocity = Vector2.ZERO
	_swing += PI * delta / maxf(0.1, float(rule.get("swing", 0.6)))
	# 從一側水平越過頭頂甩到另一側，兩端停一下再甩回來。
	var way := Vector2.RIGHT.rotated(-PI * 0.5 + PI * 0.47 * cos(_swing))
	enemy.call(&"turn_to", way)
	_shot_left -= delta
	if _shot_left <= 0.0 and way.x * (enemy._target_point().x - enemy.global_position.x) < 0.0 and absf(way.x) > 0.8:
		_shot_left = float(rule.get("every", 0.14))
		var spec := enemy.data.projectile
		if spec != null:
			ProjectilePool.spawn(spec, enemy._muzzle(), way, Combat.Team.PLAYER)
			Fx.flash_light(enemy._muzzle(), Palette.WARNING, 50.0, 1.0, 0.08)
			Sfx.play(&"shot_enemy_turret", -6.0, 0.1)
	if _time >= _pose_seconds:
		_finish()
