extends ScenarioBase
## 畫面雜訊稽核（NE-510）：保留 HUD，主角從區域入口每隔幾欄往前站一次（敵人照常行動、主角不會死），
## 每一站停一下讓提示展開，用 ScreenCensus 數同時看得到幾樣介面元素；每個區域只留元素最多的幾張截圖。
## 輸出：<out>/clutter.tsv（區域、欄、各類數量、元素清單）與 clutter_<區域>_<欄>_<總數>.png。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=ui_clutter --levels=ch1_street,ch1_warehouse [--step=4] [--keep=4]
## --boards-only：不走、不拍，只列出每個區域的教學看板（boards.tsv：章、區域、欄、列、文字），給「每章最多幾塊」的盤點用。

const DEFAULT_STEP := 4
const DEFAULT_KEEP := 4
const STOP_SECONDS := 0.9

var _rows := PackedStringArray()


func run() -> void:
	var original := isolate_settings("user://ui-audit-settings.cfg")
	await _run()
	Settings.use_storage(original)


func _run() -> void:
	var levels := PackedStringArray()
	var step := DEFAULT_STEP
	var boards_only := OS.get_cmdline_user_args().has("--boards-only")
	var keep := DEFAULT_KEEP
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--levels="):
			levels = arg.trim_prefix("--levels=").split(",", false)
		elif arg.begins_with("--step="):
			step = maxi(1, int(arg.trim_prefix("--step=")))
		elif arg.begins_with("--keep="):
			keep = maxi(1, int(arg.trim_prefix("--keep=")))
	if levels.is_empty():
		failures += 1
		push_error("[UiClutterScenario] 需要 --levels=區域1,區域2")
		return
	var report := "boards.tsv" if boards_only else "clutter.tsv"
	_rows.append("chapter\tlevel\tcol\trow\ttext" if boards_only else "level\ttile\ttotal\ttext\treadout\ticon\tcombat\telements")
	for level_id in levels:
		if boards_only:
			await _list_boards(level_id)
		else:
			await _audit(level_id, step, keep)
	var file := FileAccess.open(out_dir.path_join(report), FileAccess.WRITE)
	if file == null:
		failures += 1
		push_error("[UiClutterScenario] 無法寫入 %s" % out_dir.path_join(report))
		return
	file.store_string("\n".join(_rows) + "\n")
	file.close()


func _list_boards(level_id: String) -> void:
	var data := load("res://data/levels/%s.tres" % level_id) as LevelData
	if data == null:
		failures += 1
		push_error("[UiClutterScenario] 找不到區域 %s" % level_id)
		return
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(data)
	add_child(level)
	await settle(3)
	for node in level.find_children("*", "Node2D", true, false):
		var sign := node as HintSign
		if sign != null:
			var cell := Vector2i(sign.global_position / data.tile_size)
			_rows.append("%s\t%s\t%d\t%d\t%s" % [data.chapter, level_id, cell.x, cell.y, sign.text])
	level.queue_free()
	level = null
	await settle(2)


func _audit(level_id: String, step: int, keep: int) -> void:
	var path := "res://data/levels/%s.tres" % level_id
	if not ResourceLoader.exists(path):
		failures += 1
		push_error("[UiClutterScenario] 找不到區域 %s" % path)
		return
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	level = Level.new()
	level.configure(load(path) as LevelData)
	add_child(level)
	await settle(25)
	player = level.player
	player.health.setup(999, 0.0)
	player.health.grant_invulnerability(100000.0)
	var layout: LevelLayout = level._layout
	var start_tile := int(player.global_position.x / layout.tile_size)
	var kept: Array[Dictionary] = []
	var tile := start_tile
	var first := true
	while tile < layout.width - 2:
		if not first:
			player.global_position = Vector2(tile * layout.tile_size + 8.0, layout.floor_below(tile, 0) - 2.0)
			player.velocity = Vector2.ZERO
			snap_camera()
		await wait(STOP_SECONDS if not first else 1.2)
		first = false
		var census := ScreenCensus.take(level)
		var labels := PackedStringArray()
		for entry in census:
			labels.append("%s%s" % [entry["id"], "「%s」" % str(entry["label"]).replace("\n", " ").left(24) if not str(entry["label"]).is_empty() else ""])
		var total := census.size()
		_rows.append("%s\t%d\t%d\t%d\t%d\t%d\t%d\t%s" % [level_id, tile, total, ScreenCensus.count(census, "text"), ScreenCensus.count(census, "readout"),
			ScreenCensus.count(census, "icon"), ScreenCensus.count(census, "combat"), "，".join(labels)])
		var score := ScreenCensus.count(census, "text") * 100 + total
		if kept.size() < keep or score > kept.back()["score"]:
			var name := "clutter_%s_%03d_t%d" % [level_id, tile, total]
			capture(name)
			kept.append({"score": score, "name": name})
			kept.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])
			while kept.size() > keep:
				DirAccess.remove_absolute(out_dir.path_join(kept.pop_back()["name"] + ".png"))
		tile += step
	level.queue_free()
	level = null
	await settle(4)


## 拍攝用獨立的設定檔（預設值、不帶玩家的「教過了」紀錄），結束後換回玩家的設定檔，不寫進玩家的設定。
static func isolate_settings(path: String) -> String:
	var original := Settings.storage_path()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Settings.use_storage(path)
	return original
