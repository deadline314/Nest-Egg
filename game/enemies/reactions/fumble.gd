extends PartReaction
## 手上或身上的東西出了狀況，他得先停下來處理完才能繼續打（接彈鏈、拔出卡住的刀、踉蹌一步、看著斷線的電話）。
## 設定：pose（動作）、seconds（弄多久）、shove（第一下往面向踉蹌多快，可以不寫）、
## sounds（跟著動作響：[[第幾秒, 音效名, 分貝], …]，依時間排）。

var _next_sound := 0


func _begin(_info: DamageInfo) -> void:
	enemy.velocity.x += enemy.facing * float(rule.get("shove", 0.0))
	_go(&"busy", StringName(str(rule.get("pose", ""))), maxf(float(rule.get("seconds", 1.0)), _dazed))


func _tick(delta: float) -> void:
	_stand(delta)
	var sounds: Array = rule.get("sounds", [])
	while _next_sound < sounds.size() and _time >= float(sounds[_next_sound][0]):
		Sfx.play(StringName(str(sounds[_next_sound][1])), float(sounds[_next_sound][2]))
		_next_sound += 1
	if _time >= _pose_seconds:
		_finish()
