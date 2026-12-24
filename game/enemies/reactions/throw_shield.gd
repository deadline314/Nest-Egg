extends PartReaction
## 盾被打爛了（NE-649）：他踉蹌一下，把破盾往目標丟過去，之後空手打（ShieldRusher 的 fists）。
## 丟之前正面全空，另一隻手的槍也掉了；盾會砸到路上的人，不管是主角還是他自己的同伴。
## 設定：pose（動作名稱的前綴）、stagger、windup、throw（三段各幾秒）、speed（盾飛多快）。

const RELEASE_AT := 0.3

var _thrown := false


func _begin(info: DamageInfo) -> void:
	enemy.velocity.x = signf(info.knockback.x) * 70.0
	Feel.play(&"shield_dazed")
	Sfx.play(&"enemy_shield_break", -3.0)
	enemy.drop_gun()
	_go(&"stagger", _action("stagger_back"), maxf(float(rule.get("stagger", 0.4)), _dazed))


func _tick(delta: float) -> void:
	_stand(delta)
	if _time < _pose_seconds and not (_phase == &"throw" and not _thrown and pose_progress() >= RELEASE_AT):
		if _phase != &"throw":
			enemy._face_target()
		return
	match _phase:
		&"stagger":
			var windup := float(rule.get("windup", 0.6))
			enemy._start_telegraph(windup)
			_go(&"ready", _action("throw_ready"), windup)
		&"ready":
			_go(&"throw", _action("throw"), float(rule.get("throw", 0.5)))
		&"throw":
			if not _thrown:
				_thrown = true
				enemy.throw_shield(float(rule.get("speed", 290.0)))
			else:
				_finish()


func _action(part: String) -> StringName:
	return StringName("%s.%s" % [rule.get("pose", "shield_rusher"), part])
