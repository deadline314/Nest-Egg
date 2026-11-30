extends ScenarioBase
## 可破壞物記號的可讀性（BG-83）：在暗（第一章倉庫）、紅光（第四章廠房）、冷白（第三章辦公大廳）三區，
## 主角旁邊放一面裂縫牆與一個木箱（只放在記憶體裡），遊戲倍率下拍「有記號」與「把記號拿掉」同一格，
## 量記號佔的像素（覆蓋率）與它們和底下的明暗對比（Weber，|L開 − L關| ÷ (L關 + 0.05)）。對比低於 MIN_CONTRAST 記錯誤。
## --doors：同樣三區，主角旁邊放三扇門（能進、鎖住、劇情還沒到）與一道捲門，量狀態記號（燈、箭頭、橫閂、封條）開與關的對比，
## 以及門的外框和旁邊牆面的對比：左、上、右三邊各量「框內一窄條」對「框外一窄條」的明暗對比取平均（門讀得出來靠的是外框的輪廓，
## 門板和牆的平均亮度可以很接近）。只看亮度會把「深青灰的鋼門框貼在暗紅的牆上」算成分不開（紅色的亮度權重低），所以同時量
## 框內與框外的顏色差（CIELAB ΔE）：亮度對比低於 MIN_BODY_CONTRAST、而且顏色差也低於 MIN_BODY_DELTA_E 才記錯誤。
## 門板對牆的平均亮度對比只印出來參考（BG-84）。
## --compare：第一章當舖的場景木箱堆（不可破壞，第 72 欄）左右各放一面裂縫牆與一個可破壞木箱，拍遊戲倍率與放大，給「不看說明指得出哪些能打」的對照圖。
## --perf：在第一區交替量「碎塊池滿（64 塊一直在飛）」與「沒有碎塊」各 90 格的每影格耗時，印出中位數。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=breakable_cues [--areas=a,b] [--perf]

## 第一章港區街道（夜裡室外、深色柏油）是最難的情況：水泥補要在那裡也看得出來（BG-85）。
const AREAS := ["ch1_warehouse", "ch4_factory_work", "ch3_office_hall", "ch1_street"]
const WALL := "res://data/props/ch1_secret_wall.tres"
const CRATE := "res://data/props/ch1_crate.tres"
const MIN_CONTRAST := 0.35
const MIN_BODY_CONTRAST := 0.2
const MIN_BODY_DELTA_E := 12.0
const DIFF := 0.04


func run() -> void:
	Settings.use_storage("user://screenshot-probe-settings.cfg")
	Settings.set_reduce_ui_motion(true)
	Settings.set_reduce_flashes(true)
	Story.auto_skip = true
	for id: String in Story.scene_ids():
		Story._seen[StringName(id)] = true
	if OS.get_cmdline_user_args().has("--compare"):
		await _compare()
		await finish()
		return
	var areas: Array = AREAS.duplicate()
	var doors := OS.get_cmdline_user_args().has("--doors")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--areas="):
			areas = Array(arg.trim_prefix("--areas=").split(",", false))
	for area: String in areas:
		if doors:
			await _measure_doors(area)
		else:
			await _measure(area, area == areas[0] and OS.get_cmdline_user_args().has("--perf"))
	print("BREAKABLE_CUES areas=%d failures=%d" % [areas.size(), failures])
	await finish()


func _measure(area: String, perf := false) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load("res://data/levels/%s.tres" % area) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level._next_story_trigger = level._layout.story_triggers.size()
	await clear_enemies()
	snap_camera()
	await wait(TITLE_CARD_TIME)
	while UiLayers.presentation_busy(get_tree()):
		await get_tree().process_frame
	var layout: LevelLayout = level._layout
	var column := int(player.global_position.x / layout.tile_size)
	var placed: Array[Breakable] = []
	for spec in [[WALL, 4], [CRATE, 7]]:
		var col: int = column + int(spec[1])
		var floor_y := layout.floor_below(col, int(player.global_position.y / layout.tile_size) - 2)
		var breakable := Breakable.new()
		breakable.configure(load(spec[0]) as BreakableData, Vector2i(col, int(floor_y / layout.tile_size) - 1), layout.tile_size)
		breakable.position = Vector2(col * layout.tile_size + layout.tile_size * 0.5, floor_y)
		level._entities.add_child(breakable)
		placed.append(breakable)
	var camera := level.camera
	camera.set_physics_process(false)
	camera.position_smoothing_enabled = false
	camera.offset = Vector2.ZERO
	camera.global_position = placed[0].world_center().lerp(placed[1].world_center(), 0.5)
	camera.reset_smoothing()
	level.hud.visible = false
	get_tree().paused = true
	await settle(6)
	capture(area + "-cues")
	var shown := preload("res://tools/viewport_capture.gd").image(get_viewport())
	for b in placed:
		b._look.cracks.clear()
		b._look.crumbs.clear()
		b._look.chips.clear()
		b._look.holes.clear()
		b.queue_redraw()
		b._rim.queue_redraw()
	await settle(4)
	capture(area + "-no-cues")
	var bare := preload("res://tools/viewport_capture.gd").image(get_viewport())
	get_tree().paused = false
	var to_screen := get_viewport().get_final_transform() * get_viewport().get_canvas_transform()
	var ratio := Vector2(shown.get_size()) / (get_viewport().get_final_transform() * get_viewport().get_visible_rect().size)
	for b in placed:
		var world := Rect2(b.global_position + Vector2(-b.size_px.x * 0.5 - 6.0, -b.size_px.y - 1.0), b.size_px + Vector2(12.0, 2.0))
		var a := (to_screen * world.position) * ratio
		var z := (to_screen * world.end) * ratio
		var stats := _contrast(shown, bare, Rect2i(Rect2(a, z - a).abs()))
		print("BREAKABLE_CUE %s %s coverage %.3f contrast %.2f" % [area, b.data.id, stats.x, stats.y])
		if stats.y < MIN_CONTRAST:
			failures += 1
			push_error("[BreakableCuesScenario] %s 的 %s 記號看不清楚（對比 %.2f，覆蓋 %.1f%%）" % [area, b.data.id, stats.y, stats.x * 100.0])
	if perf:
		await _debris_frame_time(placed[0])
	level.queue_free()
	await settle(4)


func _measure_doors(area: String) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load("res://data/levels/%s.tres" % area) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level._next_story_trigger = level._layout.story_triggers.size()
	await clear_enemies()
	await wait(TITLE_CARD_TIME)
	while UiLayers.presentation_busy(get_tree()):
		await get_tree().process_frame
	var layout: LevelLayout = level._layout
	var column := int(player.global_position.x / layout.tile_size)
	var row := int(player.global_position.y / layout.tile_size) - 2
	var placed: Array[Portal] = []
	for i in 3:
		var data := PortalData.new()
		data.id = StringName("cue_door_%d" % i)
		data.width = 32
		data.height = 68
		if i != 1:
			data.target_level = "res://data/levels/ch1_street.tres"
		if i == 2:
			data.requires_flag = &"bg84_cue_not_yet"
		var col := column + 3 + i * 3
		var portal := Portal.new()
		portal.configure(data, Vector2i(col, row))
		portal.area_id = area
		portal.position = Vector2(col * layout.tile_size + layout.tile_size * 0.5, layout.floor_below(col, row))
		level._entities.add_child(portal)
		placed.append(portal)
	var gate := Gate.new()
	var gate_col := column + 13
	gate.configure(load("res://data/props/gate_a.tres") as MechanismData, Vector2i(gate_col, row), layout.tile_size)
	gate.position = Vector2(gate_col * layout.tile_size + layout.tile_size * 0.5, layout.floor_below(gate_col, row))
	level._entities.add_child(gate)
	var camera := level.camera
	camera.set_physics_process(false)
	camera.position_smoothing_enabled = false
	camera.offset = Vector2.ZERO
	camera.global_position = placed[1].global_position + Vector2(30, -34)
	camera.reset_smoothing()
	level.hud.visible = false
	await settle(8)
	# 暫停：閃爍的場景燈、雨與動畫在兩張之間不會變，差別只有狀態記號。
	get_tree().paused = true
	await settle(4)
	capture(area + "-doors")
	var shown := preload("res://tools/viewport_capture.gd").image(get_viewport())
	var to_screen0 := get_viewport().get_final_transform() * get_viewport().get_canvas_transform()
	var ratio0 := Vector2(shown.get_size()) / (get_viewport().get_final_transform() * get_viewport().get_visible_rect().size)
	var bodies: Array = []
	for portal in placed:
		bodies.append([portal.door_state(), Rect2(portal.global_position + portal._opening.position, portal._opening.size).grow(-2.0), Rect2(portal.global_position + Vector2(-portal.data.width * 0.5 - 12.0, -portal.data.height + 8.0), Vector2(7.0, portal.data.height - 16.0))])
	var gate_outer := Rect2(gate.global_position + Vector2(-gate._size.x * 0.5 - Gate.RAIL_W - 1.0, -gate._size.y), Vector2(gate._size.x + Gate.RAIL_W * 2.0 + 2.0, gate._size.y))
	bodies.append([&"gate", Rect2(gate.global_position + Vector2(-gate._size.x * 0.5 + 2.0, -gate._size.y + Gate.HOUSING_H + 4.0), Vector2(gate._size.x - 4.0, gate._size.y - Gate.HOUSING_H - 12.0)), Rect2(gate.global_position + Vector2(-gate._size.x * 0.5 - 16.0, -gate._size.y + Gate.HOUSING_H + 4.0), Vector2(8.0, gate._size.y - Gate.HOUSING_H - 12.0))])
	for i in bodies.size():
		var body: Array = bodies[i]
		var outer: Rect2 = gate_outer if i == bodies.size() - 1 else Rect2(placed[i].global_position + Vector2(-placed[i].data.width * 0.5, -placed[i].data.height), Vector2(placed[i].data.width, placed[i].data.height))
		var body_l := _mean_luma(shown, body[1], to_screen0, ratio0)
		var wall_l := _mean_luma(shown, body[2], to_screen0, ratio0)
		var outline := _outline_contrast(shown, outer, to_screen0, ratio0)
		print("DOOR_BODY %s %s outline %.2f deltaE %.1f (leaf %.3f vs wall %.3f: %.2f)" % [area, body[0], outline.x, outline.y, body_l, wall_l, absf(body_l - wall_l) / (wall_l + 0.05)])
		if outline.x < MIN_BODY_CONTRAST and outline.y < MIN_BODY_DELTA_E:
			failures += 1
			push_error("[BreakableCuesScenario] %s 的門（%s）外框和旁邊的牆分不開（亮度對比 %.2f、顏色差 %.1f）" % [area, body[0], outline.x, outline.y])
	for portal in placed:
		portal.self_modulate.a = 0.0
		portal._decor.visible = false
	gate.self_modulate.a = 0.0
	await settle(6)
	capture(area + "-doors-no-marks")
	var bare := preload("res://tools/viewport_capture.gd").image(get_viewport())
	get_tree().paused = false
	var to_screen := get_viewport().get_final_transform() * get_viewport().get_canvas_transform()
	var ratio := Vector2(shown.get_size()) / (get_viewport().get_final_transform() * get_viewport().get_visible_rect().size)
	for portal in placed:
		var world := Rect2(portal.global_position + Vector2(-20, -72), Vector2(40, 72))
		var a := (to_screen * world.position) * ratio
		var z := (to_screen * world.end) * ratio
		var stats := _contrast(shown, bare, Rect2i(Rect2(a, z - a).abs()))
		print("DOOR_CUE %s %s coverage %.3f contrast %.2f" % [area, portal.door_state(), stats.x, stats.y])
		if stats.y < MIN_CONTRAST:
			failures += 1
			push_error("[BreakableCuesScenario] %s 的門（%s）狀態記號看不清楚（對比 %.2f）" % [area, portal.door_state(), stats.y])
	level.queue_free()
	await settle(4)


func _compare() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load("res://data/levels/ch1_pawnshop.tres") as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level._next_story_trigger = level._layout.story_triggers.size()
	await clear_enemies()
	await wait(TITLE_CARD_TIME)
	while UiLayers.presentation_busy(get_tree()):
		await get_tree().process_frame
	var layout: LevelLayout = level._layout
	var row := int(player.global_position.y / layout.tile_size) - 2
	for spec in [[WALL, 69], [CRATE, 76]]:
		var col: int = spec[1]
		var floor_y := layout.floor_below(col, row)
		var breakable := Breakable.new()
		breakable.configure(load(spec[0]) as BreakableData, Vector2i(col, int(floor_y / layout.tile_size) - 1), layout.tile_size)
		breakable.position = Vector2(col * layout.tile_size + layout.tile_size * 0.5, floor_y)
		level._entities.add_child(breakable)
	player.global_position = Vector2(63 * layout.tile_size, layout.floor_below(63, row) - 2.0)
	var camera := level.camera
	camera.set_physics_process(false)
	camera.position_smoothing_enabled = false
	camera.offset = Vector2.ZERO
	camera.global_position = Vector2(72.5 * layout.tile_size, layout.floor_below(72, row) - 40.0)
	camera.reset_smoothing()
	await settle(8)
	capture("compare-game")
	level.hud.visible = false
	var base := camera.zoom
	camera.limit_left = -100000
	camera.limit_right = 100000
	camera.limit_top = -100000
	camera.limit_bottom = 100000
	camera.zoom = base * 1.8
	camera.global_position = Vector2(73.0 * layout.tile_size, layout.floor_below(72, row) - 32.0)
	camera.reset_smoothing()
	await settle(8)
	capture("compare-zoom")
	level.queue_free()
	await settle(4)


## 碎塊池滿與空交替各量 4 輪、每輪 90 格，印出每影格耗時的中位數（毫秒）。
func _debris_frame_time(near: Breakable) -> void:
	var pool := DebrisPool.near(near)
	var full: Array[float] = []
	var empty: Array[float] = []
	for round_index in 8:
		var with_debris := round_index % 2 == 0
		var samples: Array[float] = full if with_debris else empty
		await wait(0.6)
		var last := Time.get_ticks_usec()
		for frame in 90:
			if with_debris and frame % 20 == 0:
				for i in DebrisPool.CAPACITY:
					pool.spawn(near.world_center(), Vector2(randf_range(-120, 120), randf_range(-160, -40)), near.global_position.y, 2.5, near.data.color)
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			samples.append((now - last) / 1000.0)
			last = now
	full.sort()
	empty.sort()
	print("DEBRIS_FRAME_TIME full %.2f ms empty %.2f ms (median of %d frames each, pool %d)" % [full[full.size() / 2], empty[empty.size() / 2], full.size(), DebrisPool.CAPACITY])


## 外框左、上、右三邊：框內 0.5～2.5 像素的窄條對框外 1.5～5 像素的窄條，明暗對比（Weber）的平均。
static func _outline_contrast(image: Image, outer: Rect2, to_screen: Transform2D, ratio: Vector2) -> Vector2:
	var sides := [
		[Rect2(outer.position.x + 0.5, outer.position.y + 4.0, 2.0, outer.size.y - 8.0), Rect2(outer.position.x - 5.0, outer.position.y + 4.0, 3.5, outer.size.y - 8.0)],
		[Rect2(outer.end.x - 2.5, outer.position.y + 4.0, 2.0, outer.size.y - 8.0), Rect2(outer.end.x + 1.5, outer.position.y + 4.0, 3.5, outer.size.y - 8.0)],
		[Rect2(outer.position.x + 4.0, outer.position.y + 0.5, outer.size.x - 8.0, 2.0), Rect2(outer.position.x + 4.0, outer.position.y - 5.0, outer.size.x - 8.0, 3.5)],
	]
	var total := 0.0
	var delta := 0.0
	for side: Array in sides:
		var inside := _mean_color(image, side[0], to_screen, ratio)
		var outside := _mean_color(image, side[1], to_screen, ratio)
		total += absf(inside.get_luminance() - outside.get_luminance()) / (outside.get_luminance() + 0.05)
		delta += _lab(inside).distance_to(_lab(outside))
	return Vector2(total / sides.size(), delta / sides.size())


static func _mean_color(image: Image, world: Rect2, to_screen: Transform2D, ratio: Vector2) -> Color:
	var a := (to_screen * world.position) * ratio
	var z := (to_screen * world.end) * ratio
	var area := Rect2i(Rect2(a, z - a).abs()).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var sum := Vector3.ZERO
	var count := 0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var c := image.get_pixel(x, y)
			sum += Vector3(c.r, c.g, c.b)
			count += 1
	sum /= maxf(1.0, float(count))
	return Color(sum.x, sum.y, sum.z)


## sRGB（截圖是 8 位元 sRGB）→ CIELAB（D65）。
static func _lab(color: Color) -> Vector3:
	var lin := color.srgb_to_linear()
	var x := (0.4124 * lin.r + 0.3576 * lin.g + 0.1805 * lin.b) / 0.95047
	var y := 0.2126 * lin.r + 0.7152 * lin.g + 0.0722 * lin.b
	var z := (0.0193 * lin.r + 0.1192 * lin.g + 0.9505 * lin.b) / 1.08883
	var f := func(t: float) -> float: return pow(t, 1.0 / 3.0) if t > 0.008856 else 7.787 * t + 16.0 / 116.0
	var fx: float = f.call(x)
	var fy: float = f.call(y)
	var fz: float = f.call(z)
	return Vector3(116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))


## 一塊世界範圍在截圖裡的平均亮度。
static func _mean_luma(image: Image, world: Rect2, to_screen: Transform2D, ratio: Vector2) -> float:
	var a := (to_screen * world.position) * ratio
	var z := (to_screen * world.end) * ratio
	var area := Rect2i(Rect2(a, z - a).abs()).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var sum := 0.0
	var count := 0
	for y in range(area.position.y, area.end.y, 2):
		for x in range(area.position.x, area.end.x, 2):
			sum += image.get_pixel(x, y).get_luminance()
			count += 1
	return sum / maxf(1.0, float(count))


## x：記號改變的像素佔範圍的比例；y：那些像素的平均 Weber 對比。
static func _contrast(shown: Image, bare: Image, rect: Rect2i) -> Vector2:
	var area := rect.intersection(Rect2i(Vector2i.ZERO, shown.get_size()))
	var changed := 0
	var total := 0
	var sum := 0.0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			total += 1
			var on := shown.get_pixel(x, y)
			var off := bare.get_pixel(x, y)
			if maxf(maxf(absf(on.r - off.r), absf(on.g - off.g)), absf(on.b - off.b)) <= DIFF:
				continue
			changed += 1
			sum += absf(on.get_luminance() - off.get_luminance()) / (off.get_luminance() + 0.05)
	return Vector2(float(changed) / maxf(1.0, float(total)), sum / maxf(1.0, float(changed)))
