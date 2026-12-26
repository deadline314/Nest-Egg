class_name EnemyWallScenario
extends ScenarioBase
## 敵人和背後的牆分不分得開（BG-158）：在同一區的幾個位置各拍一張，並印出「她身上的像素」和「緊貼著她的牆」差幾倍亮。
## 把她染色再讀一次畫面，顏色跟著變的地方就是她（牆上的影子不算）；把她藏起來再讀一次，就是她背後的牆。
## 用法：--scenario=enemy_wall [--level=ch4_factory_cleaning] [--enemy=atropos] [--spots=48,58,64,83] [--row=20] [--dark] [--light=low]
##       --enemy=level：這一區自己的敵人，各在他原本站的地方量；--skins=sweeper,ch2_escort 只量這幾種外觀，--at=77,97 只量這幾格。
## 至少要 WANTED 倍；不到就以失敗結束。

const WANTED := 2.0
const RING := 14           ## 牆取離身體多遠以內（畫面像素）
const GAP := 3             ## 緊貼輪廓的幾個像素是混色，不算
const CHANGED := 0.004     ## 染色前後差這麼多才算她
const PLAYER_AWAY := 7.0   ## 主角離她幾格：太近槍燈會幫忙照亮


func run() -> void:
	var options := {"level": "ch4_factory_cleaning", "enemy": "atropos", "spots": "48,58,64,83", "row": "20", "skins": "", "at": ""}
	var dark := false
	for argument in OS.get_cmdline_user_args():
		dark = dark or argument == "--dark"
		var pair := argument.trim_prefix("--").split("=")
		if pair.size() == 2 and options.has(pair[0]):
			options[pair[0]] = pair[1]
		if argument == "--light=low":
			Settings.set_light_quality(LightQuality.Tier.LOW)
	process_mode = Node.PROCESS_MODE_ALWAYS
	Story.auto_skip = true
	Enemy.activation_culling_enabled = false
	EnemyEntrance.enabled = false
	GameState.start_new_run(GameState.difficulties[1])
	var data := (load("res://data/levels/%s.tres" % options["level"]) as LevelData).duplicate()
	data.intro_scene = &""
	data.show_chapter_card = false
	level = Level.new()
	level.configure(data)
	add_child(level)
	await settle(40)
	player = level.player
	player.health.setup(999, 0.0)
	level.hud.visible = false
	for prompt in level.find_children("*", "", true, false):
		if prompt is WorldPrompt:
			prompt.hide()
	if options["enemy"] == "level":
		for found: Array in _standing(options):
			options["enemy"] = found[0]
			await _shoot(found[1], found[2], options, dark)
	else:
		for text: String in (options["spots"] as String).split(","):
			await _shoot(float(text), float(options["row"]) * 16.0, options, dark)
	await finish()


## 關卡裡的敵人：[資料檔名, 第幾格, 腳底的高度]。
func _standing(options: Dictionary) -> Array:
	var wanted: PackedStringArray = (options["skins"] as String).split(",", false)
	var columns: PackedStringArray = (options["at"] as String).split(",", false)
	var out := []
	for enemy: Enemy in get_tree().get_nodes_in_group(&"enemies"):
		if enemy.data.rig_skin != "" and (wanted.is_empty() or enemy.data.rig_skin in wanted) \
				and (columns.is_empty() or str(int(enemy.global_position.x / 16.0)) in columns):
			out.append([enemy.data.resource_path.get_file().get_basename(), enemy.global_position.x / 16.0, enemy.global_position.y + 2.0])
	print("[enemy_wall] %s 有 %d 個" % [options["level"], out.size()])
	return out


func _shoot(tile: float, floor_y: float, options: Dictionary, dark: bool) -> void:
	await clear_enemies()
	var enemy := spawn_enemy("res://data/enemies/%s.tres" % options["enemy"], tile, floor_y - 2.0)
	enemy._flinch_left = INF
	if enemy is PatternBoss:
		enemy.fsm.transition(&"idle")
	for away: float in [-PLAYER_AWAY, PLAYER_AWAY, -PLAYER_AWAY * 0.5, PLAYER_AWAY * 0.5]:   # 那一側是牆就換邊
		player.teleport_to(Vector2((tile + away) * 16.0, floor_y))
		player.set_physics_process(false)   # 那裡沒有地板也不掉下去，鏡頭才留在敵人的高度
		await settle(8)
		snap_camera()
		await settle(2)
		if absf(player.global_position.x - (tile + away) * 16.0) < 24.0 and get_viewport().get_visible_rect().grow(-40.0).has_point(get_viewport().get_canvas_transform() * (enemy.global_position + Vector2(0.0, -24.0))):
			break
	if dark and enemy.has_method(&"_lights_out"):
		enemy.call(&"_lights_out")
	await wait(2.0)
	snap_camera()
	await settle(4)
	var label := "%s-%s-%d%s" % [options["level"], options["enemy"], int(tile), "-dark" if dark else ""]
	get_tree().paused = true   # 滴水、煙和動作停住，前後兩張不一樣的地方才只有她
	await settle(2)
	await capture(label)
	var with_her := get_viewport().get_texture().get_image()
	enemy.rig.modulate = Color.BLACK
	await settle(2)
	var tinted := get_viewport().get_texture().get_image()
	enemy.rig.modulate = Color.WHITE
	await settle(2)
	var again := get_viewport().get_texture().get_image()
	enemy.hide()
	await settle(2)
	var without := get_viewport().get_texture().get_image()
	enemy.show()
	get_tree().paused = false
	var found := _measure(with_her, again, tinted, without, enemy)
	var ratio: float = found["ratio"]
	print("[enemy_wall] %s 身體 %.3f 牆 %.3f 差 %.2f 倍（螢幕上看起來 %.2f 倍）" % [label, found["body"], found["wall"], ratio, found["seen"]])
	if ratio < WANTED:
		failures += 1


static func _apart(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


func _measure(with_her: Image, again: Image, tinted: Image, without: Image, enemy: Enemy) -> Dictionary:
	var to_screen := get_viewport().get_canvas_transform()
	var scale := float(with_her.get_width()) / get_viewport().get_visible_rect().size.x
	var feet := (to_screen * enemy.global_position) * scale
	var zoom := to_screen.get_scale().x * scale
	var area := Rect2i(Rect2(feet + Vector2(-34, -66) * zoom, Vector2(68, 64) * zoom)).intersection(Rect2i(Vector2i.ZERO, with_her.get_size()))
	var body := BitMap.new()
	body.create(area.size)
	for y in area.size.y:
		for x in area.size.x:
			var at := area.position + Vector2i(x, y)
			var a := with_her.get_pixelv(at)
			var b := tinted.get_pixelv(at)
			body.set_bit(x, y, _apart(a, b) > maxf(CHANGED, _apart(a, again.get_pixelv(at)) * 3.0))   # 自己會動的背景不算
	body.grow_mask(2, Rect2i(Vector2i.ZERO, area.size))   # 身上本來就黑的線染了也看不出來，補起來再縮回去
	body.grow_mask(-2, Rect2i(Vector2i.ZERO, area.size))
	var near := body.duplicate() as BitMap
	near.grow_mask(GAP, Rect2i(Vector2i.ZERO, area.size))
	var ring := body.duplicate() as BitMap
	ring.grow_mask(RING, Rect2i(Vector2i.ZERO, area.size))
	var sums := [0.0, 0.0]
	var counts := [0, 0]
	for y in area.size.y:
		for x in area.size.x:
			var on_her := body.get_bit(x, y)
			if not on_her and (near.get_bit(x, y) or not ring.get_bit(x, y)):
				continue
			var slot := 0 if on_her else 1
			sums[slot] += LightKit.luminance((with_her if on_her else without).get_pixelv(area.position + Vector2i(x, y)))
			counts[slot] += 1
	var her: float = sums[0] / maxf(1.0, counts[0])
	var wall: float = sums[1] / maxf(1.0, counts[1])
	var seen := [pow(maxf(her, 0.0), 1.0 / 2.2), pow(maxf(wall, 0.0), 1.0 / 2.2)]
	return {"body": her, "wall": wall, "ratio": maxf(her, wall) / maxf(minf(her, wall), 0.0005), "seen": maxf(seen[0], seen[1]) / maxf(minf(seen[0], seen[1]), 0.01)}
