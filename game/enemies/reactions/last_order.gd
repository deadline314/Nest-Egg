extends PartReaction
## 頭壞了的機器只剩最後一個指令：朝同一個方向一直走，看不到人也不會在平台邊停下。撞牆就在原地頂著走。
## 設定：seconds（走多久才重新開機）、speed（走多快）。

const SPARK_EVERY := 0.45

var _way := 1
var _spark_left := 0.0


func _begin(_info: DamageInfo) -> void:
	_way = enemy.facing
	Sfx.play(&"zap", -4.0, 0.1)
	_go(&"walk", &"", maxf(0.5, float(rule.get("seconds", 4.0))))


func _tick(delta: float) -> void:
	enemy.facing = _way
	enemy.velocity.x = _way * float(rule.get("speed", 40.0))
	_spark_left -= delta
	if _spark_left <= 0.0:
		_spark_left = SPARK_EVERY * randf_range(0.6, 1.4)
		Fx.sparks(enemy._center() + Vector2(0.0, -enemy.data.body_size.y * 0.42), Color(0.7, 0.9, 1.0), 4, 70.0, 0.3, Vector2(-_way, -0.6), 1.2)
	if _time >= _pose_seconds:
		_finish()
