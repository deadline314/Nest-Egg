extends ScenarioBase
## 主角移動的前後對照錄影（NE-535）：Forward+ 原生視窗（不能 --headless），走 GPU 鎖。
##   godot --path . res://tools/run_compare.tscn --fixed-fps 60 -- --out=<絕對路徑資料夾> --tag=before|after [--zoom=3.4]
## 第一章雨夜街，凜持槍站 20 格 → 按住往前 120 格（起步、跑）→ 放開 40 格（急停）。鏡頭鎖在凜身上、放大 zoom 倍（預設 3.4＝過場倍率，
## 角色約佔畫面高度七成）。每格存 <out>/<tag>/f00000.jpg（已轉成 sRGB）。兩次錄影輸入相同、逐格對齊；合成用 tools/run_compare.py。

const IDLE := 20
const RUN := 120
const STOP := 40

var _out := ""
var _tag := "before"
var _zoom := 3.4
var _convert: SubViewport
var _camera: Camera2D


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=").replace("\\", "/")
		elif argument.begins_with("--tag="):
			_tag = argument.trim_prefix("--tag=")
		elif argument.begins_with("--zoom="):
			_zoom = float(argument.trim_prefix("--zoom="))
	_run.call_deferred()


func _run() -> void:
	Story.auto_skip = true
	var data := NewEnemiesSuite.arena_data()
	data.chapter = &"ch1_kasa"
	await open_arena("", 6.0, data)
	Engine.max_physics_steps_per_frame = 1
	player.facing = 1
	player.aim_dir = Vector2.RIGHT
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = Vector2.RIGHT
	_camera = Camera2D.new()
	_camera.zoom = Vector2.ONE * _zoom
	add_child(_camera)
	_follow()
	await settle(40)
	_convert = _make_converter()
	var dir := _out.path_join(_tag)
	DirAccess.make_dir_recursive_absolute(dir)
	var rig: CharacterRig = player._visual.rig
	var track: Array = []
	for i in IDLE + RUN + STOP + 1:  # 轉換用的 SubViewport 顯示前一格：多錄一格，第 0 張捨棄
		if i == IDLE:
			Input.action_press(&"move_right")
		elif i == IDLE + RUN:
			Input.action_release(&"move_right")
		await RenderingServer.frame_post_draw
		_follow()
		if i > 0:
			_convert.get_texture().get_image().save_jpg(dir.path_join("f%05d.jpg" % (i - 1)), 0.93)
		# 這一格畫面對應前一格的骨架（轉換用的畫面晚一格），所以先存再記下這一格的骨架給下一張用
		track.append({"hip": [rig.bone(&"hip").global_position.x, rig.bone(&"hip").global_position.y],
				"ff": [rig.bone(&"foot_front").global_position.x, rig.bone(&"foot_front").global_position.y],
				"fb": [rig.bone(&"foot_back").global_position.x, rig.bone(&"foot_back").global_position.y], "run": i >= IDLE and i < IDLE + RUN})
	Input.action_release(&"move_right")
	var file := FileAccess.open(dir.path_join("track.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(track))
	file.close()
	print("RUN_COMPARE %s frames=%d" % [_tag, IDLE + RUN + STOP])
	await finish()
	await AudioRelease.settle(get_tree())
	get_tree().quit(0)


## 鏡頭鎖在凜身上（水平跟著走，高度固定在站姿的腰），每格都設成目前的鏡頭（關卡鏡頭會把倍率改回遊戲值）。
func _follow() -> void:
	_camera.global_position = Vector2(player.global_position.x, player.global_position.y - 34.0)
	_camera.make_current()


func _make_converter() -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = get_viewport().get_texture().get_size()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var view := TextureRect.new()
	view.texture = get_viewport().get_texture()
	view.size = Vector2(viewport.size)
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; void fragment() { vec3 c = clamp(texture(TEXTURE, UV).rgb, 0.0, 1.0); COLOR = vec4(mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c)), 1.0); }"
	var material := ShaderMaterial.new()
	material.shader = shader
	view.material = material
	viewport.add_child(view)
	add_child(viewport)
	return viewport
