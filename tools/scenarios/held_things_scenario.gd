extends ScenarioBase
## 手上拿著東西站在路上的人，一個一個近照（NE-695）：看手指有沒有真的握住、手肘和手腕連得起來。
## 用法：--scenario=held_things [--npc=ch6_su_hat,ch6_old_k_bath] [--zoom=5]

const NPCS := "res://data/npcs"


func run() -> void:
	var only := PackedStringArray()
	var zoom := 5.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--npc="):
			only = arg.trim_prefix("--npc=").split(",", false)
		elif arg.begins_with("--zoom="):
			zoom = float(arg.trim_prefix("--zoom="))
	await open_arena("res://data/lighting/transfer.tres", 6.0)
	player.global_position = Vector2(4 * 16.0, FLOOR_Y)
	var lamp := LightKit.create_point_light(Color(1.0, 0.9, 0.76), 300.0, 1.3, false)
	lamp.global_position = Vector2(12.0 * 16.0, FLOOR_Y - 60.0)
	level.add_child(lamp)
	var camera := Camera2D.new()
	camera.zoom = Vector2.ONE * zoom
	camera.position = Vector2(12.0 * 16.0, FLOOR_Y - 32.0)
	level.add_child(camera)
	camera.make_current()
	for file in DirAccess.get_files_at(NPCS):
		if not file.ends_with(".tres") or not only.is_empty() and not only.has(file.get_basename()):
			continue
		var data := (load(NPCS.path_join(file)) as NpcData).duplicate(true) as NpcData
		if data.hand_rests.is_empty():
			continue
		data.spawn_requires_flag = &""
		data.hand_rests_flag = &""
		data.pose_before_flag = &""   # 拿到東西以後的姿勢
		var npc := NpcActor.new()
		npc.configure(data, Vector2i(12, 0))
		npc.position = Vector2(12.0 * 16.0, FLOOR_Y)
		level.add_child(npc)
		await wait(1.6)
		await RenderingServer.frame_post_draw
		capture("held_%s" % file.get_basename())
		npc.queue_free()
		await settle(3)
	await finish()
