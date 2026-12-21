class_name BossJump
extends Node
## 頭目戰直達（開發用）：選一場頭目戰與難度，直接站到頭目前面打。清單在 boss_fights.json，新增一場只加一筆。
## 開一輪只存在記憶體的新遊戲（不寫存檔，不會蓋掉玩家的進度），載入頭目所在區域；頭目之前的劇情自動略過，
## 站定後恢復正常播放，戰鬥中的台詞與演出照常。死亡後在同一區重來（頭目保留的傷勢照正式規則），暫停選單的離開回到清單。
## 入口：除錯版按 F5 →「頭目戰直達」；命令列 godot --path . res://tools/dev_jump/boss_jump.tscn -- --jump=<id> [--difficulty=0|1|2]
##   --probe：進場後印出頭目與玩家的位置並結束（給自動檢查用）；再加 --out=<絕對路徑.png> 會先存一張畫面。匯出版沒有 tools/，這個入口不存在。

const FIGHTS_PATH := "res://tools/dev_jump/boss_fights.json"
## 子類別（小遊戲直達）改這三個：清單、清單裡的目標欄位、選單標題。
var list_path := FIGHTS_PATH
var target_key := "boss"
var menu_title := "頭目戰直達（開發用，不寫存檔）"
const STORY_SETTLE := 1.2
const TILE := 16.0

var fights: Array[Dictionary] = []
var level: Level

var _fight: Dictionary = {}
var _difficulty := 1
var _menu: Control
var _difficulty_option: OptionButton
var _probe := false
var _probe_out := ""


static func load_fights(path := FIGHTS_PATH, target := "boss") -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if typeof(parsed) != TYPE_DICTIONARY or typeof(parsed.get("fights")) != TYPE_ARRAY:
		push_error("[BossJump] 讀不到或格式錯誤：%s" % path)
		return list
	var index := 0
	for entry: Variant in parsed["fights"]:
		index += 1
		if typeof(entry) != TYPE_DICTIONARY:
			push_error("[BossJump] %s 第 %d 筆不是物件，略過" % [path, index])
			continue
		var problems := PackedStringArray()
		for key in ["id", "name", "level", target]:
			if str(entry.get(key, "")).is_empty():
				problems.append("缺少 %s" % key)
		if not str(entry.get("level", "")).is_empty() and not ResourceLoader.exists(str(entry["level"])):
			problems.append("找不到區域 %s" % entry["level"])
		if not problems.is_empty():
			push_error("[BossJump] %s 第 %d 筆（%s）%s，略過" % [path, index, entry.get("id", "?"), "、".join(problems)])
			continue
		list.append(entry)
	return list


func _ready() -> void:
	add_child(LightKit.create_environment())
	fights = load_fights(list_path, target_key)
	var jump := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--jump="):
			jump = arg.trim_prefix("--jump=")
		elif arg.begins_with("--difficulty="):
			_difficulty = clampi(int(arg.trim_prefix("--difficulty=")), 0, GameState.difficulties.size() - 1)
		elif arg == "--probe":
			_probe = true
		elif arg.begins_with("--out="):
			_probe_out = arg.trim_prefix("--out=")
	_build_menu()
	for fight in fights:
		if fight["id"] == jump:
			start(fight, _difficulty)
			return
	if not jump.is_empty():
		push_error("[BossJump] 清單裡沒有 %s" % jump)


func _exit_tree() -> void:
	Story.auto_skip = false


## 開打：新的一輪（只在記憶體）、寫進場旗標、載入區域、站到頭目前面。
func start(fight: Dictionary, difficulty_index: int) -> void:
	_fight = fight
	_difficulty = difficulty_index
	GameState.start_new_run(GameState.difficulties[difficulty_index])
	var flags: Variant = fight.get("flags", {})
	if typeof(flags) == TYPE_DICTIONARY:
		for flag: String in flags:
			GameState.set_flag(StringName(flag), flags[flag], false)
	await _enter()


func _enter() -> void:
	_menu.visible = false
	Story.auto_skip = true
	var data := load(str(_fight["level"])) as LevelData
	level = Level.new()
	level.configure(data)
	level.retry_requested.connect(_on_retry, CONNECT_DEFERRED)
	level.menu_requested.connect(_back_to_menu, CONNECT_DEFERRED)
	level.completed.connect(_back_to_menu, CONNECT_DEFERRED)
	add_child(level)
	while is_instance_valid(level) and not level.is_initialized():
		await get_tree().process_frame
	if not is_instance_valid(level):
		return
	# 直達沒有走主線，主線目標與方向箭頭指的是別的地方：直達時不顯示。
	if level.hud != null and level.hud.quest_guidance != null:
		level.hud.quest_guidance.visible = false
	if _target() == null:
		spawn_unplaced(level, _fight)
	var boss := _target()
	if boss == null:
		push_error("[BossJump] %s 裡找不到 %s（可能要先寫進場旗標）" % [_fight["level"], _fight[target_key]])
	else:
		var approach := float(_fight.get("approach_tiles", 0))
		if approach > 0.0:
			level.player.teleport_to(Vector2(boss.global_position.x - approach * TILE, boss.global_position.y))
			level.player.velocity = Vector2.ZERO
			var camera := get_viewport().get_camera_2d() as LevelCamera
			if camera != null:
				camera.snap_to_target()
	# 頭目之前的觸發劇情在這段時間內自動略過，之後恢復正常播放。
	await get_tree().create_timer(STORY_SETTLE).timeout
	Story.auto_skip = false
	if boss != null and is_instance_valid(boss):
		_arrived(boss)
	if _probe:
		if not _probe_out.is_empty():
			await get_tree().create_timer(2.0).timeout
			await RenderingServer.frame_post_draw
			preload("res://tools/viewport_capture.gd").image(get_viewport()).save_png(_probe_out)
		print("%s %s difficulty=%s boss=%s boss_at=%s player_at=%s" % [target_key.to_upper() + "_JUMP", _fight["id"], GameState.difficulty.id,
				boss != null and is_instance_valid(boss), boss.global_position if boss != null and is_instance_valid(boss) else Vector2.INF,
				level.player.global_position])
		get_tree().quit(0 if boss != null else 1)


## 還沒放進正式地圖的頭目（清單的 spawn、spawn_anchor）：直達時才生成在地圖資料登記的位置，正式關卡看不到他。
static func spawn_unplaced(into: Level, fight: Dictionary) -> Enemy:
	var path := str(fight.get("spawn", ""))
	if path.is_empty():
		return null
	var enemy_data := (load(path) if ResourceLoader.exists(path) else null) as EnemyData
	var anchors: Variant = into.data.load_layout_value("roof_anchors")
	var cell: Variant = (anchors as Dictionary).get(str(fight.get("spawn_anchor", ""))) if anchors is Dictionary else null
	if enemy_data == null or not (cell is Array and (cell as Array).size() == 2):
		push_error("[BossJump] %s 的 spawn「%s」或 spawn_anchor「%s」在 %s 裡找不到，這一場沒有頭目" % [fight.get("id", "?"), path, fight.get("spawn_anchor", ""), into.data.resource_path])
		return null
	var enemy: Enemy = into.call(&"_create_enemy", enemy_data)
	if enemy == null:
		return null
	enemy.position = Vector2(float(cell[0]) + 0.5, float(cell[1]) + 1.0) * TILE
	(into.get("_entities") as Node).add_child(enemy)
	return enemy


## 區域載入後要站到前面的東西；小遊戲直達改成找櫃台。
func _target() -> Node2D:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.data != null and String(enemy.data.id) == str(_fight["boss"]):
			return enemy
	return null


## 站定之後（頭目戰：不用做什麼，直接打）。
func _arrived(_target_node: Node2D) -> void:
	pass


## 死亡後在同一區重來：本輪狀態（旗標、頭目保留的傷勢）不重置。
func _on_retry() -> void:
	_free_level()
	await _enter()


func _back_to_menu() -> void:
	_free_level()
	Story.auto_skip = false
	get_tree().paused = false
	_menu.visible = true


func _free_level() -> void:
	if is_instance_valid(level):
		level.queue_free()
	level = null


func _build_menu() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_menu = PanelContainer.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	layer.add_child(_menu)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 6)
	_menu.add_child(box)
	var title := Label.new()
	title.text = menu_title
	box.add_child(title)
	_difficulty_option = OptionButton.new()
	for difficulty in GameState.difficulties:
		_difficulty_option.add_item(difficulty.display_name)
	_difficulty_option.select(_difficulty)
	box.add_child(_difficulty_option)
	for fight in fights:
		var button := Button.new()
		button.text = fight["name"]
		button.pressed.connect(func() -> void: start(fight, _difficulty_option.selected))
		box.add_child(button)
	var back := Button.new()
	back.text = "回到主選單"
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file.call_deferred(str(ProjectSettings.get_setting("application/run/main_scene", ""))))
	box.add_child(back)
	if not fights.is_empty():
		(box.get_child(2) as Button).grab_focus.call_deferred()
