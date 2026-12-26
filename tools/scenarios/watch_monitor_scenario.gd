extends ScenarioBase
## 拍監視螢幕裡的那一段（ST-90 的 5-2）：在廠裡的走廊演 tools/assets/watch_monitor/act.json，每秒 8 張存成 PNG，
## 再用 tools/assets/build_watch_monitor.py 拼成螢幕用的貼圖。
##   --scenario=watch_monitor

const LEVEL := "res://data/levels/ch4_factory_cleaning.tres"
const ACT := "res://tools/assets/watch_monitor/act.json"
## 畫面左邊的欄、拍進去的範圍（世界像素）與一張圖的大小。
const LEFT := 39.0
const VIEW := Vector2(128, 96)
const FRAME := Vector2i(240, 180)
const TICKS := 7
const PREVIEW := preload("res://tools/viewport_capture.gd")


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var data := (load(LEVEL) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	data.story_triggers = PackedStringArray()
	level = Level.new()
	level.configure(data)
	add_child(level)
	await settle(20)
	await clear_enemies()
	player = level.player
	player.health.setup(999, 0.0)
	level.hud.visible = false
	place_player(LEFT - 2.0)   # 鏡頭會往她面向的右邊多看一段
	player.visible = false
	Engine.max_physics_steps_per_frame = 3
	var act := StreetAct.new()
	act.path = ACT
	act._spec = StreetAct.read(ACT)
	act._level = level
	act._layout = level._layout
	act._player = player
	act._entities = level._entities
	level.add_child(act)
	var last := Engine.get_physics_frames()
	var count := 0
	while not act.done and count < 400:
		await get_tree().process_frame
		player.visible = false
		if Engine.get_physics_frames() - last < TICKS:
			continue
		last = Engine.get_physics_frames()
		await RenderingServer.frame_post_draw
		_save(count)
		count += 1
	print("misses: ", act.misses)
	await finish()


func _save(index: int) -> void:
	var view := get_viewport()
	var corner := Vector2(LEFT * 16.0, FLOOR_Y - VIEW.y + 10.0)
	var to_screen := view.get_canvas_transform()
	var area := Rect2(to_screen * corner, to_screen.get_scale() * VIEW)
	var image := view.get_texture().get_image()
	var scale := Vector2(image.get_size()) / view.get_visible_rect().size
	image = image.get_region(Rect2i(Rect2(area.position * scale, area.size * scale)))
	image.resize(FRAME.x, FRAME.y, Image.INTERPOLATE_LANCZOS)
	PREVIEW.encode(image, view.use_hdr_2d).save_png(out_dir.path_join("frame_%03d.png" % index))
