extends PartReaction
## 面罩裂了看不見：把面罩往上掀，對著剛才看到主角的地方掃一輪。換了位置就打不到。
## 設定：pose（掀面罩的動作）、seconds（掀多久）、shots（掃幾發）、every（隔多久一發）、spread（上下晃幾弧度）。

var _seen := Vector2.ZERO
var _shots := 0


func _begin(_info: DamageInfo) -> void:
	_seen = enemy._target_point()
	Sfx.play(&"glass_break", -5.0, 0.05)
	_go(&"visor", StringName(str(rule.get("pose", ""))), maxf(float(rule.get("seconds", 0.9)), _dazed))


func _tick(delta: float) -> void:
	_stand(delta)
	if _phase == &"visor":
		if _time >= _pose_seconds:
			enemy.facing = 1 if _seen.x >= enemy.global_position.x else -1
			_go(&"spray")
		return
	var spread := float(rule.get("spread", 0.16))
	if _shots >= int(rule.get("shots", 7)):
		_finish()
	elif _time >= 0.2 + _shots * float(rule.get("every", 0.11)):
		var way := enemy._muzzle().direction_to(_seen).rotated(spread * sin(_shots * 1.9))
		enemy._shoot(enemy.data.projectile, way)
		_shots += 1


## 掃射時槍指著他以為主角在的地方。
func aim() -> Vector2:
	return enemy._center().direction_to(_seen) if _phase == &"spray" else Vector2.INF
