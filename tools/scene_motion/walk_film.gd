extends Node
## 開發工具：把走路逐格存成圖，做改前改後的對照（NE-704）。在遠端拍：
##   python tools/remote_run.py shot --scenario=scene:res://tools/scene_motion/walk_film.tscn --size=1920x1080 --take=stage|level|breath|breath_level [--view=3.6]
## stage＝過場裡空手走（慢、一般、停下），level＝關卡裡拿著步槍走、小跑、跑、停下、回頭；
## hair＝關卡裡跑、停下、站著、回頭、再跑，放大看馬尾；
## breath、breath_level＝在過場、在關卡裡原地站六秒，放大上半身，看呼吸有沒有把身體拉歪（NE-709）。圖是 f0000.jpg……，每一段從第幾格開始寫進 parts.json。

const LEVEL := "res://data/levels/ch2_loading.tres"
const PACES := [["walk", 56.0, 150], ["jog", 100.0, 70], ["run", INF, 60]]
const STILL := 360
const CROP := Rect2(0.28, 0.0, 0.44, 1.0)  ## 只存人附近

var _out := ""
var _take := "stage"
var _view := 3.6
var _frame := 0
var _parts := {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		match arg.get_slice("=", 0):
			"--out": _out = arg.get_slice("=", 1)
			"--take": _take = arg.get_slice("=", 1)
			"--view": _view = float(arg.get_slice("=", 1))
	if _take in ["level", "breath_level", "hair"]:
		await _level()
	else:
		await _stage()
	var file := FileAccess.open(_out.path_join("parts.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(_parts))
	file.close()
	get_tree().quit()


func _film(part: String, count: int, each := Callable()) -> void:
	_parts[part] = _frame
	for i in count:
		if each.is_valid():
			each.call()
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var size := Vector2(image.get_size())
		image.get_region(Rect2i(CROP.position * size, CROP.size * size)).save_jpg(_out.path_join("f%04d.jpg" % _frame), 0.9)
		_frame += 1


## 只留下人：把 who 到 top 一路上的其他東西都藏起來，後面是素色。整個場景用軟體畫一格要好幾秒，看走路用不到。
func _alone(who: Node, top: Node) -> void:
	RenderingServer.set_default_clear_color(Color(0.62, 0.68, 0.74))
	var node := who
	while node != top and node.get_parent() != null:
		for other in node.get_parent().get_children():
			if other != node and other is CanvasItem and not other is Camera2D:
				(other as CanvasItem).visible = false
			elif other != node and other is CanvasLayer:
				(other as CanvasLayer).visible = false
		node = node.get_parent()


func _stage() -> void:
	var player := CutscenePlayer.new()
	add_child(player)
	player.play(&"walk_film", {"steps": [{"do": "scene", "id": "ch1_pawnshop_shop_dawn", "pos": [60, 214], "zoom": 1.6, "fade": 0},
		{"do": "actor", "id": "rin", "kind": "rin", "pos": [-60, 292], "facing": 1, "scale": 2.0, "pose": "idle"}, {"do": "wait", "time": 60.0}]})
	for i in 60:
		await get_tree().process_frame
	var actor := player.actor_named(&"rin")
	_alone(actor, player)
	var light := DirectionalLight2D.new()  # 只為了看動作：黑褲襪在店裡的光線下看不出兩條腿
	light.energy = 1.6
	actor.add_child(light)
	var leg := actor.rig.animator._leg_length * actor.rig.body_scale() * actor.scale.y
	var follow := func() -> void: player.cam_pos.x = actor.position.x
	if _take == "breath":
		player.cam_zoom = 4.2
		player.cam_pos = actor.position + Vector2(0.0, -96.0)
		await _film("breath", STILL)
		return
	for part: Array in [["stroll", 1.1, 2.6], ["walk", 1.6, 2.2]]:
		var from := actor.position.x
		player._do_move({"do": "move", "id": "rin", "to": [from + leg * float(part[1]) * float(part[2]), 292], "time": part[2]})
		await _film(part[0], int(float(part[2]) * 60.0) + 40, follow)


func _level() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	var level := Level.new()
	var data := (load(LEVEL) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	data.announce_area = false
	data.show_chapter_card = false
	data.story_triggers = PackedStringArray()
	level.configure(data)
	add_child(level)
	for i in 40:
		await get_tree().process_frame
	level.hud.visible = false
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	var player := level.player
	player.health.setup(999, 0.0)
	player.loadout.select(player.loadout.equip(load("res://data/weapons/rifle.tres") as WeaponData))
	AimInput.set_virtual_gamepad(player, true)
	AimInput.restore_direction(Vector2.RIGHT)
	var camera := Camera2D.new()
	camera.zoom = Vector2.ONE * _view
	camera.position = Vector2(0.0, -34.0)
	player.add_child(camera)
	camera.make_current()
	if _take == "breath_level":
		camera.zoom = Vector2.ONE * 8.0
		camera.position.y = -48.0
	if _take == "hair":
		camera.position.y = -42.0
		player.modulate = Color(0.5, 0.52, 0.56)  # 素色背景很亮，頭髮會糊成一片白
	_alone(player, self)
	for i in 110:  # 等槍放低
		await get_tree().physics_frame
	if _take == "breath_level":
		await _film("breath", STILL)
		return
	if _take == "hair":
		for part: Array in [["run", &"move_right", 90], ["stop", &"", 100], ["turn", &"left", 60], ["back", &"move_left", 60]]:
			if part[1] == &"left":
				AimInput.restore_direction(Vector2.LEFT)
			elif part[1] != &"":
				Input.action_press(part[1])
			await _film(part[0], part[2])
			if String(part[1]).begins_with("move"):
				Input.action_release(part[1])
		return
	Input.action_press(&"move_right")
	for pace: Array in PACES:
		await _film(pace[0], pace[2], func() -> void: player.pace_limit = pace[1])
	Input.action_release(&"move_right")
	player.pace_limit = INF
	await _film("stop", 50)
	AimInput.restore_direction(Vector2.LEFT)
	await _film("turn", 50)
	AimInput.set_virtual_gamepad(player, false)
