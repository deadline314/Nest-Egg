extends "res://tools/ch6_lamp_control_probe.gd"
## 真的從關卡裡觸發一場過場、播完，拍「過場最後一格」和「回到關卡的第一格」（NE-575：過場和關卡要是同一個地方，接起來才看得出來）。
## 用法（原生 Forward+）：godot --path . res://tools/cutscene_return_probe.tscn -- --mode=write --save-dir=<資料夾> --out=<資料夾>
##   --level=ch5_phone_alley --object=ch5_paymaster_phone --scene=ch5_t_make_ledger_call --flags=ch5_ye_offer_declined --choices=call

const BLACK := 0.02   ## 畫面平均亮度低於這個就是黑幕
const FADE_FRAMES := 240
const TITLE_CARD := 5.0   ## 等區域名稱收起來，像玩家一樣走過去才開始

var _last_bright: Image


func _write() -> void:
	var level := "res://data/levels/%s.tres" % _argument("level")
	var scene := StringName(_argument("scene"))
	GameState.start_new_run(GameState.difficulties[1])
	for flag in _argument("flags").split(",", false):
		GameState.set_flag(StringName(flag))
	var store := _main.get("_run_store") as RunSaveStore
	var spawn := LevelBuilder.parse(load(level) as LevelData).player_start
	_check(store.write(RunSnapshot.capture(level, {"position": [spawn.x, spawn.y], "health": 4, "world": {}, "loadout": {}}), true), "prepared a test save")
	if not await _resume_to(level):
		return
	await get_tree().create_timer(TITLE_CARD).timeout
	var object := _object(StringName(_argument("object")))
	if object == null:
		_check(false, "the level has the object that starts the scene")
		return
	_level.player.global_position = object.global_position + Vector2(-7, 0)
	await _settle(12)
	var done := [false]
	var talk := func() -> void:
		await object._talk()
		done[0] = true
	talk.call()
	await _drive(Array(_argument("choices").split(",", false)), func() -> bool: return Story._current_cinematic == scene)
	while Story._current_cinematic == scene and not done[0]:
		_keep_bright()
		var player: CutscenePlayer = Story._player
		if player != null and player._dialogue.visible:
			player._advance_requested = true
		await _settle(6)
	_check(_last_bright != null and _last_bright.save_png(_out_dir.path_join("%s-last.png" % scene)) == OK, "shot the last frame of the cutscene")
	_last_bright = null
	var brightest := 0.0
	for frame in FADE_FRAMES:
		await get_tree().process_frame
		var image := preload("res://tools/viewport_capture.gd").image(get_viewport())
		var light := _brightness(image)
		if done[0] and light > BLACK and light <= brightest * 1.002:
			_last_bright = image
			break
		brightest = maxf(brightest, light)
	_check(_last_bright != null and _last_bright.save_png(_out_dir.path_join("%s-level.png" % scene)) == OK, "shot the first full frame of the level afterwards")


## 淡出開始前的最後一格。
func _keep_bright() -> void:
	var player: CutscenePlayer = Story._player
	if player != null and player._fade.color.a <= 0.0:
		_last_bright = preload("res://tools/viewport_capture.gd").image(get_viewport())


static func _brightness(image: Image) -> float:
	var small := image.duplicate() as Image
	small.resize(16, 9, Image.INTERPOLATE_LANCZOS)
	var total := 0.0
	for y in 9:
		for x in 16:
			total += small.get_pixel(x, y).get_luminance()
	return total / 144.0


func _argument(name: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % name):
			return arg.get_slice("=", 1)
	return ""
