class_name PartTrialScenario
extends GunfireScenario
## 武器零件短片（NE-641）：原本的槍 → 買、裝上 → 燒 → 升到三級 → 拍火、盾 → 退回 → 存檔、離開、讀檔 → 還是裝著。
## 用法：python tools/remote_run.py movie --scenario=part_trial --seconds=40
const SAVE := "user://part_trial.json"
const DRAGON := &"spread_dragon"
var _note := Label.new()
var _veil := ColorRect.new()
var _at := "ch2_loading:40"


func run() -> void:
	setup_stage()
	await _enter()
	Progression.reset_run()
	Progression.add_credits(620)
	PartShop.add_materials(20)
	player.loadout.select(player.loadout.equip(load("res://data/weapons/spread.tres") as WeaponData))
	await wait(0.6)
	print("REEL start %d" % Engine.get_process_frames())
	await _fade(0.0)
	_say("原本的霰彈槍")
	var a := _put("grunt", 5.0)
	await wait(0.35); await _shoot(a); await wait(0.5); a.queue_free()
	await _bag(&"buy")
	_say("裝上龍息口")
	a = _put("grunt", 5.0)
	await wait(0.35); await _shoot(a); await wait(1.8); a.queue_free()
	await _bag(&"upgrade", 2)
	_say("第三級：會停下來拍火")
	a = _put("grunt", 5.0)
	await wait(0.3); await _shoot(a); await wait(2.0); a.queue_free()
	_say("第三級：盾擋不住火")
	a = _put("collector_shield", 5.0)
	await wait(0.3); await _shoot(a); await wait(1.6); a.queue_free()
	await _bag(&"refund")
	_say("存檔、離開")
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(RunSnapshot.capture("res://data/levels/%s.tres" % _at.split(":")[0], level.run_snapshot())))
	file.close()
	await wait(0.4); await _fade(1.0)
	level.queue_free(); await settle(5)
	Progression.reset_run()
	print("REEL cleared credits=%d owns=%s" % [Progression.credits, Progression.parts.owns(DRAGON)])
	var prepared := RunSnapshot.prepare(JSON.parse_string(FileAccess.get_file_as_string(SAVE)))
	if prepared.has("error"): push_error("REEL %s" % prepared["error"])
	await _enter(func() -> void: RunSnapshot.apply(prepared["data"]))
	player.loadout.restore(prepared["data"]["runtime"]["loadout"], load("res://data/weapons/pistol.tres") as WeaponData)
	await wait(0.6)
	_say("讀檔回來，還裝著")
	await _fade(0.0)
	a = _put("grunt", 5.0)
	await wait(0.35); await _shoot(a); await wait(1.5)
	await _fade(1.0)
	print("REEL end %d credits=%d" % [Engine.get_process_frames(), Progression.credits])
	AimInput.set_virtual_gamepad(player, false)
	await finish()


## 字幕、黑幕和場地；接著呼叫 _enter()。
func setup_stage() -> void:
	Settings.set_skip_cutscenes(true)
	Story.auto_skip = true
	Enemy.activation_culling_enabled = false
	seed(641)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--place="): _at = a.trim_prefix("--place=")
	_place = _at
	var layer := CanvasLayer.new(); layer.layer = 120; add_child(layer)
	_veil.color = Color.BLACK; _veil.set_anchors_preset(Control.PRESET_FULL_RECT); layer.add_child(_veil)
	_note.add_theme_font_override(&"font", Typography.font(&"body"))
	_note.position = Vector2(250, 10); _note.add_theme_font_size_override(&"font_size", 12)
	_note.add_theme_color_override(&"font_outline_color", Color(0.05, 0.02, 0.04)); _note.add_theme_constant_override(&"outline_size", 4)
	layer.add_child(_note)


func _enter(before := Callable()) -> void:
	await _open()
	if before.is_valid(): before.call()
	for i in 600:
		if not get_tree().paused: break
		await get_tree().process_frame
	for act: Node in find_children("*", "StreetAct", true, false): act.queue_free()  # 人清掉了，街上的戲也不演
	for actor in get_tree().get_nodes_in_group(NpcActor.GROUP): actor.queue_free()
	for prompt: Node in find_children("*", "WorldPrompt", true, false): prompt.queue_free()
	await clear_enemies()
	player.teleport_to(Vector2(_x, _floor)); player.velocity = Vector2.ZERO
	AimInput._last_stick_dir = Vector2.RIGHT
	snap_camera()
	print("REEL at %s" % player.global_position)


func _say(text: String) -> void:
	_note.text = "%s　¥%d　舊零件 %d" % [text, Progression.credits, Progression.parts.scrap]


func _fade(to: float) -> void:
	while _veil.color.a != to:
		_veil.color.a = move_toward(_veil.color.a, to, get_process_delta_time() / 0.2)
		await get_tree().process_frame


func _put(id: String, tiles: float) -> Enemy:
	var e := spawn_enemy("res://data/enemies/%s.tres" % id, _x / 16.0 + tiles, _floor)
	e.facing = -1
	e.data = e.data.duplicate(); e.data.detect_range = 0.0; e.data.attack_range = 0.0; e.data.move_speed = 0.0
	e.health.setup(24, 0.0)
	return e


func _shoot(foe: Enemy) -> void:
	AimInput._last_stick_dir = (foe._center() - player.aim_origin()).normalized()
	Input.action_press(&"shoot")
	for i in 3: await get_tree().physics_frame
	Input.action_release(&"shoot")


## 打開背包，走到零件那一列，按下去，關上。
func _bag(act: StringName, times := 1) -> void:
	_note.text = ""
	Music.set_process(false)
	for e in get_tree().get_nodes_in_group(&"enemies"): e.queue_free()
	await settle(4)
	var bag: InventoryScreen = level._inventory
	level.hud.visible = true
	bag.open()
	bag.select_tab(bag.page_index(LoadoutPage))
	var page: LoadoutPage = bag._pages[bag.page_index(LoadoutPage)]
	page.at_shop = true  # 試拍用：不必走到店裡就能買和升級
	await wait(0.15)
	page.activate()
	await wait(0.6)
	page._pick_slot(PartCatalog.find(DRAGON).slot)
	page.activate()
	for i in page._options.size():
		if page._options[i].part != null and page._options[i].part.id == DRAGON: page._pick_choice(i)
	for i in times:
		await wait(0.55)
		match act:
			&"upgrade": page._upgrade_choice()
			&"refund": page._refund_choice()
			_: page.activate()
	await wait(0.6)
	print("REEL %s credits=%d level=%d" % [act, Progression.credits, Progression.parts.level(DRAGON)])
	bag.close(); level.hud.visible = false
	await wait(0.25)
