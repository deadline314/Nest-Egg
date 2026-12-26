extends Node
## 開發工具：每一種走法各走幾秒，逐格記下身體、頭、腳、大腿（NE-704）。
##   godot --headless --fixed-fps 60 --path . res://tools/scene_motion/walk_survey.tscn -- --out=<資料夾> [--only=walk_to,move,level] [--people=rin,old_k]
## 每種走法一個 .csv，欄位見 tests/helpers/walk_watch.gd，結果印在畫面上

const WalkWatch := preload("res://tests/helpers/walk_watch.gd")
const LEVEL := "res://data/levels/ch2_loading.tres"
const PACES := {"slow": 56.0, "jog": 100.0, "run": INF}
const MOVE_SPEEDS := {"creep": 0.6, "stroll": 1.1, "walk": 1.6, "brisk": 2.2}  ## 每秒幾個腿長

var _out := ""
var _only: PackedStringArray = ["walk_to", "move", "level"]
var _people: PackedStringArray = ["rin", "old_k", "ali", "ah_po", "egret"]


func _ready() -> void:
	process_priority = 1000
	process_physics_priority = 1000
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--out": _out = value
			"--only": _only = value.split(",", false)
			"--people": _people = value.split(",", false)
	if DirAccess.make_dir_recursive_absolute(_out) != OK:
		push_error("[walk_survey] 建不了資料夾 %s" % _out)
	if _only.has("walk_to"):
		await _walk_to()
	if _only.has("move"):
		for person in _people:
			for pace: String in MOVE_SPEEDS:
				await _move(person, pace)
	if _only.has("level"):
		await _level()
	print("WALK_SURVEY_DONE")
	get_tree().quit()


func _stage(steps: Array) -> CutscenePlayer:
	var player := CutscenePlayer.new()
	add_child(player)
	player.play(&"walk_survey", {"steps": [{"do": "scene", "id": "ch1_pawnshop_shop_dawn", "pos": [60, 256.5], "zoom": 1.4, "fade": 0}] + steps + [{"do": "wait", "time": 30.0}]})
	return player


func _walk_to() -> void:
	var player := _stage([{"do": "actor", "id": "rin", "kind": "rin", "pos": [320, 292], "facing": -1, "scale": 2.0, "pose": "idle"},
		{"do": "play", "game": "walk_to", "id": "rin", "to": -120, "range": [-128, 330], "text": "", "prompt": "停"}])
	for i in 60:
		await get_tree().process_frame
	var actor := player.actor_named(&"rin")
	var watch := WalkWatch.new(actor.rig, actor.get_parent())
	Input.action_press(&"move_left")
	for i in 340:
		await get_tree().process_frame
		watch.take(get_process_delta_time(), actor.facing, actor.position.x, player.cam_pos.x)
	Input.action_release(&"move_left")
	for i in 40:
		await get_tree().process_frame
		watch.take(get_process_delta_time(), actor.facing, actor.position.x, player.cam_pos.x)
	_save("walk_to", watch)
	player.cancel()
	player.queue_free()
	await get_tree().process_frame


func _move(person: String, pace: String) -> void:
	var player := _stage([{"do": "actor", "id": person, "kind": person, "pos": [-120, 292], "facing": 1, "scale": 2.0, "pose": "idle"}])
	for i in 60:
		await get_tree().process_frame
	var actor := player.actor_named(StringName(person))
	if actor == null or actor.rig == null:
		push_error("[walk_survey] 沒有這個人：%s" % person)
		player.queue_free()
		return
	var watch := WalkWatch.new(actor.rig, actor.get_parent())
	var time := 4.0
	player._do_move({"do": "move", "id": person, "to": [-120.0 + actor.rig.animator._leg_length * actor.rig.body_scale() * actor.scale.y * float(MOVE_SPEEDS[pace]) * time, 292], "time": time})
	for i in 270:
		await get_tree().process_frame
		watch.take(get_process_delta_time(), actor.facing, actor.position.x)
	_save("move_%s_%s" % [person, pace], watch)
	player.cancel()
	player.queue_free()
	await get_tree().process_frame


func _level() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	var level := Level.new()
	var data := (load(LEVEL) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	data.story_triggers = PackedStringArray()
	level.configure(data)
	add_child(level)
	for i in 40:
		await get_tree().process_frame
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	var player := level.player
	player.health.setup(999, 0.0)
	AimInput.set_virtual_gamepad(player, true)
	AimInput.restore_direction(Vector2.RIGHT)
	var start := player.global_position
	for pace: String in PACES:
		player.global_position = start
		player.velocity = Vector2.ZERO
		for i in 90:
			await get_tree().physics_frame
		var rig := player.find_children("*", "CharacterRig", true, false)[0] as CharacterRig
		var watch := WalkWatch.new(rig, player.get_parent())
		Input.action_press(&"move_right")
		for i in 200:
			player.pace_limit = PACES[pace]
			await get_tree().process_frame
			watch.take(get_process_delta_time(), player.facing, player.position.x)
		Input.action_release(&"move_right")
		player.pace_limit = INF
		_save("level_%s" % pace, watch)


func _save(label: String, watch: WalkWatch) -> void:
	var file := FileAccess.open(_out.path_join(label.replace("/", "-") + ".csv"), FileAccess.WRITE)
	if file == null:
		push_error("[walk_survey] 寫不了 %s" % _out.path_join(label.replace("/", "-") + ".csv"))
		return
	file.store_string(watch.csv())
	print("WALK_SURVEY %s %s" % [label, JSON.stringify(watch.report())])
