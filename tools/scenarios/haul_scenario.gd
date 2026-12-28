class_name HaulScenario
extends ScenarioBase
## 後巷被老鬼追（NE-559）：用真的輸入從頭跑到地下室門口，數七段各被抓幾次、各花幾秒。
## --skill= 選操作的人：careless 完全不看他、average 會漏看、反應慢半拍、careful 幾乎都看到。
## walk 是老鬼不抓人、一路走到底，給看地圖的短片用（BG-163）。
## --runs= 跑幾次（每次換亂數），--seed= 從哪個亂數開始，--from= 從第幾段開始（0～6），--seconds= 每次最長秒數。
## --play=sweep 不玩，七段各拍一張拉遠的圖，再拍每一樣能動的東西動手前後。--play=fight 站著開槍、揮刀，看他怎麼擋。
## --lantern=take 帶著他的燈籠跑，他走近時站著吹熄（NE-614）。
## 每次一行寫進 runs.csv，最後印平均。

const LEVEL := "res://data/levels/ch5_basement_stair.tres"
## 看到光或他張手會不會有反應、反應要幾秒、會不會動手用旁邊的東西、被扛起來會不會掙脫；idles 是走到一個地方停下來看一下的機會。
const PEOPLE := {
	"careless": {"idles": 0.15, "sees": 0.0, "delay": 0.5, "uses": 0.0, "frees": 0.0},
	"average": {"idles": 0.35, "sees": 0.65, "delay": 0.34, "uses": 0.5, "frees": 0.5},
	"careful": {"idles": 0.2, "sees": 0.95, "delay": 0.24, "uses": 0.9, "frees": 1.0},
	"walk": {"idles": 0.0, "sees": 0.0, "delay": 0.5, "uses": 0.0, "frees": 0.0},
}
## 每一段要經過的地方：[欄, 地面列]。
const ROUTES := [
	[[19, 18], [21, 15], [25, 18], [42, 18], [48, 18], [55, 18], [60, 18]],
	[[74, 24], [100, 24], [106, 24]],
	[[138, 24], [140, 21], [144, 17], [148, 13]],
	[[161, 13], [164, 10], [175, 13], [184, 13]],
	[[188, 13], [206, 22], [212, 22]],
	[[236, 31], [242, 32], [263, 40], [266, 40]],
	[[275, 40], [289, 40]],
]

var _who: Dictionary
var _dice := RandomNumberGenerator.new()
var _seconds := 90.0
var _elapsed := 0.0
var _haul: HaulEncounter
var _with_lantern := false
var _route: Array = []
var _next := 0
var _part := -1
var _phase := -1
var _react_in := INF
var _reacts := false
var _uses := {}
var _stuck := 0.0
var _last_x := 0.0
var _tick := 0
var _jump_left := 0.0
var _wait_left := 0.0
## 每次一行；HaulPlaySuite 看有沒有跑完、最近兩次被抓差幾秒。
var rows := PackedStringArray()
var results: Array[Dictionary] = []
var _log := PackedStringArray(["run,time,phase,stretch,x,y,his_x,his_y"])


func run() -> void:
	var args := {"play": "run", "skill": "average", "runs": "1", "from": "0", "seed": "1", "seconds": "90", "lantern": ""}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=")
		if pair.size() == 2 and args.has(pair[0]):
			args[pair[0]] = pair[1]
	_seconds = float(args["seconds"])
	_with_lantern = args["lantern"] == "take"
	if _with_lantern:
		Story.auto_skip = false   # 第一次吹熄時她說的那句也要拍到
	rows = PackedStringArray(["seed,seconds,grabs,seconds_each,set_down,finished,closest_grabs,health_lost"])
	if args["play"] == "sweep":
		if await _enter(0):
			await _whole_alley()
		await finish()
		return
	if args["play"] == "fight":
		if await _enter(0):
			await _fight()
		await finish()
		return
	await count(args["skill"], int(args["runs"]), int(args["seed"]), int(args["from"]))
	for pair: Array in [["runs.csv", rows], ["events.csv", _log]]:
		var file := FileAccess.open(out_dir.path_join(pair[0]), FileAccess.WRITE)
		if file != null:
			file.store_string("\n".join(pair[1] as PackedStringArray))
	if OS.has_feature("movie"):
		await wait(5.0)   # 錄影時把他道別那一段也錄完
	await capture("last")
	await finish()


## 站著不跑，對他開槍、揮刀：傘擋子彈、側身讓刀，每 0.1 秒一張。
func _fight() -> void:
	player.teleport_to(Vector2(30.5, 18.0) * 16.0)
	snap_camera()
	for blade: bool in [false, true]:
		if blade:
			_hold(&"weapon_melee", true)
		_haul.stretch = 0
		_haul._exit = _haul._part()["exits"][0]
		_haul._move = "grab"
		_haul.porter.visible = true
		_haul._safe = 30.0
		_haul._place((26.0 if blade else 38.0) * 16.0, 18)
		_haul._land()
		for i in 26:
			_aim(_haul.porter.actor.position + Vector2(0.0, -34.0))
			_hold(&"melee" if blade else &"shoot", i % 6 < 2)
			await wait(0.1)
			await capture("%s_%02d" % ["blade" if blade else "gun", i])
		_release()


## 跑幾次，回傳每一段平均被抓幾次；HaulPlaySuite 也用這個。
func count(skill: String, runs: int, first_seed := 1, from := 0) -> Array[float]:
	_who = PEOPLE[skill]
	var sums: Array[float] = []
	sums.resize(ROUTES.size())
	for i in runs:
		_dice.seed = first_seed + i
		seed(_dice.seed)
		if not await _enter(from):
			return []
		var one: Dictionary = await _one_run(i)
		results.append(one)
		rows.append("%d,%.1f,%s,%s,%d,%s,%.1f,%d,%.2f" % [_dice.seed, _elapsed, " ".join(one["grabs"].map(str)),
				" ".join(one["seconds"].map(func(time: float) -> String: return "%.1f" % time)), _haul.carried, one["done"], one["closest"], one["hurt"], one["seen"]])
		print("[Haul] ", skill, " ", rows[-1])
		for part in sums.size():
			sums[part] += one["grabs"][part]
		if i + 1 < runs:
			level.queue_free()
			await settle(4)
	var average: Array[float] = []
	average.assign(sums.map(func(sum: float) -> float: return sum / runs))
	print("[Haul] %s %d 次：每段平均被抓 %s 次" % [skill, runs, average])
	return average


func _enter(from: int) -> bool:
	GameState.start_new_run(GameState.difficulties[1])
	_reach_this_quest()
	if _with_lantern:
		GameState.set_flag(LanternLoop.CHOICE, "take")
		StoryItems.acquire(LanternLoop.ITEM, false)
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.loadout.refill_all()
	_haul = level.get_node_or_null(^"Haul")
	if _haul == null or _haul.porter == null:
		push_error("[Haul] 後巷裡沒有搬運戰")
		return false
	AimInput.set_virtual_gamepad(player, true)
	_part = -1
	_phase = -1
	_elapsed = 0.0
	if from > 0:
		var entry: Array = _haul._spec["stretches"][from]["entry"]
		player.teleport_to(Vector2(float(entry[0]) * 16.0 + 8.0, level._layout.floor_below(int(entry[0]), int(entry[1]) - 1) - 6.0))   # 入口可能在坡上
		snap_camera()
	return true


func _one_run(index: int) -> Dictionary:
	var health := player.health.current
	var grabs := ROUTES.map(func(_part: Array) -> int: return 0)
	var spent := ROUTES.map(func(_part: Array) -> float: return 0.0)
	var closest := INF
	var last := -INF
	var seen := 0.0
	var began := _elapsed
	while _elapsed < _seconds and _haul.phase not in [HaulEncounter.Phase.FAREWELL, HaulEncounter.Phase.GONE]:
		await get_tree().physics_frame
		var delta := get_physics_process_delta_time()
		_elapsed += delta
		spent[_haul.stretch] += delta
		seen += delta * int(_in_view())
		if _haul.phase != _phase:
			if _haul.phase == HaulEncounter.Phase.CARRY:
				grabs[_haul.stretch] += 1
				closest = minf(closest, _elapsed - last)
			elif _phase == HaulEncounter.Phase.CARRY:
				last = _elapsed
			_new_phase()
			_log.append("%d,%.2f,%s,%d,%.1f,%.1f,%.1f,%.1f" % [index, _elapsed, HaulEncounter.Phase.keys()[_phase], _haul.stretch,
					player.global_position.x / 16.0, player.global_position.y / 16.0, _haul._x() / 16.0, _haul.porter.actor.position.y / 16.0])
		if _who == PEOPLE["walk"]:
			_haul._safe = 9.0
		_play(delta)
	_release()
	if _haul.phase not in [HaulEncounter.Phase.FAREWELL, HaulEncounter.Phase.GONE]:
		print("[Haul] 沒跑完：在 (%.1f, %.1f)，要去 %s，%s，鎖定 %s，樹暫停 %s，狀態 %s" % [player.global_position.x / 16.0, player.global_position.y / 16.0, _route[_next],
				HaulEncounter.Phase.keys()[_haul.phase], GameplayLock.is_locked(), get_tree().paused, Player.State.keys()[player.state]])
		print("\n".join(_log.slice(maxi(0, _log.size() - 25))))
	return {"grabs": grabs, "seconds": spent, "closest": closest if closest < INF else -1.0, "hurt": health - player.health.current, "seen": seen / maxf(0.01, _elapsed - began),
			"done": _haul.phase in [HaulEncounter.Phase.FAREWELL, HaulEncounter.Phase.GONE]}


## 他是不是真的看得到：站在畫面裡，不是只聽得到聲音。
func _in_view() -> bool:
	var porter := _haul.porter
	var at := porter.actor.get_global_transform_with_canvas().origin
	return porter.visible and porter.shown > 0.5 and Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).has_point(at)


## 前面的主線都算做完，右上角的目標才會是這一段的。
func _reach_this_quest() -> void:
	for file in DirAccess.get_files_at("res://data/story"):
		var story: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/" + file)) if file < "ch6" and file.ends_with(".json") else null
		for quest: Dictionary in (story.get("quests", []) if story is Dictionary else []):
			if quest["id"] == "ch5_basement_avoidance":
				return
			GameState.set_flag(StringName(str(quest.get("complete_flag", ""))))
			for step: Dictionary in quest.get("steps", []):
				GameState.set_flag(StringName(str(step.get("complete_flag", ""))))


func _whole_alley() -> void:
	level.hud.visible = false
	_haul.set_physics_process(false)
	_haul.porter.visible = false
	var far := Camera2D.new()
	far.zoom = Vector2.ONE * 640.0 / (60.0 * 16.0)
	level.add_child(far)
	for i in ROUTES.size():
		var part: Dictionary = _haul._spec["stretches"][i]
		var middle := (float(part["from"]) + float(part["end"])) * 0.5
		player.teleport_to(Vector2(float(part["entry"][0]) + 0.5, float(part["entry"][1])) * 16.0 + Vector2(0.0, -2.0))
		far.position = Vector2(middle, (float(ROUTES[i][0][1]) + float(ROUTES[i][-1][1])) * 0.5 - 6.0) * 16.0
		far.make_current()
		far.reset_smoothing()
		await settle(40)
		await capture("part_%d" % (i + 1))
	far.enabled = false
	# 每一樣擋路的東西：動手之前與之後（BG-163）。
	for block in _haul._blocks:
		player.teleport_to(block.position + Vector2(-44.0, 0.0))
		snap_camera()
		await settle(40)
		await capture("block_%s_1" % block.id)
		if block.kind == &"shutter":
			block._raised = true
			await settle(50)
			await capture("block_%s_half" % block.id)
			block.mend()
		else:
			block.try_use(block.position)
			await settle(40)
			await capture("block_%s_2" % block.id)


func _hold(action: StringName, on: bool) -> void:
	if on and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not on and Input.is_action_pressed(action):
		Input.action_release(action)


func _release() -> void:
	for action: StringName in [&"move_right", &"move_left", &"jump", &"move_down", &"interact"]:
		_hold(action, false)


func _aim(at: Vector2) -> void:
	var toward := player.aim_origin().direction_to(at)
	for pair: Array in [[&"aim_right", toward.x], [&"aim_left", -toward.x], [&"aim_down", toward.y], [&"aim_up", -toward.y]]:
		Input.action_press(pair[0], clampf(pair[1], 0.0, 1.0) * 0.55)


## 每次他換一個動作，看這個人有沒有注意到、多久之後才反應。
func _new_phase() -> void:
	_phase = _haul.phase
	if _phase in [HaulEncounter.Phase.GLOW, HaulEncounter.Phase.TELL, HaulEncounter.Phase.ROPE]:
		_reacts = _dice.randf() < float(_who["sees"])
		_react_in = maxf(0.12, _dice.randfn(float(_who["delay"]), 0.09)) + (0.5 if _phase == HaulEncounter.Phase.GLOW else 0.0)
	elif _phase == HaulEncounter.Phase.CARRY:
		_reacts = _dice.randf() < float(_who["frees"])
		_react_in = 0.7
	elif _phase in [HaulEncounter.Phase.ACT, HaulEncounter.Phase.LEAVE]:
		_part = -1   # 被放下來了：重新挑一條路


func _choose() -> void:
	_part = _haul.stretch
	_route = ROUTES[_part]
	_next = 0
	var row := player.global_position.y / 16.0
	while _next < _route.size() - 1 and float(_route[_next][0]) < player.global_position.x / 16.0 + 0.5:
		_next += 1
	while _next > 0 and row > float(_route[_next][1]) + 5.6:   # 太高跳不上去：回到上一個踏得到的地方
		_next -= 1
	_wait_left = 0.0


func _solid(x: int, y: int) -> bool:
	return _haul._cell(Vector2i(x, y)) == "#"


func _stands(x: int, y: int) -> bool:
	return _haul._cell(Vector2i(x, y)) in ["#", "="]


func _play(delta: float) -> void:
	_tick += 1
	_react_in -= delta
	var P := HaulEncounter.Phase
	if _haul.phase in [P.CARRY, P.LOWER, P.FADE, P.ACT, P.PULL]:
		_release()
		if _haul.phase == P.CARRY and _reacts and _react_in <= 0.0:
			_hold(&"interact", _tick % 10 < 5)
		return
	if _part != _haul.stretch:
		_choose()
	if _with_lantern and player.is_on_floor() and _haul.stretch in [0, 3] and (level.get_node(^"LanternLoop") as LanternLoop).can_blow():
		_release()
		_hold(&"interact", _tick % 10 < 5)
		return
	var at := player.global_position / 16.0
	var row := roundi(at.y)
	var column := floori(at.x)
	var his := _haul._x() - player.global_position.x
	var near := _haul._on_his_floor()
	var goal: Array = _route[_next]
	var dx := float(goal[0]) + 0.5 - at.x
	if player.is_on_floor() and (absf(dx) < 0.8 and absf(float(goal[1]) - at.y) < 1.3 or dx < -1.5 and row <= int(goal[1])):
		_next = mini(_next + 1, _route.size() - 1)
		if _dice.randf() < float(_who["idles"]):
			_wait_left = _dice.randf_range(0.3, 1.1)
		goal = _route[_next]
		dx = float(goal[0]) + 0.5 - at.x
	var way := 1 if dx > 0.0 else -1
	_wait_left -= delta
	var go := absf(dx) > 0.3 and (_wait_left <= 0.0 or not player.is_on_floor())
	var jump := false
	var crouch := false
	if player.is_on_floor():
		var above := row - int(goal[1])
		var edge := not _stands(column + way, row) and not _stands(column + way, row + 1) and not _stands(column + way, row - 1)
		var step := _solid(column + way, row - 1) and not _solid(column + way, row - 4)
		jump = above >= 2 and absf(dx) < 4.2 and not _solid(column, row - 4) or edge and int(goal[1]) <= row + 1 or step
		if int(goal[1]) > row + 1 and absf(dx) < 0.7 and _haul._cell(Vector2i(column, row)) == "=":
			crouch = true
			jump = true
	crouch = crouch or _solid(column, row - 3) or _solid(column + way, row - 3) and not _solid(column + way, row - 2)
	if _haul.phase in [P.TELL, P.LUNGE] and _reacts and _react_in <= 0.0 and near and absf(his) < 104.0:
		jump = true
		_reacts = false
	if _haul.phase == P.ROPE and _reacts and _react_in <= 0.0 and absf(_haul._rope_tip - player.global_position.x) < 60.0:
		jump = true
		_reacts = false
	for body in _haul._helpers:
		jump = jump or body.visible and absf(body.actor.position.x - player.global_position.x - 20.0) < 20.0 and player.is_on_floor()
	# 捲門一定要抬起來才過得去，過去之後和推得倒的東西一樣，看這個人會不會動手
	var use := false
	for block in _haul._blocks:
		var off := player.global_position.x - block.area.get_center().x
		if block.kind == &"shutter" and absf(off) < 34.0 and absf(player.global_position.y - block.area.end.y) < 20.0 and block.gap > 0.0 and block.tile() == "":
			crouch = true
			jump = false
		if not block.in_reach():
			continue
		if not _uses.has(block):
			_uses[block] = _dice.randf() < float(_who["uses"])
		if block.kind != &"shutter":
			use = use or _uses[block] and _tick % 8 < 4
		elif block.tile() == "#" and off < 0.0:
			use = _tick % 90 > 4
			go = false
			jump = false
		elif off > 0.0 and block.tile() == "":
			use = use or _uses[block] and _tick % 8 < 4
	if jump and player.is_on_floor() and _jump_left <= 0.0:
		_jump_left = 0.3 if not crouch else 0.05   # 秒：測試一秒跑的格數比遊戲多
	_jump_left -= delta
	_stuck = 0.0 if absf(player.global_position.x - _last_x) > 0.3 else _stuck + delta
	_last_x = player.global_position.x
	if _stuck > 1.6:
		_stuck = 0.0
		_choose()
	_hold(&"interact", use)
	_hold(&"move_right", go and way > 0)
	_hold(&"move_left", go and way < 0)
	_hold(&"move_down", crouch)
	_hold(&"jump", _jump_left > 0.0)
	_aim(player.aim_origin() + Vector2(200.0 * way, 0))
