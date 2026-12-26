extends RefCounted
## 阿勇的紙頁躲得掉（NE-693）：看到紙排好 0.4 秒後才動，蹲／跳與衝刺兩種躲法，在房間中間、貼身、背靠牆都不受傷；
## 站著不動會中，但一波最多一次。

const REACT := 24
const ROOM_TO_DASH := 100.0
const ENTRIES := 9
## 她離他幾格；32.6 是測試場地那面牆的右邊。
const SPOTS: Dictionary[String, float] = {"across the room": 47.0, "a step farther": 47.4, "close to him": 42.0, "on his other side": 35.0, "back to the wall": 32.6}


static func run(suite: EnemySuiteBase, yong: YongBoss) -> void:
	yong.plates.stop()
	yong.set("_book_rest", 999.0)
	yong.contact.active = false
	var player := suite.level.player
	for torn: bool in [false, true]:
		yong.ledger.torn = torn
		var kind := "with half a book" if torn else "with the whole book"
		for spot: String in SPOTS:
			for way: String in ["duck", "dash"]:
				var hurt: Array = await _volley(suite, yong, player, SPOTS[spot], way)
				suite.check(hurt[0] == 0 and hurt[1] == ENTRIES, "%s, %s: a %s 0.4 s after the pages line up gets her past all of them (%d hits, %d thrown%s)" % [kind, spot, way, hurt[0], hurt[1], hurt[2]])
		var still: Array = await _volley(suite, yong, player, 47.0, "stand")
		suite.check(still[0] > 0 and still[0] <= ENTRIES / YongLedger.WAVE, "%s: standing still is hit, once a wave at the most (%d)" % [kind, still[0]])
	yong.ledger.torn = false


## 一整輪還帳；回傳 [被紙打中幾次, 飛出來幾張, 在哪裡中的]。
static func _volley(suite: EnemySuiteBase, yong: YongBoss, player: Player, tile: float, way: String) -> Array:
	for child: Node in ProjectilePool.container().get_children():
		if (child as Projectile).active:
			(child as Projectile).deactivate()
	suite.place_player(tile)
	yong.global_position = Vector2(40.0 * 16.0, EnemySuiteBase.FLOOR_Y)
	yong.velocity = Vector2.ZERO
	player.health.setup(999, player.tuning.hurt_invulnerability)
	await suite.physics_frames(30)
	var hits: Array[String] = []
	var count := func(info: DamageInfo) -> void:
		if info.source_id == &"yong_paper":
			hits.append("%.0f,%.0f" % [player.global_position.x - yong.global_position.x, player.global_position.y - yong.global_position.y])
	player.health.damaged.connect(count)
	yong.ledger._set_entries(ENTRIES)
	yong.set("_move_id", &"close_book")
	yong.fsm.transition(&"windup")
	var thrown := 0
	var had := ENTRIES
	var seen := 0
	var quiet := 0
	for i in 900:
		await suite.physics_frames(1)
		var ahead := INF  # 最近一張還沒飛過去的紙離她多遠
		var toward := 0.0
		var low := false
		var flying := 0
		thrown += had - yong.ledger.entries
		had = yong.ledger.entries
		for child: Node in ProjectilePool.container().get_children():
			var shot := child as Projectile
			if not shot.active or shot.spec.source_id != &"yong_paper":
				continue
			flying += 1
			var gap := (player.global_position.x - shot.global_position.x) * signf(shot.velocity.x)
			if gap > -12.0 and gap < ahead:
				ahead = gap
				toward = -signf(shot.velocity.x)
				low = player.global_position.y - shot.global_position.y < 20.0 or not player.is_on_floor() and shot.global_position.y > yong.global_position.y - 20.0
		seen = seen + 1 if yong.ledger.is_lined_up() or flying > 0 else 0
		quiet = quiet + 1 if flying == 0 and not yong.is_kind_active(&"close_book") else 0
		if quiet > 10:
			break
		_hold(&"move_down", way == "duck" and seen > REACT and not (low and ahead < 60.0))
		_hold(&"jump", way == "duck" and seen > REACT and low and ahead < 24.0)
		if way == "dash":  # 紙還沒到就先跑開，留出衝過去的位置（貼著他衝不過去，他的身體擋著）；紙到面前才回頭衝
			var aside := player.global_position.x - yong.global_position.x
			var go := toward if ahead < 30.0 else signf(aside) if absf(aside) < ROOM_TO_DASH else 0.0
			_hold(&"move_left", go < 0.0)
			_hold(&"move_right", go > 0.0)
			_hold(&"dash", seen > REACT and ahead > 0.0 and ahead < 24.0 and i % 4 < 2)
	for action: StringName in [&"move_down", &"jump", &"dash", &"move_left", &"move_right"]:
		Input.action_release(action)
	player.health.damaged.disconnect(count)
	await suite.physics_frames(20)
	return [hits.size(), thrown, "" if hits.is_empty() else "; " + " ".join(hits)]


static func _hold(action: StringName, on: bool) -> void:
	if on and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not on and Input.is_action_pressed(action):
		Input.action_release(action)
