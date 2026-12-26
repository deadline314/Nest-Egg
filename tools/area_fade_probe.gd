extends "res://tools/prologue_play_probe.gd"
## 換區揭開的第一格就要是完整的畫面：照出入口走幾趟，每趟存「開始揭開那一格」和「半秒後」兩張圖，並比較畫面有多滿。
## 用法：godot --path . res://tools/area_fade_probe.tscn -- --out=<絕對路徑> --save-dir=<絕對路徑> [--levels=ch1_pawnshop,ch1_street,ch1_pawnshop] [--film]
##   --film 不拿掉轉場的黑幕、不存圖，搭配 --write-movie 錄影，每趟開始時印出是第幾格。

const AFTER := 30
const FULL := 0.75             ## 第一格的細節至少要有半秒後的這麼多（區域名稱與任務那兩行字本來就晚一點才浮出來；缺牆時只有一半）。鏡頭會往瞄準的方向移，所以比細節的量，不比同一個位置

var _levels: PackedStringArray = ["ch1_pawnshop", "ch1_street", "ch1_pawnshop"]
var _film := false
var _was := 0.0
var _peek := 0
var _first: Image


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--levels="):
			_levels = arg.trim_prefix("--levels=").split(",")
		elif arg == "--film":
			_film = true
		elif arg.begins_with("--save-dir="):
			Settings.use_storage(arg.trim_prefix("--save-dir=").path_join("settings.cfg"))
	super()


func _first_level() -> String:
	return _path(_levels[0])


static func _path(id: String) -> String:
	return "res://data/levels/%s.tres" % id


func _run() -> void:
	Transition.instant = false
	RenderingServer.frame_post_draw.connect(_look)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.set("_run_store", RunSaveStore.new(_save_dir.path_join("slot.json")))
	add_child(_main)
	while not _main.get("_screen") is MainMenu or Transition.is_active():
		await _frames(1)
	_main.call("_on_start_requested", GameState.difficulties[1])
	await _arrive(_levels[0])
	for index in range(1, _levels.size()):
		_first = null
		var gate: Portal = null
		for portal: Portal in _level().find_children("*", "Portal", true, false):
			if portal.data.target_level == _path(_levels[index]):
				gate = portal
		if gate == null:
			_check(false, "%s has a way to %s" % [_levels[index - 1], _levels[index]])
			break
		print("TRIP %d %s frame=%d" % [index, _levels[index], Engine.get_process_frames()])
		_level()._on_portal_used(gate)
		await _arrive(_levels[index])
		if not _film:
			_compare("%d_%s" % [index, _levels[index]])
	print("AREA_FADE_PROBE failures=%d" % _failures)
	_main.call("_quit", 1 if _failures > 0 else 0)


func _arrive(id: String) -> void:
	for i in LIMIT:
		await get_tree().process_frame
		Story.skip_cinematic()
		if _level() != null and _level().data.resource_path == _path(id) and not Transition.is_active() and _player() != null:
			break
	for i in AFTER:
		await get_tree().process_frame


## 開始揭開時把黑幕拿掉一格，拍下底下的畫面。
func _look() -> void:
	if _film or Transition._material == null:
		return
	if _peek == 1:
		_first = get_viewport().get_texture().get_image()
		Transition._rect.visible = true
		_peek = 2
	var now: float = Transition._material.get_shader_parameter(&"progress") if Transition.is_active() else 0.0
	if _peek == 0 and Transition.covers_loading() and _was >= 1.0 and now < 1.0:
		_peek = 1
		Transition._rect.visible = false
	elif not Transition.is_active():
		_peek = 0
	_was = now


func _compare(name: String) -> void:
	var later := get_viewport().get_texture().get_image()
	if _first == null:
		_check(false, "%s: the first frame was caught" % name)
		return
	_first.save_png(_out.path_join(name + "_first.png"))
	later.save_png(_out.path_join(name + "_later.png"))
	var share := _detail(_first) / maxf(_detail(later), 0.001)
	_check(share > FULL, "%s: the first frame is the finished picture (%.0f%% of the detail half a second later)" % [name, share * 100.0])


## 相鄰像素的亮度差加起來：少了牆、窗、字都會變少。開根號，暗處的牆縫才算得到。
static func _detail(image: Image) -> float:
	var small := image.duplicate() as Image
	small.resize(320, 180)
	var total := 0.0
	for y in 180:
		for x in range(1, 320):
			total += absf(sqrt(small.get_pixel(x, y).get_luminance()) - sqrt(small.get_pixel(x - 1, y).get_luminance()))
	return total
