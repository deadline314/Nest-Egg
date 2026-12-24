extends PartReaction
## 推車自己滑走了：他愣一下，追上去抓住把手把車拉住。
## 由押運手在推車的煞車斷掉時叫起來。設定：pose（動作名稱的前綴）、cart（那台 HandCart）、run（追的速度）、give_up（追幾秒就算了）。

const STARTLE_SECONDS := 0.45
const HOLD_SECONDS := 0.9
const ARM := 9.0

var _chasing := 0.0


func _begin(_info: DamageInfo) -> void:
	_go(&"startle", StringName("%s.startle" % rule.get("pose", "")), maxf(STARTLE_SECONDS, _dazed))


func _tick(delta: float) -> void:
	var cart: Variant = rule.get("cart")
	if not is_instance_valid(cart) or not cart is HandCart:
		_finish()
		return
	var gap := (cart as HandCart).handle_point().x - enemy.global_position.x
	var way := enemy.facing if absf(gap) < 1.0 else int(signf(gap))
	match _phase:
		&"startle":
			enemy.facing = way
			_stand(delta)
			if _time >= _pose_seconds:
				_go(&"chase")
		&"chase":
			_chasing += delta
			if absf(gap) <= ARM + 3.0:
				(cart as HandCart).grab()
				_go(&"hold", StringName("%s.hold_cart" % rule.get("pose", "")), HOLD_SECONDS)
			elif _chasing > float(rule.get("give_up", 2.2)) or not _run(way, float(rule.get("run", 105.0))):
				_give_up()
		&"hold":
			enemy.velocity.x = (cart as HandCart).velocity.x
			if _time >= HOLD_SECONDS:
				_give_up()


func _give_up() -> void:
	enemy._face_target()
	_finish()
