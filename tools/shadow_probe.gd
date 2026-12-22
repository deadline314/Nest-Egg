extends Node
## 陰影驗收截圖（BG-141）：同一地點、同一站位、停住的敵人，改動前後各跑一次就能逐張對照。
## 用法（原生 Forward+，用 tools/comfyui/gpu_lock.py 包住）：
##   godot --path . --resolution 1920x1080 res://tools/shadow_probe.tscn -- --out=<絕對資料夾> --tag=before
##     [--shots=gunner,sniper,cable,jump,walk,stairs,flash,broken] [--quality=high|medium|low]
##     [--at=<關卡>:<欄>[:<敵人 id>@<欄偏移>...]]   另外拍任一關卡的一個位置
##     [--row=<列>] 從這一列往下找地面（有天花板的室內要給）；[--flags=<旗標>,...] 進關卡前先成立的劇情旗標
## tour：每個關卡各拍兩處（全部關卡巡檢）。gunner／sniper／cable：使用者附圖的三個地點；jump、walk、stairs：連續畫面；flash：開槍與爆炸的那幾格；broken：打壞頭上的燈前後。

const CAPTURE := preload("res://tools/viewport_capture.gd")
const TIERS := {"low": LightQuality.Tier.LOW, "medium": LightQuality.Tier.MEDIUM, "high": LightQuality.Tier.HIGH}
const RIFLE := "res://data/weapons/rifle.tres"
## 關卡、主角的欄、敵人（id、欄、從哪一列往下找地面）、主角面向。
const SPOTS := {
	"gunner": {"level": "ch4_factory_approach", "column": 58.0, "row": 16, "face": -1.0, "enemies": [["heavy_gunner", 52.0, 16]]},
	"sniper": {"level": "ch4_factory_relay", "column": 63.0, "row": 17, "face": 1.0, "enemies": [["sniper", 69.0, 12], ["searchlight_drone", 63.0, 9]]},
	"cable": {"level": "ch4_factory_relay", "column": 82.0, "row": 19, "face": 1.0, "enemies": [["slasher", 84.0, 19]]},
}
const SEQUENCE_LEVEL := "ch4_factory_relay"

var _out := ""
var _tag := "shadow"
var _shots: PackedStringArray = ["gunner", "sniper", "cable"]
var _extra: PackedStringArray = []
var _default_shots := true
var _row := 5
var _flags: PackedStringArray = []
var _level: Level
var _level_id := ""
var _aim := Vector2.RIGHT


func _ready() -> void:
	# 自己的設定檔：--quality 不會寫進玩家真正的設定。
	Settings.use_storage("user://render-probe-settings.cfg")
	Settings.set_light_quality(LightQuality.Tier.HIGH)
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--out": _out = value.replace("\\", "/")
			"--tag": _tag = value
			"--shots":
				_shots = value.split(",", false)
				_default_shots = false
			"--at":
				_extra.append(value)
				_shots = [] if _default_shots else _shots
			"--row": _row = int(value)
			"--flags": _flags = value.split(",", false)
			"--quality": Settings.set_light_quality(TIERS.get(value, LightQuality.Tier.HIGH))
	if not _out.is_absolute_path() or DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(_out) != OK:
		push_error("[ShadowProbe] 需要原生視窗與 --out=<絕對資料夾>")
		get_tree().quit(2)
		return
	add_child(LightKit.create_environment())
	_run.call_deferred()


## 滑鼠在視窗上動一下瞄準就會跟過去；拍攝期間固定瞄準方向。
func _process(_delta: float) -> void:
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = _aim


func _run() -> void:
	Story.auto_skip = true
	seed(141)
	for shot in _shots:
		if SPOTS.has(shot):
			await _shoot_spot(shot, SPOTS[shot])
		elif has_method("_shot_" + shot):
			await call("_shot_" + shot)
		else:
			push_error("[ShadowProbe] 不認得的鏡頭：%s" % shot)
	for spec in _extra:
		var parts := spec.split(":")
		var enemies: Array = []
		for i in range(2, parts.size()):
			enemies.append([parts[i].get_slice("@", 0), float(parts[1]) + float(parts[i].get_slice("@", 1)), _row])
		await _shoot_spot("%s-%s" % [parts[0], parts[1]], {"level": parts[0], "column": float(parts[1]), "row": _row, "face": 1.0, "enemies": enemies})
	get_tree().quit(0)


func _open(level_id: String) -> void:
	if _level_id == level_id and is_instance_valid(_level):
		return
	if is_instance_valid(_level):
		_level.queue_free()
		await _frames(6)
	GameState.start_new_run(GameState.difficulties[1])
	for id: String in Story.scene_ids():
		Story._seen[StringName(id)] = true
	for flag in _flags:
		GameState.set_flag(StringName(flag))
	_level = Level.new()
	_level.configure(load("res://data/levels/%s.tres" % level_id) as LevelData)
	add_child(_level)
	_level_id = level_id
	await _frames(12)
	_level.hud.visible = false
	_level._next_story_trigger = _level._layout.story_triggers.size()
	_level.player.health.setup(99999, 0.0)
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	for overlay in get_tree().get_nodes_in_group(UiLayers.PRESENTATION_GROUP):
		overlay.queue_free()
	await _frames(3)


func _feet(column: float, row: int) -> Vector2:
	return Vector2(column * _level._layout.tile_size + 8.0, _level._layout.floor_below(int(column), row))


func _place(column: float, row: int, face := 1.0) -> void:
	_aim = Vector2(face, 0.0)
	_level.player.global_position = _feet(column, row) - Vector2(0.0, 1.0)
	_level.player.velocity = Vector2.ZERO
	_level.camera.snap_to_target()


func _shoot_spot(shot_name: String, spot: Dictionary, settle := 1.6) -> void:
	await _open(spot["level"])
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	_place(spot["column"], spot["row"], spot["face"])
	for entry: Array in spot["enemies"]:
		var path := "res://data/enemies/%s.tres" % entry[0]
		if not ResourceLoader.exists(path):
			push_error("[ShadowProbe] 找不到敵人：%s" % path)
			continue
		var enemy := _level._create_enemy(load(path) as EnemyData) as Enemy
		enemy.data = enemy.data.duplicate()
		enemy.data.detect_range = 0.0
		enemy.data.attack_range = 0.0
		enemy.data.move_speed = 0.0
		enemy.position = _feet(entry[1], entry[2]) - Vector2(0.0, 1.0)
		if not enemy.data.uses_gravity:
			enemy.position = Vector2(float(entry[1]) * 16.0, float(entry[2]) * 16.0)
		_level._entities.add_child(enemy)
	await _seconds(settle)
	_hide_prompts()
	await _capture(shot_name)


func _shot_jump() -> void:
	var spot: Dictionary = SPOTS["cable"]
	await _shoot_spot("jump-place", {"level": spot["level"], "column": spot["column"] - 3.0, "row": spot["row"], "face": 1.0, "enemies": []})
	_hide_prompts()
	await _capture("jump-0")
	Input.action_press(&"jump")
	for i in 7:
		await _seconds(0.09)
		await _capture("jump-%d" % (i + 1))
	Input.action_release(&"jump")
	await _seconds(0.4)


## 從一盞燈的左邊走到右邊：影子要從左邊經過腳下換到右邊，中間不跳。
func _shot_walk() -> void:
	var spot: Dictionary = SPOTS["cable"]
	await _shoot_spot("walk-place", {"level": spot["level"], "column": spot["column"] + 1.0, "row": spot["row"], "face": 1.0, "enemies": []})
	_hide_prompts()
	for i in 6:
		await _capture("walk-%d" % i)
		Input.action_press(&"move_right")
		await _seconds(0.17)
		Input.action_release(&"move_right")


## 平台邊緣與台階：影子貼在各自的面上，不懸空。
## 站在台階的邊緣（高低差一到兩格，地形沒有斜坡）：影子要貼著自己站的那一階，不能掛到下一階的半空中。
func _shot_stairs() -> void:
	for id: String in ["ch6_broadcast_roof", "ch1_rooftop", "level_01"]:
		await _open(id)
		var layout := _level._layout
		var tile := float(layout.tile_size)
		var row := maxi(int(_level.player.global_position.y / tile) - 8, 1)
		var found := 0
		for column in range(8, layout.width - 8):
			var here := layout.floor_below(column, row)
			var drop := (layout.floor_below(column + 1, row) - here) / tile
			if not is_finite(drop) or here <= 0.0 or absf(drop) < 1.0 or absf(drop) > 2.0:
				continue
			_place(column + (0.4 if drop > 0.0 else 0.6), row)
			await _seconds(0.7)
			_hide_prompts()
			await _capture("stairs-%s-%d" % [id, column])
			found += 1
			if found == 3:
				break


## 每一個關卡在出生點與約六成的地方各拍一張，旁邊站一名敵人：看影子在每一種場景裡對不對。
func _shot_tour() -> void:
	for file in DirAccess.get_files_at("res://data/levels"):
		var id := file.trim_suffix(".remap").trim_suffix(".tres")
		if not file.trim_suffix(".remap").ends_with(".tres"):
			continue
		await _open(id)
		var tile := float(_level._layout.tile_size)
		var start := _level.player.global_position / tile
		for column: float in [start.x, floorf(_level._layout.width * 0.6)]:
			var row := maxi(int(start.y) - 6, 1)
			if not is_finite(_level._layout.floor_below(int(column), row)) or _level._layout.floor_below(int(column), row) <= 0.0:
				continue
			await _shoot_spot("tour-%s-%d" % [id, column], {"level": id, "column": column, "row": row, "face": 1.0, "enemies": [["grunt", minf(column + 5.0, _level._layout.width - 4.0), row]]}, 0.5)


func _shot_flash() -> void:
	await _shoot_spot("flash-before", SPOTS["cable"])
	WeaponSystem.fire(load(RIFLE) as WeaponData, _level.player.global_position + Vector2(18.0, -36.0), Vector2.RIGHT, Combat.Team.PLAYER)
	await _capture("flash-gun-0")
	await _capture("flash-gun-1")
	await _seconds(0.6)
	Fx.explosion(_level.player.global_position + Vector2(120.0, -20.0), 64.0, 0, Combat.Team.PLAYER, &"shadow_probe")
	await _frames(2)
	await _capture("flash-boom-0")
	await _seconds(0.12)
	await _capture("flash-boom-1")
	await _seconds(0.8)
	await _capture("flash-after")


## 頭上的燈熄掉：它投出來的影子跟著消失。
func _shot_broken() -> void:
	await _open(SEQUENCE_LEVEL)
	_place(31.0, 17)
	await _seconds(1.4)
	_hide_prompts()
	await _capture("broken-0-lit")
	var nearest: Lamp = null
	for lamp in Lamp._all:
		if nearest == null or lamp.global_position.distance_to(_level.player.global_position) < nearest.global_position.distance_to(_level.player.global_position):
			nearest = lamp
	if nearest == null or nearest._light == null:
		push_error("[ShadowProbe] 附近沒有亮著的燈")
		return
	nearest.dead = true
	nearest.set_process(false)
	nearest._show_level(0.0)
	nearest._light.enabled = false
	await _seconds(0.6)
	await _capture("broken-1-dark")


func _hide_prompts() -> void:
	for node: Node in _level.find_children("*", "WorldPrompt", true, false):
		(node as CanvasItem).visible = false


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _capture(shot_name: String) -> void:
	var paused := get_tree().paused
	get_tree().paused = true
	# 剛換位置會閃爍（短暫無敵）：對照圖裡主角一律是平常的樣子。
	_level.player._visual.modulate.a = 1.0
	await RenderingServer.frame_post_draw
	CAPTURE.image(get_viewport()).save_png(_out.path_join("%s-%s.png" % [_tag, shot_name]))
	get_tree().paused = paused
	print("SHOT %s-%s" % [_tag, shot_name])
