extends ScenarioBase
## 介面樣張（NE-511）：第一章街道的實機畫面，保留 HUD，拍四張：
##   sample_combat：戰鬥中的 HUD（受傷後的生命、開槍中的彈帶、換武器後的武器欄、準星與敵人頭上的記號）
##   sample_prompt：站在人物旁邊的互動提示
##   sample_dialogue：和人物交談的對話框
##   sample_choice：對話選項（樣張用的暫定文字，不進遊戲）
##   sample_inventory：背包（武器頁）
##   sample_pause：暫停選單；sample_pause_enter_0..3：打開暫停選單的進場連拍（放慢 10 倍）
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
	await _choice(tag)
	await _combat(tag)
	await _pause(tag)
	await _inventory(tag)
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
		await _tap(&"ui_cancel")
		await wait(0.3)


func _choice(tag: String) -> void:
	var movie := CutscenePlayer.new()
	add_child(movie)
	Story.auto_skip = false  # 選項前先有一句台詞（真實過場的樣子）；拍完再恢復
	movie.play(&"ui_sample_choice", {"overlay": true, "steps": [{"do": "say", "speaker": "rin", "text": "回音派週日傍晚在港口廣場講，要不要拿一張傳單？"}, {"do": "choice", "text": "傳單要不要收下？", "default": "take", "options": [
		{"id": "take", "text": "收下傳單，順便問他廣場怎麼走。"},
		{"id": "ask", "text": "問他回音派是什麼人。"},
		{"id": "leave", "text": "搖頭走開。"},
	]}]})
	for i in 240:
		if movie.choice_active():
			break
		if i % 20 == 10:
			await _tap(&"ui_accept")
		await settle(1)
	Story.auto_skip = true
	await wait(0.6)
	capture("sample_choice_%s" % tag)
	movie.cancel()
	await settle(4)
	if is_instance_valid(movie):
		movie.queue_free()
	await settle(2)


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
	# 開場的「開啟操作說明」卡只在一開始出現 5 秒：先在安全處待一會兒，拍的是平常的戰鬥畫面。
	await wait(5.5)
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
	# 進場連拍：放慢 10 倍，打開後依序拍四格（存圖會卡住主執行緒，所以用實際時間等）。
	Engine.time_scale = 0.1
	level._pause_menu.open()
	var marks := [0.02, 0.07, 0.12, 0.25]
	var elapsed := 0.0
	for i in 4:
		await get_tree().create_timer(marks[i] - elapsed, true, false, false).timeout
		elapsed = marks[i]
		capture("sample_pause_enter_%d_%s" % [i, tag])
	Engine.time_scale = 1.0
	level._pause_menu.close()
	await settle(4)


func _inventory(tag: String) -> void:
	var inventory: InventoryScreen = level._inventory
	inventory.open()
	await wait(1.0)
	capture("sample_inventory_%s" % tag)
	inventory.close()
	await settle(4)


## 送出真的輸入事件（Input.action_press 只改按住狀態，_unhandled_input 收不到）。
func _tap(action: StringName) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		await settle(1)
