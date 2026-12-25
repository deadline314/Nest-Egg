extends "res://tools/scenarios/loadout_scenario.gd"
## 選單第一層放著不動時她做什麼，以及衣服破損跟著血量走（NE-665、NE-666）。給人看的連續畫面，用 --write-movie 錄：
##   godot --path . --audio-driver Dummy --fixed-fps 30 --resolution 1920x1080 --write-movie <檔案>.avi
##   res://tools/screenshot.tscn -- --out=<資料夾> --scenario=loadout_idle [--part=clothes|moves|cost]
## 沒有 --part 就是放著不動 IDLE 秒；印出每個小動作開始的秒數。

const IDLE := 62.0
const MAX_HEALTH := 6


func run() -> void:
	var original := preload("res://tools/scenarios/ui_clutter_scenario.gd").isolate_settings("user://ui-audit-settings.cfg")
	_add_samples()
	await open_arena("", 12.0)
	player.health.setup(MAX_HEALTH, 0.0)
	Progression.credits = 422
	Progression.parts.scrap = 14
	player.loadout.equip(load("res://data/weapons/spread.tres"))
	player.loadout.select(player.loadout.find_slot(&"spread"))
	_fit_all()
	bag = level._inventory
	if OS.get_cmdline_user_args().has("--part=clothes"):
		await _clothes()
	elif OS.get_cmdline_user_args().has("--part=cost"):
		await _cost()
	elif OS.get_cmdline_user_args().has("--part=moves"):
		await _moves()
	else:
		await _idle()
	Settings.use_storage(original)
	await finish()


func _idle() -> void:
	_open_bag()
	await settle(5)  # 動畫器的生命感在第一次更新時才建立
	var life := ((page._stage.portrait()._rig.animator) as NpcAnimator)._life
	var began := Engine.get_process_frames()
	var last := &""
	var passed := 0.0
	while passed < IDLE:
		await get_tree().process_frame
		passed += get_process_delta_time()
		var now := life.current_gesture()
		if now != last and now != &"":
			print("IDLE %.1f %s frame=%d" % [passed, now, Engine.get_process_frames() - began])
		last = now


## 三種畫質各量一次：關著選單玩、開著選單放著，每格顯示卡花多少毫秒。
func _cost() -> void:
	for tier: int in [LightQuality.Tier.LOW, LightQuality.Tier.MEDIUM, LightQuality.Tier.HIGH]:
		Settings.set_light_quality(tier)
		await wait(1.0)
		var playing := await _gpu_ms()
		_open_bag()
		await wait(1.5)
		var menu := await _gpu_ms()
		page._stage.portrait().play_gesture(&"stretch")
		await wait(0.8)
		print("LOADOUT_COST quality=%d playing=%.2fms menu=%.2fms stretch=%.2fms" % [tier, playing, menu, await _gpu_ms()])
		capture("cost_menu_%d" % tier)
		if tier == LightQuality.Tier.LOW:
			await _breakdown()
		bag.close()
		await wait(0.6)


## 低畫質時，選單裡各拿掉一樣，看少多少。
func _breakdown() -> void:
	var view: SubViewport = page._stage.portrait()._viewport
	view.msaa_2d = Viewport.MSAA_DISABLED
	print("  portrait without msaa %.2fms (size %s)" % [await _gpu_ms(), view.size])
	view.msaa_2d = Viewport.MSAA_4X
	page._stage.visible = false
	print("  without her and the gun %.2fms" % await _gpu_ms())
	page._stage.visible = true
	var shade := get_tree().get_first_node_in_group(SceneBackdrop.GROUP) as CanvasItem
	shade.modulate.a = 0.0
	shade.visible = false
	print("  without the backdrop %.2fms" % await _gpu_ms())
	shade.visible = true
	shade.modulate.a = 1.0
	level.visible = false
	print("  without the level %.2fms" % await _gpu_ms())
	level.visible = true


## 主畫面加上所有正在更新的子視窗，60 格的中位數。
func _gpu_ms() -> float:
	var drawn: Array[RID] = [get_viewport().get_viewport_rid()]
	for node: Node in get_tree().root.find_children("*", "SubViewport", true, false):
		if _is_drawing(node as SubViewport):
			drawn.append((node as SubViewport).get_viewport_rid())
	for rid in drawn:
		RenderingServer.viewport_set_measure_render_time(rid, true)
	await settle(6)
	var taken := PackedFloat32Array()
	for i in 60:
		await get_tree().process_frame
		var total := 0.0
		for rid in drawn:
			total += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		taken.append(total)
	taken.sort()
	return taken[30]


## 停住的畫面回報的是舊時間，不能算進去。
func _is_drawing(view: SubViewport) -> bool:
	match view.render_target_update_mode:
		SubViewport.UPDATE_ALWAYS:
			return true
		SubViewport.UPDATE_WHEN_VISIBLE:
			var shown := view.get_parent() as CanvasItem
			return shown == null or shown.is_visible_in_tree()
	return false


## 四個小動作依序各做一次，調動作時看。
func _moves() -> void:
	_open_bag()
	await wait(1.5)
	for move: StringName in [&"stretch", &"hair_sweep", &"wrist_turn", &"weapon_check"]:
		page._stage.portrait().play_gesture(move)
		await wait(4.6)


## 場上被打一下、打開選單看一次；最後在設定裡關掉再打開。
func _clothes() -> void:
	level.hud.visible = true
	for hits: int in [0, 1, 2, 2]:
		for i in hits:
			var info := DamageInfo.create(1, Combat.Team.ENEMY, &"test")
			info.ignore_invulnerability = true
			player.health.take_damage(info)
			await wait(0.5)
		await wait(0.6)
		await _look()
	for on: bool in [false, true]:
		level.hud.visible = false  # 遊戲裡設定是從暫停打開的，那時 HUD 已經收起來
		var settings := SettingsScreen.new()
		var layer := CanvasLayer.new()
		layer.layer = 100
		add_child(layer)
		layer.add_child(settings)
		settings._tabs.current_tab = 2
		await wait(0.8)
		settings._quest_toggles["torn_clothes"].grab_focus()
		await wait(0.6)
		settings._quest_toggles["torn_clothes"].button_pressed = on
		await wait(0.9)
		layer.queue_free()
		level.hud.visible = true
		await _look()
	player.health.heal(MAX_HEALTH)
	await wait(0.8)
	await _look()


func _look() -> void:
	_open_bag()
	await wait(1.7)
	bag.close()
	await wait(0.4)


func _open_bag() -> void:
	bag.open()
	bag.select_tab(bag.page_index(LoadoutPage))
	page = bag._pages[bag.page_index(LoadoutPage)] as LoadoutPage
