extends "res://tools/prologue_play_probe.gd"
## 從主選單真的按「開始」到能操作（ST-89）：開場動畫會播、播完或跳過都停在同一個位置，讀檔與死掉重來不再播。
## 用法：godot --headless --fixed-fps 60 --path . res://tools/new_game_film_probe.tscn -- --save-dir=<絕對路徑> [--skip=key|pad] [--film]
##   不給 --skip 就整支看完；--film 只錄到能操作後五秒，不測死亡與讀檔（搭配 --write-movie）。
## 無頭模式的滑鼠固定在左上角，等於停在選單左邊的按鈕上。
## 最後印一行 STATE：三種走法的這一行要一樣。

const FILM := &"ch1_o_film"
const ROOF := "res://data/levels/ch1_opening_roof.tres"
const SKIP_AT := 180          ## 動畫播了幾格才按跳過

var _skip := ""
var _film_only := false
var _turned := 0              ## 能動之前就轉去背對路的格數
var _moved := false
var _bare := 0                ## 動畫開始之前，關卡沒被蓋住就畫出來的格數


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--skip="):
			_skip = arg.trim_prefix("--skip=")
		elif arg == "--film":
			_film_only = true
		elif arg.begins_with("--save-dir="):
			Settings.use_storage(arg.trim_prefix("--save-dir=").path_join("settings.cfg"))   # 不讀也不寫玩家自己的設定
	Settings.set_skip_cutscenes(false)
	super()


func _granted() -> Array[StringName]:
	return []


func _first_level() -> String:
	return ROOF


func _run() -> void:
	Story.scene_started.connect(func(id: StringName, _mode: StringName) -> void: _played.append(id))
	RenderingServer.frame_post_draw.connect(_look)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.set("_run_store", RunSaveStore.new(_save_dir.path_join("slot.json")))
	add_child(_main)
	for i in LIMIT:
		await _frames(1)
		if _main.get("_screen") is MainMenu and not Transition.is_active():
			break
	var menu := _main.get("_screen") as MainMenu
	await _frames(60)
	menu._start_button.grab_focus()
	await _key(KEY_ENTER)          # 開始 → 難度
	await _frames(40)
	menu._confirm_button.grab_focus()
	await _key(KEY_ENTER)          # 出發
	for i in LIMIT:
		await _frames(1)
		if _played.has(FILM):
			break
	_check(_played.has(FILM), "a new game plays the opening film")
	if not _skip.is_empty():
		while Transition.is_active():
			await _frames(1)
		await _frames(SKIP_AT)
		_check(Story.is_cinematic_active(), "the film is on when %s is pressed" % _skip)
		if _skip == "pad":
			await _pad()
		else:
			await _key(KEY_ESCAPE)
		await _frames(10)
		_check(not Story.is_cinematic_active(), "%s skips the film" % _skip)
	var watched := 0
	while Story.is_cinematic_active():
		await _frames(1)
		watched += 1
	_check(not _skip.is_empty() or watched > 60 * 90, "the whole film plays (%d frames)" % watched)
	print("FILM_ENDS frame=%d" % Engine.get_process_frames())
	_check(_bare == 0, "the level never shows before the film (%d frames)" % _bare)
	_check(_level().data.resource_path == ROOF and not GameplayLock.is_locked(), "she can move on the roof")
	await _frames(60 if not _film_only else 300)
	_check(_turned == 0 and _player().facing == 1, "she faces the way to go while the mouse rests on the left (%d frames turned)" % _turned)
	print("STATE %s" % _state())
	_moved = true
	var from := _player().global_position.x
	Input.action_press(&"move_right")
	await _frames(40)
	Input.action_release(&"move_right")
	var went := _player().global_position.x - from
	_check(went > 8.0, "the first step works (%.0f px, speed %s, lock %s)" % [went, _player().velocity, GameplayLock.is_locked()])
	if not _film_only:
		_check(_player().facing == 1, "walking right she faces right")
		Input.action_press(&"aim_left")
		await _frames(3)
		Input.action_release(&"aim_left")
		await _frames(3)
		_check(_player().facing == -1, "she aims at the mouse once the player has aimed")
		await _comes_back()
	print("NEW_GAME_FILM_PROBE failures=%d" % _failures)
	_main.call("_quit", 1 if _failures > 0 else 0)


func _look() -> void:
	if _player() != null and not Transition.covers_loading() and _player().facing != 1 and not _moved:
		_turned += 1
	if _played.has(FILM) or _level() == null or Transition.is_active():
		return
	_bare += 1


func _state() -> Dictionary:
	var player := _player()
	var flags: Array = GameState.world_flags.keys().filter(func(flag: Variant) -> bool: return GameState.has_flag(StringName(str(flag))))
	flags.sort()
	return {"at": player.global_position.round(), "facing": player.facing, "health": player.health.current,
			"checkpoint": GameState.has_checkpoint, "seen": Story.was_seen(FILM), "flags": flags}


## 死掉重來、回主選單再繼續：都直接回到屋頂，動畫不再播。
func _comes_back() -> void:
	_check(Story.replayable_scenes().any(func(entry: Dictionary) -> bool: return entry["id"] == FILM), "the notebook can replay it")
	var before := _level()
	before.player.health.take_damage(DamageInfo.create(999, Combat.Team.ENEMY, &"test"))
	await _back_on_roof(before, true)
	_check(_played.count(FILM) == 1, "dying does not play it again")
	before = _level()
	_main.call("_show_main_menu")
	for i in LIMIT:
		await _frames(1)
		if _main.get("_screen") is MainMenu and not Transition.is_active():
			break
	_main.call("_on_continue_requested")
	await _back_on_roof(before, false)
	_check(_played.count(FILM) == 1, "continuing does not play it again")


func _back_on_roof(before: Variant, dead: bool) -> void:
	for i in LIMIT:
		await _frames(1)
		Story.skip_cinematic()
		if dead and is_instance_valid(before) and i == 240:
			(before as Level)._request_retry()
		if _level() != null and (not is_instance_valid(before) or _level() != before) and _player() != null and not Transition.is_active() and not Story.is_cinematic_active():
			break
	await _frames(30)
	_check(_player().facing == 1 or not dead, "she comes back facing the way to go")
	_check(_level() != null and _player() != null and not _player().is_dead(), "she is back in the level")


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(2)


## 手把上「返回」那一顆：從目前的按鍵設定裡找。
func _pad() -> void:
	for bound: InputEvent in InputMap.action_get_events(&"pause"):
		if bound is InputEventJoypadButton:
			for down in [true, false]:
				var event := bound.duplicate() as InputEventJoypadButton
				event.pressed = down
				Input.parse_input_event(event)
				await _frames(2)
			return
	_check(false, "the pad has a button for skipping")
