extends PartReaction
## 帶電的零件被打壞，電往外亂竄：自己抖著動不了，靠得近的同伴一起被電到。
## 設定：seconds（短路多久）、radius（電得到多遠的同伴）、damage（對同伴的傷害）。

const ARC_EVERY := 0.12

var _arc_left := 0.0


func _begin(_info: DamageInfo) -> void:
	Sfx.play(&"zap", -2.0, 0.08)
	var from := enemy._center()
	ArcCrawl.run(enemy.edges(), from)
	ArcCrawl.run(enemy.edges(), from)
	for node in enemy.get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other == null or other == enemy or other.is_dying() or other._center().distance_to(from) > float(rule.get("radius", 80.0)):
			continue
		Fx.arc(from, other._center(), Fx.SHOCK_COLOR, 0.16)
		ArcCrawl.run(other.edges(), other._center())
		var shock := DamageInfo.create(int(rule.get("damage", 1)), Combat.Team.PLAYER, &"short_out")
		shock.origin = from
		other.hurtbox.receive(shock)
	_go(&"short", &"", maxf(float(rule.get("seconds", 1.2)), _dazed))


func _tick(delta: float) -> void:
	_stand(delta)
	if not enemy.data.uses_gravity:
		enemy.velocity.y = move_toward(enemy.velocity.y, 0.0, 600.0 * delta)
	_arc_left -= delta
	if _arc_left <= 0.0:
		_arc_left = ARC_EVERY * randf_range(0.7, 1.5)
		ArcCrawl.run(enemy.edges(), enemy._center() + enemy.data.body_size * Vector2(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4)), 3)
	if _time >= _pose_seconds:
		_finish()
