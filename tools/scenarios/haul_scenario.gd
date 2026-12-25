class_name HaulScenario
extends ScenarioBase
## 老鬼的搬運戰（NE-559）：用真的輸入跑過三段後巷，數每一段被抓幾次。
## --skill= 選操作的人：careless 完全不看他、average 會漏看、反應慢半拍、careful 幾乎都看到。
## walk 是老鬼不出來、一路走到底，給看地圖的短片用（BG-163）。
## --runs= 跑幾次（每次換亂數），--seed= 從哪個亂數開始，--from= 從第幾段開始（0～2），--seconds= 每次最長秒數。
## --play=sweep 不玩，三段後巷各拍一張拉遠的圖，再用平常的鏡頭站在每一種踩得到的東西上各拍一張。每次一行寫進 runs.csv，最後印平均。

const LEVEL := "res://data/levels/ch5_basement_stair.tres"
## 看到光或他張手會不會有反應、反應要幾秒、會不會動手用旁邊的東西、被扛起來會不會掙脫；idles 是走到一個地方停下來看一下的機會。
const PEOPLE := {
	"careless": {"idles": 0.15, "sees": 0.0, "delay": 0.5, "uses": 0.0, "frees": 0.0},
	"average": {"idles": 0.35, "sees": 0.65, "delay": 0.34, "uses": 0.5, "frees": 0.5},
	"careful": {"idles": 0.2, "sees": 0.95, "delay": 0.24, "uses": 0.9, "frees": 1.0},
	"walk": {"idles": 0.0, "sees": 0.0, "delay": 0.5, "uses": 0.0, "frees": 0.0},
}
## 每一段的下面那條與上面那條路：[欄, 地面列]。
const ROUTES := [
	[[[19, 18], [23, 18], [35, 18], [36, 15], [41, 18], [49, 18], [53, 19]],
	 [[14, 18], [16, 15], [18, 13], [26, 13], [30, 12], [34, 13], [36, 15], [38, 13], [42, 10], [47, 10], [49, 18], [53, 19]]],
	[[[63, 24], [77, 24], [81, 24], [95, 24], [104, 24], [107, 25]],
	 [[56, 18], [61, 18], [66, 18], [77, 18], [80, 18], [87, 18], [91, 18], [97, 18], [102, 18], [103, 24], [107, 25]]],
	[[[113, 28], [121, 28], [125, 29], [141, 32], [152, 36], [163, 36]],
	 [[108, 21], [113, 23], [119, 23], [122, 23], [128, 27], [136, 28], [146, 31], [154, 31], [163, 36]]],
]

var _who: Dictionary
var _dice := RandomNumberGenerator.new()
var _seconds := 90.0
var _elapsed := 0.0
var _haul: HaulEncounter
var _route: Array = []
var _next := 0
var _part := -1
var _high := false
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
	var args := {"play": "run", "skill": "average", "runs": "1", "from": "0", "seed": "1", "seconds": "90"}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=")
		if pair.size() == 2 and args.has(pair[0]):
			args[pair[0]] = pair[1]
	_seconds = float(args["seconds"])
	rows = PackedStringArray(["seed,seconds,grabs_1,grabs_2,grabs_3,seconds_1,seconds_2,seconds_3,set_down,finished,closest_grabs,health_lost"])
	if args["play"] == "sweep":
		if await _enter(0):
			await _whole_alley()
		await finish()
		return
	if args["play"] == "acts":
		await _acts()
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


## --play=acts：只演兩段換段，每半秒拍一張。
func _acts() -> void:
	await _enter(0)
	for at: Array in [["door", 52.6, 18.0], ["coat", 106.6, 24.0]]:
		EnemyEntrance.enabled = false
		_haul._vanish()
		_haul._set_phase(HaulEncounter.Phase.GONE)
		player.teleport_to(Vector2(at[1], at[2]) * 16.0)
		await wait(0.8)
		_haul._rest = 9.0
		_haul._set_phase(HaulEncounter.Phase.AWAY)
		EnemyEntrance.enabled = true
		for i in 25:
			await wait(0.5)
			await capture("act_%s_%02d" % [at[0], i])


## 跑幾次，回傳每一段平均被抓幾次；HaulPlaySuite 也用這個。
func count(skill: String, runs: int, first_seed := 1, from := 0) -> Array[float]:
	_who = PEOPLE[skill]
	var sums := [0.0, 0.0, 0.0]
	var clean := [0, 0, 0]
	for i in runs:
		_dice.seed = first_seed + i
		seed(_dice.seed)
		if not await _enter(from):
			return []
		var one: Dictionary = await _one_run(i)
		results.append(one)
		rows.append("%d,%.1f,%d,%d,%d,%.1f,%.1f,%.1f,%d,%s,%.1f,%d" % ([_dice.seed, _elapsed] + one["grabs"] + one["seconds"] + [_haul.carried, one["done"], one["closest"], one["hurt"]]))
		print("[Haul] ", skill, " ", rows[-1])
		for part in 3:
			sums[part] += one["grabs"][part]
			clean[part] += int(one["grabs"][part] == 0)
		if i + 1 < runs:
			level.queue_free()
			await settle(4)
	print("[Haul] %s %d 次：每段平均被抓 %.2f、%.2f、%.2f 次；沒被抓到的比例 %.0f%%、%.0f%%、%.0f%%" % ([skill, runs]
			+ sums.map(func(sum: float) -> float: return sum / runs) + clean.map(func(times: int) -> float: return 100.0 * times / runs)))
	var average: Array[float] = []
	average.assign(sums.map(func(sum: float) -> float: return sum / runs))
	return average


func _enter(from: int) -> bool:
	GameState.start_new_run(GameState.difficulties[1])
	_reach_this_quest()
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
	var grabs := [0, 0, 0]
	var spent := [0.0, 0.0, 0.0]
	var closest := INF
	var last := -INF
	while _elapsed < _seconds and _haul.phase not in [HaulEncounter.Phase.FAREWELL, HaulEncounter.Phase.GONE]:
		await get_tree().physics_frame
		var delta := get_physics_process_delta_time()
		_elapsed += delta
		spent[_haul.stretch] += delta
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
	return {"grabs": grabs, "seconds": spent, "closest": closest if closest < INF else -1.0, "hurt": health - player.health.current,
			"done": _haul.phase in [HaulEncounter.Phase.FAREWELL, HaulEncounter.Phase.GONE]}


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
	var far := Camera2D.new()
	far.zoom = Vector2.ONE * 640.0 / (62.0 * 16.0)
	level.add_child(far)
	var porter := _haul.porter
	for shot: Array in [[&"float", 34, 13, 0, 24.0, 18, 46.0], [&"over", 86, 18, 1, 78.0, 24, 0.0], [&"over", 134, 32, 2, 121.0, 28, 0.0]]:
		_haul.stretch = shot[3]
		var ground := float(shot[5]) * 16.0
		player.teleport_to(Vector2(float(shot[4]) * 16.0, ground - 2.0))
		far.position = Vector2([26.0, 80.0, 140.0][shot[3]] * 16.0, [17.0, 20.0, 29.0][shot[3]] * 16.0)
		far.make_current()
		far.reset_smoothing()
		_haul._place((float(shot[1]) + 0.5) * 16.0, shot[2], float(shot[6]))
		_haul._look(-1)
		porter.visible = true
		porter.take(shot[0], 0.0)
		_haul.phase = HaulEncounter.Phase.SWING if shot[0] == &"swing" else HaulEncounter.Phase.STALK
		_haul._time = 0.45
		_haul.queue_redraw()
		porter.show_body(0.0 if shot[3] == 2 else 1.0)
		porter.show_lantern(1.0)
		if shot[3] == 2:
			_haul._smoke_left = 4.0
			for i in 70:
				_haul._tick_smoke(1.0 / 60.0)
				await get_tree().physics_frame
		await settle(40)
		_haul.queue_redraw()
		await settle(3)
		await capture("alley_%d" % (int(shot[3]) + 1))
	# 平常玩的鏡頭：站在每一種踩得到的東西上（BG-163）。
	far.enabled = false
	porter.visible = false
	for at: Array in [[16, 15], [24, 13], [31, 13], [35, 18], [44, 10], [73, 21], [91, 18], [115, 23], [138, 28], [156, 31]]:
		player.teleport_to(Vector2(at[0] + 0.5, at[1]) * 16.0)
		player.velocity = Vector2.ZERO
		snap_camera()
		await settle(40)
		await capture("stand_%d_%d" % at)
	# 每一樣擋路的東西：動手之前與之後（BG-163）。
	for block in _haul._blocks:
		player.teleport_to(block.position)
		snap_camera()
		await settle(40)
		await capture("block_%s_1" % block.id)
		block.restore()
		block._left = 5.0 if float(HaulBlock.KINDS[block.kind][0]) > 0.0 else 0.0
		block._apply()
		await settle(30)
		await capture("block_%s_2" % block.id)
	# 他走在坡道上（BG-164）：兩隻腳都要踩在斜面上。
	player.teleport_to(Vector2(104.5, 24.0) * 16.0)
	snap_camera()
	_haul._place(109.5 * 16.0, 26)
	_haul._look(-1)
	porter.visible = true
	porter.show_body(1.0)
	porter.take(&"float", 0.0)
	porter.walking(true)
	for i in 3:
		await settle(12 if i > 0 else 45)
		await capture("porter_ramp_%d" % i)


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


func _choose(high: bool) -> void:
	_high = high
	_part = _haul.stretch
	_route = ROUTES[_part][1 if high else 0]
	_next = 0
	var row := player.global_position.y / 16.0
	while _next < _route.size() - 1 and float(_route[_next][0]) < player.global_position.x / 16.0 + 0.5:
		_next += 1
	if _next > 0 and row > float(_route[_next][1]) + 5.6:   # 太高跳不上去：回到上一個踏得到的地方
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
		_choose(_haul.stretch != 1 if _who == PEOPLE["walk"] else _dice.randf() < 0.5)   # 走上面那條，中間那段走廚房
	var at := player.global_position / 16.0
	var row := roundi(at.y)
	var column := floori(at.x)
	var his := _haul._x() - player.global_position.x
	var near := _haul._on_his_floor()
	# 看到光或看到他擋在前面：換一層
	if _haul.phase in [P.GLOW, P.ARRIVE] and _reacts and _react_in <= 0.0:
		_reacts = false
		if his > 0.0:
			_choose(not _high)
	var goal: Array = _route[_next]
	var dx := float(goal[0]) + 0.5 - at.x
	if absf(dx) < 0.8 and absf(float(goal[1]) - at.y) < 1.3 or dx < -1.5 and row <= int(goal[1]):
		_next = mini(_next + 1, _route.size() - 1)
		if _dice.randf() < float(_who["idles"]):
			_wait_left = _dice.randf_range(0.3, 1.1)
		goal = _route[_next]
		dx = float(goal[0]) + 0.5 - at.x
	if _haul.stretch == 1 and row == 18 and column >= 72 and column < 78 and _solid(78, 17):   # 門閂在另一邊閂著：從艙口下去走下面
		_choose(false)
		goal = [75, 24]
		dx = 75.5 - at.x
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
	for node: Node in get_tree().get_nodes_in_group(SuspendedLoad.GROUP):
		var crate := node as SuspendedLoad
		var ahead := (crate.global_position.x - player.global_position.x) * way
		jump = jump or not crate.is_hanging() and ahead > 0.0 and ahead < 44.0 and absf(crate.global_position.y - player.global_position.y) < 8.0
	# 旁邊有東西可以用：門閂與摺梯隨時會去開，擋路的東西等他追過來才用
	var use := false
	for block in _haul._blocks:
		if block.used or not block.in_reach():
			continue
		if not _uses.has(block):
			_uses[block] = _dice.randf() < float(_who["uses"])
		if block.kind == &"lift":
			use = true
			go = false
			continue
		var chased := near and _haul.phase in [P.STALK, P.TELL] and absf(his) < 230.0
		use = use or _uses[block] and (chased or block.kind in [&"bolt", &"ladder"]) and _tick % 8 < 4
	if jump and player.is_on_floor() and _jump_left <= 0.0:
		_jump_left = 0.3 if not crouch else 0.05   # 秒：測試一秒跑的格數比遊戲多
	_jump_left -= delta
	_stuck = 0.0 if absf(player.global_position.x - _last_x) > 0.3 else _stuck + delta
	_last_x = player.global_position.x
	if _stuck > 1.6:
		_stuck = 0.0
		_choose(not _high)
	_hold(&"interact", use)
	_hold(&"move_right", go and way > 0)
	_hold(&"move_left", go and way < 0)
	_hold(&"move_down", crouch)
	_hold(&"jump", _jump_left > 0.0)
	_aim(player.aim_origin() + Vector2(200.0 * way, 0))
