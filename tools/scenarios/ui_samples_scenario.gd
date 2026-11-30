extends ScenarioBase
## 介面樣張（NE-511）：第一章街道的實機畫面，保留 HUD，拍四張：
##   sample_combat：戰鬥中的 HUD（受傷後的生命、開槍中的彈帶、換武器後的武器欄、準星與敵人頭上的記號）
##   sample_prompt：站在人物旁邊的互動提示
##   sample_dialogue：和人物交談的對話框
##   sample_pause：暫停選單
## 檔名加上 --tag 的字（修前修後各拍一次）。用法（原生 Forward+）：
## godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=ui_samples [--tag=before]

const LEVEL := "res://data/levels/ch1_street.tres"


func run() -> void:
	var tag := "now"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tag="):
			tag = arg.trim_prefix("--tag=")
	var original := preload("res://tools/scenarios/ui_clutter_scenario.gd").isolate_settings("user://ui-audit-settings.cfg")
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(6, 0.0)
	level._next_story_trigger = level._layout.story_triggers.size()
	await _prompt_and_dialogue(tag)
	await _combat(tag)
	await _pause(tag)
	await finish()
	Settings.use_storage(original)


func _prompt_and_dialogue(tag: String) -> void:
	var npc: NpcActor = null
	for actor in level.npc_sources:
		if actor.data.kind == NpcData.Kind.PERSON and (npc == null or actor.global_position.x < npc.global_position.x):
			npc = actor
	if npc == null:
		failures += 1
		push_error("[UiSamplesScenario] %s 沒有可以交談的人物" % LEVEL)
		return
	player.global_position = npc.global_position + Vector2(-26.0, 0.0)
	player.velocity = Vector2.ZERO
	snap_camera()
	await wait(1.6)
	capture("sample_prompt_%s" % tag)
	Story.auto_skip = false  # 交談是故事場景；拍完這張再恢復自動略過
	npc._talk()
	await wait(2.2)
	capture("sample_dialogue_%s" % tag)
	Story.auto_skip = true
	for i in 12:
		if not DialogueLayer.radio_visible(true) and not Story.is_cinematic_active() and not get_tree().paused:
			break
		Input.action_press(&"ui_cancel")
		await settle(2)
		Input.action_release(&"ui_cancel")
		await wait(0.3)


func _combat(tag: String) -> void:
	var target: Node2D = null
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Node2D
		if enemy != null and enemy.global_position.x > player.global_position.x and (target == null or enemy.global_position.x < target.global_position.x):
			target = enemy
	if target == null:
		failures += 1
		push_error("[UiSamplesScenario] %s 主角右邊沒有敵人" % LEVEL)
		return
	player.health.setup(6, 0.0)
	player.global_position = Vector2(target.global_position.x - 150.0, target.global_position.y)
	player.velocity = Vector2.ZERO
	snap_camera()
	for path in ["res://data/weapons/spread.tres"]:
		player.loadout.equip(load(path))
	player.loadout.select(0)
	await wait(1.2)
	var info := DamageInfo.create(2, Combat.Team.ENEMY, &"ui_samples")
	info.ignore_invulnerability = true
	player.health.take_damage(info)
	player.health.grant_invulnerability(100000.0)
	var screen := get_viewport().get_canvas_transform() * (target.global_position + Vector2(0, -20))
	Input.warp_mouse(screen * (Vector2(get_window().size) / get_viewport().get_visible_rect().size))
	Input.action_press(&"shoot")
	await wait(0.5)
	player.loadout.select(1)
	await wait(0.35)
	capture("sample_combat_%s" % tag)
	Input.action_release(&"shoot")


func _pause(tag: String) -> void:
	await wait(0.5)
	level._pause_menu.open()
	await wait(0.6)
	capture("sample_pause_%s" % tag)
	level._pause_menu.close()
	await settle(4)
