class_name GameplayColorsScenario
extends ScenarioBase
## 區域色調不能吃掉遊戲性的顏色（BG-78）：每個有色彩腳本的區域，在該區的光影下畫出
## 危險預兆（Palette.DANGER）、互動標記（Palette.CYAN）並看主角本身（粉紅頭髮與霓虹），量畫面上的色相與飽和度。
## 色塊用原本的顏色、不加 HDR 亮度：加亮的紅在紅色版到頂後本來就會偏白（沒有任何調色也是），量不出調色的影響。
## 門檻：預兆與標記的色相和原色相差不超過 MAX_HUE_SHIFT 度、飽和度（接近螢幕顯示的值）至少 MIN_SATURATION；
## 主角最鮮豔的 5% 像素飽和度至少 MIN_PLAYER_SATURATION；主角霓虹的光暈面積與全白比例不超過 MAX_PLAYER_HALO、MAX_PLAYER_WHITE。不合格的區域記錯誤。
## 主角的像素用「同一格藏起主角再拍一次」的差異找出來：只用主角周圍的方框時，亮的區域（白牆）背景也算進去，
## 量到的是方框裡主角佔多少而不是主角本身的顏色，同一區換個出生點或姿勢就在 0.3～0.6 之間跳（BG-82）。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=gameplay_colors [--areas=a,b]

const MAX_HUE_SHIFT := 20.0
## 原色的飽和度：DANGER 0.69、CYAN 0.79；門檻是保留原色飽和度的約 65%（旁邊有彩色燈時會被照偏一點，例如閘門廳的青色電話亭燈）。
const MIN_SATURATION := 0.45
const MIN_PLAYER_SATURATION := 0.4
## 主角霓虹的光暈（BG-82）：開泛光時主角佔的畫面面積最多是關泛光時的幾倍、主角像素裡全白的比例上限。
## 2026-11-29 量 43 區最大 1.93（第四章當舖）與 0.7%，遊戲倍率下光暈柔和、軀幹看得清楚；上限略高於現況，光暈蓋住軀幹時會超過。
const MAX_PLAYER_HALO := 2.2
const MAX_PLAYER_WHITE := 0.01
const PROBE := Vector2(20, 20)
## 算作主角像素的最小色版差（8 位元 sRGB 約 20 階）：主角的接地影子與輪廓光造成的小差異不算。
const PLAYER_DIFF := 0.08


func run() -> void:
	Settings.use_storage("user://screenshot-probe-settings.cfg")
	Settings.set_reduce_ui_motion(true)
	Settings.set_reduce_flashes(true)
	Story.auto_skip = true
	for id: String in Story.scene_ids():
		Story._seen[StringName(id)] = true
	var areas := Array(ColorScript.area_ids())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--areas="):
			areas = Array(arg.trim_prefix("--areas=").split(",", false))
	areas.sort()
	var worst := {"danger": 0.0, "marker": 0.0, "player": 1.0, "halo": 0.0}
	for area: String in areas:
		GameState.start_new_run(GameState.difficulties[1])
		level = Level.new()
		level.configure(load("res://data/levels/%s.tres" % area) as LevelData)
		add_child(level)
		await settle(30)
		player = level.player
		player.health.setup(999, 0.0)
		level.hud.visible = false
		level._next_story_trigger = level._layout.story_triggers.size()
		await clear_enemies()
		snap_camera()
		await wait(TITLE_CARD_TIME)
		# 轉場或章末卡還在時等它結束（演出線的 UiLayers.presentation_busy），取樣才不會拍到黑幕。
		while UiLayers.presentation_busy(get_tree()):
			await get_tree().process_frame
		var feet := player.global_position
		# 色塊放在主角朝畫面中央的那一側（鏡頭可能讓主角靠近畫面邊緣）。
		var screen_x := (get_viewport().get_canvas_transform() * feet).x
		var side := -1.0 if screen_x > get_viewport().get_visible_rect().size.x * 0.5 else 1.0
		var danger := _probe(Palette.DANGER, feet + Vector2(40 * side, -64))
		var marker := _probe(Palette.CYAN, feet + Vector2(72 * side, -40))
		get_tree().paused = true
		await settle(4)
		capture(area)
		var image := preload("res://tools/viewport_capture.gd").image(get_viewport())
		var to_screen := get_viewport().get_final_transform() * get_viewport().get_canvas_transform()
		var ratio := Vector2(image.get_size()) / (get_viewport().get_final_transform() * get_viewport().get_visible_rect().size)
		var danger_hsv := _mean_hsv(image, _screen_rect(danger, to_screen, ratio))
		var marker_hsv := _mean_hsv(image, _screen_rect(marker, to_screen, ratio))
		var bare := await _frame_without_player()
		var player_sat := _vivid_saturation(image, bare, _screen_rect_world(Rect2(feet - Vector2(26, 64), Vector2(52, 62)), to_screen, ratio))
		# 主角霓虹的光暈：同一格關掉泛光再拍一次（主角在與不在），光暈面積 = 開泛光時主角改變的像素 ÷ 關泛光時的。
		var env := LightKit.environment()
		var glow_before := env.glow_intensity
		env.glow_intensity = 0.0
		await settle(2)
		var flat := preload("res://tools/viewport_capture.gd").image(get_viewport())
		var flat_bare := await _frame_without_player()
		env.glow_intensity = glow_before
		var glow_box := _screen_rect_world(Rect2(feet - Vector2(44, 84), Vector2(88, 96)), to_screen, ratio)
		var glow := _glow_stats(image, bare, flat, flat_bare, glow_box)
		get_tree().paused = false
		var danger_shift := ColorScript.hue_distance(danger_hsv.x, Palette.DANGER.h * 360.0)
		var marker_shift := ColorScript.hue_distance(marker_hsv.x, Palette.CYAN.h * 360.0)
		print("GAMEPLAY_COLOR %s danger hue %.0f(+%.0f) sat %.2f | marker hue %.0f(+%.0f) sat %.2f | player sat %.2f | glow halo %.2f white %.3f"
			% [area, danger_hsv.x, danger_shift, danger_hsv.y, marker_hsv.x, marker_shift, marker_hsv.y, player_sat, glow.x, glow.y])
		var problems := PackedStringArray()
		if danger_shift > MAX_HUE_SHIFT or danger_hsv.y < MIN_SATURATION:
			problems.append("危險預兆（色相偏 %.0f 度、飽和度 %.2f）" % [danger_shift, danger_hsv.y])
		if marker_shift > MAX_HUE_SHIFT or marker_hsv.y < MIN_SATURATION:
			problems.append("互動標記（色相偏 %.0f 度、飽和度 %.2f）" % [marker_shift, marker_hsv.y])
		if player_sat < MIN_PLAYER_SATURATION:
			problems.append("主角（最鮮豔的 5%% 像素飽和度 %.2f）" % player_sat)
		if glow.x > MAX_PLAYER_HALO or glow.y > MAX_PLAYER_WHITE:
			problems.append("主角的發光（光暈面積 %.2f 倍、全白 %.1f%%）" % [glow.x, glow.y * 100.0])
		if not problems.is_empty():
			failures += 1
			push_error("[GameplayColorsScenario] %s 的遊戲性顏色檢查不過：%s" % [area, "、".join(problems)])
		worst["danger"] = maxf(worst["danger"], danger_shift)
		worst["marker"] = maxf(worst["marker"], marker_shift)
		worst["player"] = minf(worst["player"], player_sat)
		worst["halo"] = maxf(worst["halo"], glow.x)
		level.queue_free()
		await settle(4)
	print("GAMEPLAY_COLORS areas=%d worst danger shift %.0f marker shift %.0f player sat %.2f halo %.2f failures=%d" % [areas.size(), worst["danger"], worst["marker"], worst["player"], worst["halo"], failures])
	await finish()


## 一塊畫在世界裡、跟預兆同樣材質路徑（一般的畫布項目，受環境光與後製影響）的色塊。
func _probe(color: Color, center: Vector2) -> Polygon2D:
	var probe := Polygon2D.new()
	probe.color = color
	probe.polygon = PackedVector2Array([-PROBE * 0.5, Vector2(PROBE.x, -PROBE.y) * 0.5, PROBE * 0.5, Vector2(-PROBE.x, PROBE.y) * 0.5])
	probe.global_position = center
	probe.z_as_relative = false
	probe.z_index = WorldLayers.FX
	level._world.add_child(probe)
	return probe


func _screen_rect(probe: Polygon2D, to_screen: Transform2D, ratio: Vector2) -> Rect2:
	return _screen_rect_world(Rect2(probe.global_position - PROBE * 0.3, PROBE * 0.6), to_screen, ratio)


static func _screen_rect_world(world: Rect2, to_screen: Transform2D, ratio: Vector2) -> Rect2:
	var a := (to_screen * world.position) * ratio
	var b := (to_screen * world.end) * ratio
	return Rect2(a, b - a).abs()


## 一塊的平均色相（度）、平均飽和度（接近螢幕顯示的值）。
static func _mean_hsv(image: Image, rect: Rect2) -> Vector2:
	var area := Rect2i(rect).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var sum := Vector2.ZERO
	var saturation := 0.0
	var count := 0
	for y in range(area.position.y, area.end.y, 2):
		for x in range(area.position.x, area.end.x, 2):
			var color := image.get_pixel(x, y)
			sum += Vector2.from_angle(color.h * TAU)
			saturation += color.s
			count += 1
	if count == 0:
		return Vector2(-1, 0)
	return Vector2(fposmod(rad_to_deg(sum.angle()), 360.0), saturation / count)


## 同一格藏起主角再拍一次（暫停中，世界不動）。
func _frame_without_player() -> Image:
	player.visible = false
	await settle(2)
	var bare := preload("res://tools/viewport_capture.gd").image(get_viewport())
	player.visible = true
	await settle(2)
	return bare


## x：開泛光時主角改變的像素數 ÷ 關泛光時的（光暈把主角的範圍放大幾倍）；y：開泛光時主角像素裡三個色版都到頂（> 0.97）的比例。
static func _glow_stats(image: Image, bare: Image, flat: Image, flat_bare: Image, rect: Rect2) -> Vector2:
	var area := Rect2i(rect).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var lit := 0
	var plain := 0
	var white := 0
	for y in range(area.position.y, area.end.y, 2):
		for x in range(area.position.x, area.end.x, 2):
			var color := image.get_pixel(x, y)
			if _differs(color, bare.get_pixel(x, y)):
				lit += 1
				if color.r > 0.97 and color.g > 0.97 and color.b > 0.97:
					white += 1
			if _differs(flat.get_pixel(x, y), flat_bare.get_pixel(x, y)):
				plain += 1
	return Vector2(float(lit) / maxf(1.0, float(plain)), float(white) / maxf(1.0, float(lit)))


static func _differs(a: Color, b: Color) -> bool:
	return maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), absf(a.b - b.b)) > PLAYER_DIFF


## 主角像素（和藏起主角的同一格比，任一色版差超過 PLAYER_DIFF）裡最鮮豔的那 5% 的飽和度（頭髮、鞋與霓虹；衣服大半是深色的）。
static func _vivid_saturation(image: Image, bare: Image, rect: Rect2) -> float:
	var area := Rect2i(rect).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var values: Array[float] = []
	for y in range(area.position.y, area.end.y, 2):
		for x in range(area.position.x, area.end.x, 2):
			var color := image.get_pixel(x, y)
			var behind := bare.get_pixel(x, y)
			if color.v > 0.15 and _differs(color, behind):
				values.append(color.s)
	if values.is_empty():
		return 0.0
	values.sort()
	return values[int(values.size() * 0.95)]
