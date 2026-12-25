extends ScenarioBase
## 主角真的走過一段路，看路上的小戲（ST-90）。敵人清掉、對話照常演；用 --write-movie 錄，或加 --every=秒 連拍。
##   --scenario=street_walk --level=ch1_street --row=51 --walk=30,46*9,62/180,191*9,202
## --aim=left 往左瞄（鏡頭跟著往左看）。--flag=<旗標> 開演前就有的旗標。--walk 用 / 分段（每段開頭瞬移到第一欄），逗號是接著走到的欄，*秒數是在那裡停多久，欄前面加 ^ 是跳過去（BG-167）。

var _level_id := "ch1_street"
var _row := 51
var _walk := "30,46*9,62"
var _every := 0.0
var _flag := &""
var _aim := "aim_right"


func run() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=", true, 1)
		match pair[0]:
			"--level": _level_id = pair[1]
			"--row": _row = int(pair[1])
			"--walk": _walk = pair[1]
			"--every": _every = float(pair[1])
			"--aim": _aim = "aim_" + pair[1]
			"--flag": _flag = StringName(pair[1])
	Story.auto_skip = false
	GameState.start_new_run(GameState.difficulties[1])
	if _flag != &"":
		GameState.set_flag(_flag, true)
	var data := (load("res://data/levels/%s.tres" % _level_id) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	data.story_triggers = PackedStringArray()
	level = Level.new()
	level.configure(data)
	add_child(level)
	await settle(20)
	player = level.player
	player.health.setup(999, 0.0)
	await clear_enemies()
	# 有視窗時準心讀系統游標（使用者正在用的滑鼠），鏡頭會偏到一邊；改用虛擬搖桿往前瞄。
	AimInput.set_virtual_gamepad(player, true)
	Input.action_press(_aim)
	level.hud.crosshair.modulate.a = 0.0
	if _every > 0.0:
		_shoot()
	for leg in _walk.split("/"):
		var stops := leg.split(",")
		player.global_position = Vector2((float(stops[0]) + 0.5) * 16.0, (_row + 1) * 16.0 - 1.0)
		player.velocity = Vector2.ZERO
		snap_camera()
		await wait(0.6)
		for stop in stops.slice(1):
			await _go((float(stop.get_slice("*", 0).trim_prefix("^")) + 0.5) * 16.0, stop.begins_with("^"))
			if "*" in stop:
				await wait(float(stop.get_slice("*", 1)))
	for act: Node in level.find_children("*", "StreetAct", true, false):
		print("ACT %s done=%s" % [act.name, act.done])
	_every = 0.0
	await finish()


func _go(x: float, leap := false) -> void:
	var action := &"move_right" if x > player.global_position.x else &"move_left"
	var side := signf(x - player.global_position.x)
	Input.action_press(action)
	if leap:
		Input.action_press(&"jump")
	for i in 900:
		if not is_instance_valid(player) or (x - player.global_position.x) * side <= 0.0:
			break
		await get_tree().physics_frame
	Input.action_release(action)
	Input.action_release(&"jump")


func _shoot() -> void:
	var count := 0
	while _every > 0.0 and is_inside_tree():
		await wait(_every)
		if _every > 0.0:
			capture("walk_%03d" % count)
		count += 1
