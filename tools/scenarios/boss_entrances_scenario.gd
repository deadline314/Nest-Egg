class_name BossEntrancesScenario
extends ScenarioBase
## 頭目登場（NE-577）：正式關卡裡，玩家用真的走路從正面或背後靠近一個頭目，讓他自己發現、演完、開打。
##   --fight=watchdog／yong／janus／atropos／thorn（清單在 tools/dev_jump/boss_fights.json）
##   --side=front（預設，直達用的那一側）／back（從另一側走過來）　--reduced 打開減少閃光、畫面震動調到 0
##   --shots=秒,秒,… 登場開始後這幾秒各存一張圖
## 每個物理影格印一行 ENTRANCE_TRACE：秒、頭目 x、離開打位置多遠、兩腳鞋底離地、鏡頭倍率、震動、玩家 x；
## 最後一行 ENTRANCE_RESULT 說有沒有演、有沒有開打、玩家能不能動、有沒有受傷、血條離他的頭多遠。
## 用法：godot res://tools/screenshot.tscn -- --out=<資料夾> --scenario=boss_entrances --fight=yong --side=back

const FIGHTS := "res://tools/dev_jump/boss_fights.json"
const WALK_LIMIT := 14.0
const BACK_TILES := 14
const TILE := 16.0

var _boss: PatternBoss
var _shake := 0.0


func run() -> void:
	var id := _option("--fight=", "yong")
	var back := _option("--side=", "front") == "back"
	var fight := {}
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(FIGHTS))["fights"]:
		if row["id"] == id:
			fight = row
	if fight.is_empty():
		_fail("沒有這一場：%s" % id)
		await finish()
		return
	var reduced := OS.get_cmdline_user_args().has("--reduced")
	Settings.use_storage("user://boss_entrances_settings.cfg")  # 不改使用者自己的設定檔
	Settings.set_reduce_flashes(reduced)
	Settings.set_feel_scale("shake", 0.0 if reduced else 1.0)
	Story.auto_skip = true
	EventBus.screen_shake.connect(func(px: float, _t: float, _d: Vector2, _o: Vector2) -> void: _shake = maxf(_shake, px))
	GameState.start_new_run(GameState.difficulties[1])
	for flag: String in fight.get("flags", {}):
		GameState.set_flag(StringName(flag), fight["flags"][flag], false)
	if id == "janus":
		GameState.set_flag(&"ch3_janus_intro_seen", true, false)
	level = Level.new()
	level.configure(load(str(fight["level"])) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is PatternBoss and String((node as Enemy).data.id) == str(fight["boss"]):
			_boss = node
	if _boss == null:
		_fail("%s 裡找不到 %s" % [fight["level"], fight["boss"]])
		await finish()
		return
	var post := _boss.global_position
	var side := 1.0 if back else -1.0
	var tiles := float(BACK_TILES) if back else float(fight["approach_tiles"])
	var stand := _stand(post, side, tiles)
	if not back and absf(stand.x - post.x) <= TILE * 4.0:
		stand = post - Vector2(tiles * TILE, 0.0)  # 路上擺著她跳得過的東西，照直達的位置站
	player.teleport_to(stand)
	snap_camera()
	print("ENTRANCE_START %s boss=%s player=%s" % [id, post, player.global_position])
	await _approach_and_watch(id, post, side)
	await finish()


## 從頭目往外找一格站得住的地方：最遠 tiles 格，遇到牆或沒有地板就近一點。
func _stand(post: Vector2, side: float, tiles: float) -> Vector2:
	var space := _boss.get_world_2d().direct_space_state
	var best := post + Vector2(side * TILE * 4.0, 0.0)
	for i in range(3, int(tiles) + 1):
		var at := post + Vector2(side * TILE * i, 0.0)
		var wall := PhysicsRayQueryParameters2D.create(post + Vector2(0, -20), at + Vector2(side * 8.0, -20), Layers.WORLD)
		var ground := PhysicsRayQueryParameters2D.create(at + Vector2(0, -20), at + Vector2(0, 24), Layers.WORLD)
		if not space.intersect_ray(wall).is_empty() or space.intersect_ray(ground).is_empty():
			break
		best = at
	return best


func _approach_and_watch(id: String, post: Vector2, side: float) -> void:
	var toward := &"move_left" if side > 0.0 else &"move_right"
	var away := &"move_right" if side > 0.0 else &"move_left"
	var shots := _option("--shots=", "").split_floats(",", false)
	var clock := 0.0
	var played := 0.0
	var longest := 0.0
	var worst := [-INF, INF]
	var leap := 0.0
	var last := _boss.global_position.x
	while clock < WALK_LIMIT and not _playing() and not _boss.is_awake():
		if not GameplayLock.is_locked():
			Input.action_press(toward)
		await get_tree().physics_frame
		clock += get_physics_process_delta_time()
	Input.action_release(toward)
	var started := _playing()
	var gap := absf(player.global_position.x - _boss.global_position.x)
	var health := player.health.current
	while _playing():
		await get_tree().physics_frame
		if not _playing():
			break
		played = _boss.entrance.time
		var feet := _feet()
		if not feet.is_empty() and _boss.is_on_floor():
			var low := maxf(feet[0], feet[1])
			worst = [maxf(worst[0], low), minf(worst[1], low)]
		longest = maxf(longest, absf(_boss.global_position.x - post.x))
		leap = maxf(leap, absf(_boss.global_position.x - last))
		last = _boss.global_position.x
		print("ENTRANCE_TRACE %s %.2f %.1f %.1f %s %.3f %.1f %.1f" % [id, played, _boss.global_position.x, _boss.global_position.x - post.x, feet, get_viewport().get_camera_2d().zoom.x, _shake, player.global_position.x])
		if not shots.is_empty() and played >= shots[0]:
			shots.remove_at(0)
			await RenderingServer.frame_post_draw
			capture("%s_%s_%.1f" % [id, _option("--side=", "front"), played])
	var ended := _boss.global_position.x - post.x
	var woke := 0.0
	while woke < 3.0 and not _boss.is_awake():
		await get_tree().physics_frame
		woke += get_physics_process_delta_time()
	var from := player.global_position.x
	Input.action_press(away)
	await wait(0.4)
	Input.action_release(away)
	var moved := absf(player.global_position.x - from)
	await wait(0.4)
	var bar := level.hud.boss_bar.get_global_rect()
	var head := _boss.get_global_transform_with_canvas() * Vector2(0.0, -_boss.data.body_size.y - 8.0)
	print("ENTRANCE_RESULT %s side=%s played=%s seconds=%.2f noticed_at=%.0f walked=%.1f widest=%.0f leap=%.1f awake=%s after=%.2f moved=%.0f hurt=%d shake=%.1f sole=%.1f..%.1f bar_bottom=%.0f head_top=%.0f focus_free=%s" % [
			id, _option("--side=", "front"), started, played, gap, ended, longest, leap, _boss.is_awake(), woke, moved, health - player.health.current, _shake,
			worst[1], worst[0], bar.end.y, head.y, (get_viewport().get_camera_2d() as LevelCamera)._presentation_owner == null])
	if not started or not _boss.is_awake() or moved < 4.0:
		_fail("%s 從 %s 沒有正常登場或開打" % [id, _option("--side=", "front")])
	await wait(0.6)


func _playing() -> bool:
	return is_instance_valid(_boss) and _boss.entrance != null and _boss.entrance.playing


## 兩腳鞋底比地面低多少像素（正＝陷進去、負＝懸空）；不是人形骨架的回傳空陣列。
func _feet() -> Array:
	if _boss.rig == null or not _boss.rig.has_bone(&"foot_front"):
		return []
	var out := []
	for foot in StanceAudit.FEET:
		var low := -INF
		for point in StanceAudit.sole_points(_boss.rig, foot):
			low = maxf(low, _boss.rig.to_global(point / _boss.rig.body_scale()).y - _boss.global_position.y)
		out.append(snappedf(low, 0.1))
	return out


func _option(flag: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(flag):
			return argument.trim_prefix(flag)
	return fallback


func _fail(text: String) -> void:
	failures += 1
	push_error("[BossEntrances] " + text)
