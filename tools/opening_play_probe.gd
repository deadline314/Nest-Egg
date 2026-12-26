extends "res://tools/prologue_play_probe.gd"
## 開場第一圈的真輸入探針（NE-637）：從 Main 的新遊戲開始，屋頂 → 湯票 → 當舖的選擇與換電池 → 滑步過蒸汽 → 第一場 → 封住的路口 →
## 回店裡接電話 → 飯桌的門打開。最後印出「實際玩的秒數 + 演出照正常速度看完的秒數」。
## 用法：godot --headless --fixed-fps 60 --path . res://tools/opening_play_probe.tscn -- --save-dir=<絕對路徑>

const RouteWalk := preload("res://tools/route_walk_probe.gd")
const PadPlay := preload("res://tools/pad_play_probe.gd")
const ROOF := "res://data/levels/ch1_opening_roof.tres"
const SHOP := "res://data/levels/ch1_pawnshop.tres"
const STREET := "res://data/levels/ch1_street.tres"
## 屋頂上收帳人在這一步的前面，先打倒他再往前。
const FIGHT_BEFORE := "收帳人那頭的冷氣管"

var _begun := 0


func _granted() -> Array[StringName]:
	return []


func _first_level() -> String:
	return ROOF


func _run() -> void:
	Story.scene_started.connect(func(id: StringName, _mode: StringName) -> void: _played.append(id))
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	if not _save_dir.is_empty():
		_main.set("_run_store", RunSaveStore.new(_save_dir.path_join("slot.json")))
	add_child(_main)
	get_tree().physics_frame.connect(func() -> void:
		if _player() != null:
			PadPlay.wake_on_screen(_level()))
	await _frames(180)   # 開著視窗錄影時，標題要先淡入完才收得到「開始」
	while _main.call("_route_pending") or Transition.is_active():
		await _frames(1)
	_main.call("_on_start_requested", GameState.difficulties[1])
	if not await _arrive(ROOF):
		return _finish()
	_begun = Engine.get_physics_frames()
	for step: Array in RouteWalk.ROUTES["ch1_opening_roof"]["steps"]:
		if step[2] == FIGHT_BEFORE:
			await _fight(1)
		if step[0].x > 106 and not StoryItems.owns(OpeningErrand.ITEM):
			await _finish_story()
		await _step(step)
	_check(StoryItems.owns(OpeningErrand.ITEM), "the soup ticket was picked up on the way")
	await _leave(SHOP)
	_mark("in the shop")
	_check(await _wait_story(OpeningErrand.DASH), "the question is answered and the battery is changed")
	_check(not GameState.has_flag(OpeningErrand.DONE), "he waits for one slide")
	_check(absf(_player().global_position.x - OpeningErrand.STOOL) < 24.0, "she stands where she sat (%.0f)" % _player().global_position.x)
	while Time.get_ticks_msec() < HudRules._recent_combat_until:   # 「剛打過」算的是真的時間，這裡跑得比真的快
		await _frames(1)
	var hinted := false
	for i in 120:   # 櫃台邊一直有別的提示，這句也要看得到
		await _frames(1)
		hinted = hinted or _level().hud._controls_card.visible
	_check(hinted, "the slide hint is on screen beside the counter")
	await _walk_to(_door(STREET).global_position.x)
	await _press(&"interact")
	await _frames(20)
	_check(_played.has(OpeningErrand.TRY_FIRST), "the locked door makes him ask for one slide")
	await _finish_story()
	await _press(&"dash")
	_check(await _wait_story(OpeningErrand.DONE), "one slide in the shop finishes the errand")
	await _leave(STREET)
	_check(_played.find(&"ch1_b_street_in") >= 0 and _level().data.resource_path == STREET, "the umbrella is asked about at the door, before the street")
	_mark("on the street")
	var standing := _enemy_total()
	var health := _player().health.current
	await _step([Vector2i(41, 51), false, "蒸汽前"])
	await _dash_past(47)
	_check(_player().health.current >= health, "sliding past the steam costs nothing")
	for step: Array in [[Vector2i(62, 51), false, "樓梯口"], [Vector2i(43, 41), false, "樓梯轉彎處"], [Vector2i(65, 31), false, "上面那條街"]]:
		await _step(step)
	await _fight(2, 420.0)
	await _step([Vector2i(66, 31), false, "高台"])
	await _fight(2, 420.0)
	_mark("first fight over")
	await _step([Vector2i(79, 31), false, "封住的路口"])
	_check(await _wait_story(OpeningErrand.CHECKED), "she sees the junction is shut")
	for step: Array in [[Vector2i(43, 41), false, "樓梯轉彎處"], [Vector2i(62, 51), false, "樓梯口"], [Vector2i(41, 51), false, "蒸汽另一頭"]]:
		await _step(step)
	await _step([Vector2i(5, 51), false, "店門口"])
	var left := _enemy_total()
	_check(left < standing, "some of them are down (%d of %d left)" % [left, standing])
	await _leave(SHOP)
	_check(await _wait_story(OpeningErrand.CALLED[1]), "Egret calls once he has heard about the junction")
	_check(Story.scene_available(&"ch1_b_dinner"), "dinner can start")
	_mark("the circle is closed")
	await _walk_to(OpeningErrand.STOOL)   # 剛走進來的那扇門要先離開一步才會再開
	await _leave(STREET)
	_check(_enemy_total() == left, "the beaten ones are still down when she comes back (%d, was %d)" % [_enemy_total(), left])
	_check(GameState.deaths == 0, "nobody dies on the way (%d)" % GameState.deaths)
	_finish()


func _enemy_total() -> int:
	return get_tree().get_nodes_in_group(&"enemies").filter(func(node: Node) -> bool: return not (node as Enemy).is_dying()).size()


func _door(path: String) -> Portal:
	for node in _level().find_children("*", "Portal", true, false):
		if (node as Portal).data.target_level == path:
			return node
	return null


func _finish() -> void:
	print("OPENING_PLAY_PROBE failures=%d" % _failures)
	_main.call("_quit", 1 if _failures > 0 else 0)


func _mark(what: String) -> void:
	var play := (Engine.get_physics_frames() - _begun) / 60.0
	var told := 0.0
	for id in _played:
		told += CutsceneChecker.estimate_seconds(Story._scenes[String(id)]) if Story._scenes.has(String(id)) else 0.0
	print("TIME %s: play %.0f s + scenes %.0f s, hp %d, played %s" % [what, play, told, _player().health.current if _player() != null else -1, _played])


func _arrive(path: String) -> bool:
	for i in LIMIT:
		if _level() != null and _level().data.resource_path == path and _player() != null:
			await _frames(30)
			return true
		await _frames(1)
	_check(false, "arrives in %s" % path.get_file())
	return false


func _step(step: Array) -> void:
	var there := false
	for attempt in 3:   # 走到一半有人說話或打來電話時，聽完再走
		await _finish_story()
		there = await RouteWalk._drive(_level(), step[0], step[1], step[3] if step.size() > 3 else INF)
		if there:
			break
		print("  stopped at %s on the way to %s: playing %s, control %s" % [_player().global_position / 16.0, step[2], _played.slice(-1), _player().state])
	_check(there, "reaches %s %s (now at %s)" % [step[2], step[0], _player().global_position / 16.0])


## 走進通往 path 的出口再按互動。
func _leave(path: String) -> void:
	for node in _level().find_children("*", "Portal", true, false):
		var portal := node as Portal
		if portal.data.target_level != path:
			continue
		await _walk_to(portal.global_position.x)
		for attempt in 5:   # 走到門口時可能剛好有人說話
			await _finish_story()
			await _press(&"interact")
			await _frames(60)
			if _level() == null or _level().data.resource_path == path:
				break
			print("  door %s: x %.0f, player %.0f, open %s, playing %s" % [portal.data.id, portal.global_position.x, _player().global_position.x if _player() != null else -1.0,
					QuestMapIndex.portal_is_open(portal.data, GameState.world_flags), _played.slice(-1)])
		await _arrive(path)
		return
	_check(false, "%s has a way to %s" % [_level().data.id, path.get_file()])


func _wait_story(flag: StringName) -> bool:
	for i in 60:
		if GameState.has_flag(flag):
			return true
		await _finish_story()
		await _frames(10)
	return GameState.has_flag(flag)


## 蒸汽停下來就走，還在噴就滑過去。
func _dash_past(column: int) -> void:
	Input.action_press(&"move_right")
	await _press(&"dash")
	while _player() != null and _player().global_position.x < column * 16.0 and _player().state == Player.State.DASH:
		await _frames(1)
	Input.action_release(&"move_right")


## 對最近的敵人開槍，直到打倒 count 個或附近沒有敵人；最多 40 秒。
func _fight(count: int, reach := 700.0) -> void:
	var down := 0
	for i in 400:
		await _finish_story()
		var player := _player()
		var near := get_tree().get_nodes_in_group(&"enemies").filter(func(node: Node) -> bool:
			return not (node as Enemy).is_dying() and (node as Enemy).global_position.distance_to(player.global_position) < reach)
		if near.is_empty() or down >= count:
			break
		near.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.global_position.distance_squared_to(player.global_position) < b.global_position.distance_squared_to(player.global_position))
		var target := near[0] as Enemy
		_aim((target.global_position + Vector2(0, -24) - player.global_position - Vector2(0, -36)).normalized())
		Input.action_press(&"shoot")
		await _frames(6)
		Input.action_release(&"shoot")
		if not is_instance_valid(target) or target.is_dying():
			down += 1
	_aim(Vector2.ZERO)
