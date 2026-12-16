extends ScenarioBase
## 關卡裡站在某個 NPC 旁邊拍一張（BG-123：天空、亭燈、說話的人看不看得到臉）。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=npc_look --look=<關卡id>:<npc id>[,…]（npc id 留空就站在出生點） [--flags=旗標,…] [--tag=after]
## 主角站在 NPC 左邊 40 像素（--side=right 站右邊），面向他；HUD 關掉，鏡頭貼齊後等光與雨穩定再拍。

const STAND_DISTANCE := 40.0


func run() -> void:
	var tag := "after"
	var looks: PackedStringArray = []
	var flags: PackedStringArray = []
	var side := -1.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tag="):
			tag = arg.trim_prefix("--tag=")
		elif arg == "--side=right":
			side = 1.0
		elif arg.begins_with("--flags="):
			flags = arg.trim_prefix("--flags=").split(",", false)
		elif arg.begins_with("--look="):
			looks = arg.trim_prefix("--look=").split(",", false)
	GameState.start_new_run(GameState.difficulties[1])
	for flag in flags:  # NPC 要在某個劇情點之後才出現時，先把旗標設好
		GameState.set_flag(StringName(flag), true, false)
	Story.auto_skip = true
	for look in looks:
		var parts := look.split(":")
		if parts.size() != 2:
			failures += 1
			push_error("[NpcLook] --look 要寫成 關卡id:npc id，收到「%s」" % look)
			continue
		await _shoot(parts[0], StringName(parts[1]), tag, side)
	print("NPC_LOOK failures=%d" % failures)


func _shoot(level_id: String, npc_id: StringName, tag: String, side: float) -> void:
	level = Level.new()
	level.configure(load("res://data/levels/%s.tres" % level_id) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level._next_story_trigger = level._layout.story_triggers.size()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	var npc: NpcActor = null
	for node in get_tree().get_nodes_in_group(NpcActor.GROUP):
		if node is NpcActor and node.data != null and node.data.id == npc_id:
			npc = node
	if npc == null and npc_id != &"":
		failures += 1
		push_error("[NpcLook] %s 裡找不到 NPC %s" % [level_id, npc_id])
	elif npc != null:
		player.global_position = Vector2(npc.global_position.x + side * STAND_DISTANCE, player.global_position.y)
	player.velocity = Vector2.ZERO
	level._lighting._lightning_gap = 1.0e9
	await wait(TITLE_CARD_TIME)
	while UiLayers.presentation_busy(get_tree()):
		await wait(0.2)
	level.hud.visible = false
	snap_camera()
	# 和關卡內對話一樣：鏡頭對準兩人中間、腳在對話框之上
	var camera := get_viewport().get_camera_2d() as LevelCamera
	if npc != null and camera != null:
		var mid := (npc.global_position.x + player.global_position.x) * 0.5
		camera.acquire_presentation_focus(self, camera.dialogue_point(mid, player.global_position.y))
	await wait(2.5)
	if npc != null and camera != null:
		var screen := get_viewport().get_canvas_transform() * npc.global_position
		print("NPC_LOOK %s %s at screen %s visible=%s" % [level_id, npc_id, screen, npc.is_visible_in_tree()])
	capture("npc-look-%s-%s-%s" % [level_id, npc_id, tag])
	if camera != null:
		camera.release_presentation_focus(self)
	await finish()
