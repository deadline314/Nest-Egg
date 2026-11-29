class_name LightningScenario
extends ScenarioBase
## BG-102 閃電的畫面驗收（原生 Forward+）：
## - 遠閃：第一章港區街道（夜）、電話亭巷、第六章港區廣場（暴雨，真正會打遠閃的區域）。每區拍閃前、舊做法的整面閃白（修前）、
##   以及新遠閃的五個時刻（預閃、主閃、兩閃之間、再閃或餘光、餘光尾）。
##   檢查：主閃那一格，畫面中央 60%×60% 的平均亮度（Rec.709 luma，0～1）比閃前多不超過 FAR_LUMA_LIMIT；主角身上的全白像素比例不增加。
## - 近閃（只給第六章屋頂；地圖還沒有，用第一章屋頂代拍）：同樣五個時刻，主角全白像素比例不超過 NEAR_WHITE_LIMIT。
## 拍攝時雨藏起來、隨機閃電關掉、閃電固定成最近的那一種（最亮）以量最壞情況。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=lightning

const FAR_LEVELS := ["ch1_street", "ch1_booth_alley", "ch6_harbor_plaza"]
const NEAR_LEVEL := "ch1_rooftop"
const FAR_LUMA_LIMIT := 0.02
const NEAR_WHITE_LIMIT := 0.02
const CENTER_SHARE := 0.6


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	for id: String in FAR_LEVELS:
		await _open(id)
		await _shoot(id, LightningBolt.Kind.FAR)
		await finish()
	await _open(NEAR_LEVEL)
	await _shoot(NEAR_LEVEL, LightningBolt.Kind.NEAR)
	await finish()
	print("LIGHTNING failures=%d" % failures)


func _open(id: String) -> void:
	level = Level.new()
	level.configure(load("res://data/levels/%s.tres" % id) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level.hud.visible = false
	level._next_story_trigger = level._layout.story_triggers.size()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	level._lighting._lightning_gap = 1.0e9
	if level._rain != null:
		level._rain.visible = false
	player.velocity = Vector2.ZERO
	snap_camera()
	await wait(TITLE_CARD_TIME)
	while UiLayers.presentation_busy(get_tree()):
		await wait(0.2)
	# 等鏡頭停穩，閃前、修前、修後才是同一格。
	await wait(3.0)


func _shoot(id: String, kind: LightningBolt.Kind) -> void:
	var lighting := level._lighting
	# 取樣時停住光影控制器，每一格直接設定閃電的時刻再套用（截圖編碼很慢，讓它自己走會跳過好幾個階段）。
	lighting.set_process(false)
	lighting.snap()
	# 鏡頭與主角也停住（瞄準的前瞻會讓鏡頭慢慢偏），每一張才是同一格。
	var camera := get_viewport().get_camera_2d()
	for node: Node in [camera, player]:
		if node != null:
			node.process_mode = Node.PROCESS_MODE_DISABLED
	await settle(2)
	var before := await _frame()
	capture("BG-102-%s-before" % id)
	var base_luma := center_luma(before)
	var base_white := _player_white(before)
	# 修前：舊做法是把冷白色直接加到環境光上（整個畫面一起亮），之後 0.22 秒再閃一次。
	lighting.flash(LightingController.LIGHTNING_COLOR, 1.0, 0.18)
	lighting.snap()
	var legacy := await _frame()
	capture("BG-102-%s-legacy" % id)
	print("LIGHTNING %s legacy centre luma +%.3f" % [id, center_luma(legacy) - base_luma])
	lighting._flash_level = 0.0
	lighting.snap()
	lighting._lightning_gap = 0.0
	lighting._near_gap = 0.0
	if not lighting.strike(kind):
		failures += 1
		push_error("[LightningScenario] %s：打不出閃電" % id)
		return
	var bolt := lighting.current_bolt()
	bolt.set_distance(LightningBolt.FAR_HEARD_KM.x if kind == LightningBolt.Kind.FAR else LightningBolt.NEAR_KM.x)
	var moments := [bolt._pulse_start[0] * 0.8, bolt._pulse_start[0] + 0.02]
	if bolt.pulse_count() > 1:
		moments.append((bolt._pulse_end[0] + bolt._pulse_start[1]) * 0.5)
		moments.append(bolt._pulse_start[1] + 0.015)
	else:
		moments.append(bolt._pulse_end[0] + 0.03)
		moments.append(bolt._glow_start + 0.08)
	moments.append(bolt._glow_start + (bolt.duration - bolt._glow_start) * 0.6)
	var main_luma := 0.0
	var main_white := 0.0
	for i in moments.size():
		lighting._bolt_time = float(moments[i])
		lighting.snap()
		var image := await _frame()
		capture("BG-102-%s-%s-%d" % [id, "far" if kind == LightningBolt.Kind.FAR else "near", i])
		var luma := center_luma(image)
		var white := _player_white(image)
		print("LIGHTNING %s t=%.3f sky=%.2f scene=%.2f centre luma %+.4f player white %.4f" % [id, float(moments[i]), lighting.lightning_level(), lighting.scene_lightning_level(), luma - base_luma, white])
		if i == 1:
			main_luma = luma
			main_white = white
	lighting._bolt_time = -1.0
	lighting._lightning_gap = 1.0e9
	lighting.set_process(true)
	var lift := main_luma - base_luma
	if kind == LightningBolt.Kind.FAR:
		print("LIGHTNING %s far main-flash centre luma +%.4f (limit %.2f) %s" % [id, lift, FAR_LUMA_LIMIT, "ok" if lift <= FAR_LUMA_LIMIT else "FAIL"])
		if lift > FAR_LUMA_LIMIT:
			failures += 1
			push_error("[LightningScenario] %s：遠閃讓畫面中央亮了 %.4f，超過 %.2f" % [id, lift, FAR_LUMA_LIMIT])
		# 雨水花與霓虹的閃爍會讓同一格的全白像素差個 0.002 左右，超過這個量才算變白。
		if main_white > base_white + 0.003:
			failures += 1
			push_error("[LightningScenario] %s：遠閃讓主角變白（%.4f → %.4f）" % [id, base_white, main_white])
	else:
		print("LIGHTNING %s near main-flash centre luma +%.4f, player white %.4f (limit %.2f)" % [id, lift, main_white, NEAR_WHITE_LIMIT])
		if main_white > NEAR_WHITE_LIMIT:
			failures += 1
			push_error("[LightningScenario] %s：近閃讓主角全白像素 %.4f，超過 %.2f" % [id, main_white, NEAR_WHITE_LIMIT])


## 等這一格畫完再讀畫面。
func _frame() -> Image:
	await RenderingServer.frame_post_draw
	return preload("res://tools/viewport_capture.gd").image(get_viewport())


## 畫面中央 60%×60% 的平均亮度（sRGB 編碼後的 Rec.709 luma，0～1），隔一個像素取樣。
static func center_luma(image: Image) -> float:
	var w := image.get_width()
	var h := image.get_height()
	var x0 := int(w * (1.0 - CENTER_SHARE) * 0.5)
	var y0 := int(h * (1.0 - CENTER_SHARE) * 0.5)
	var total := 0.0
	var count := 0
	for y in range(y0, h - y0, 2):
		for x in range(x0, w - x0, 2):
			var c := image.get_pixel(x, y)
			total += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			count += 1
	return total / maxf(1.0, count)


## 主角周圍（腳底往上約 48 個世界像素）的全白像素比例（三個色版都 > 0.92）。
func _player_white(image: Image) -> float:
	var viewport := get_viewport()
	var to_screen := viewport.get_final_transform() * viewport.get_canvas_transform()
	var top_left := to_screen * (player.global_position + Vector2(-14.0, -50.0))
	var bottom_right := to_screen * (player.global_position + Vector2(14.0, 0.0))
	var rect := Rect2i(Vector2i(top_left), Vector2i(bottom_right - top_left)).intersection(Rect2i(0, 0, image.get_width(), image.get_height()))
	var white := 0
	var count := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := image.get_pixel(x, y)
			white += 1 if c.r > 0.92 and c.g > 0.92 and c.b > 0.92 else 0
			count += 1
	return float(white) / maxf(1.0, count)
