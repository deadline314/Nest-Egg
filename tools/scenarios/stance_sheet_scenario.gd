class_name StanceSheetScenario
extends ScenarioBase
## 站姿近照（NE-627）：每種有腳的敵人站在真的關卡地上，每個姿勢拍一張，看得到腳、地面與影子。
## 用法：godot res://tools/screenshot.tscn -- --out=<資料夾> --scenario=stance_sheet [--enemies=grunt,sniper] [--poses=calm,aim] [--zoom=5]
## --clip：改錄走路接站姿：巡邏走一段、停下來呼吸、轉身、走回去、再停；鏡頭跟著人。配 --write-movie <檔案.avi>，
## 每種敵人 CLIP_FRAMES 格，同時印每一格的骨盆高度、兩腳鞋底離地與在地面上的位置（STANCE_TRACE），查得到頓一下與腳滑。
## --clip --fight：不走位，主角（看不見、打不死）站在旁邊讓他真的出招，看手上的武器。
## 檔名 <敵人>_<姿勢>.png；拼成新舊總覽用 tools/scenarios/stance_sheet.py。

const LEVEL := "res://tools/dev_jump/heavy_shot_level.tres"
const FLOOR := 352.0
const HOME := 330.0
const MARGIN := Vector2(30.0, 12.0)  # 身體外面留多少（世界像素）
## 錄影的段落：[第幾個物理影格開始, 走不走, 要不要先轉身]。
const BEATS := [[0, true, false], [80, false, false], [230, false, true], [290, true, false], [370, false, false]]
const CLIP_FRAMES := 450
const CLIP_SPAN := 90.0  # 畫面高多少世界像素
const BELOW := 9.0  # 腳下多拍多少地面


func run() -> void:
	var only := _list("--enemies=", "")
	var poses := _list("--poses=", "calm,aim")
	var zoom := float(_list("--zoom=", "5")[0])
	get_window().content_scale_size = get_window().size
	Enemy.activation_culling_enabled = false
	Settings.set_skip_cutscenes(true)
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	while not level.is_initialized():
		await get_tree().process_frame
	player = level.player
	player.visible = false
	player.teleport_to(Vector2(120.0, FLOOR))
	level.hud.visible = false
	var camera := Camera2D.new()
	camera.zoom = Vector2.ONE * zoom
	add_child(camera)
	camera.make_current()
	for data in StanceAudit.enemies():
		if not only.is_empty() and not only.has(data.id):
			continue
		await clear_enemies()
		if OS.get_cmdline_user_args().has("--clip"):
			await _film(data, camera)
			continue
		var enemy := spawn_enemy(data.resource_path, HOME / 16.0, FLOOR)
		enemy.facing = 1
		for i in 12:
			await get_tree().physics_frame
		if enemy.rig == null:
			continue
		enemy.set_physics_process(false)
		enemy.set_process(false)
		var tall := enemy.rig.animator.bone_pos(&"head").y * -1.0 + 16.0
		var box := Vector2(maxf(tall * 0.9, 58.0), tall + MARGIN.y + BELOW)
		camera.global_position = enemy.global_position + Vector2(4.0, BELOW - box.y * 0.5)
		for pose in poses:
			StanceAudit.stand(enemy.rig, data, pose)
			enemy.facing = 1  # 等待時他可能轉去看玩家了
			enemy.redraw_look()  # 自己畫的武器跟著新姿勢與面向
			for i in 24:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			var size := Vector2i(box * zoom * float(image.get_height()) / get_viewport().get_visible_rect().size.y).min(image.get_size())
			image = image.get_region(Rect2i((image.get_size() - size) / 2, size))
			preload("res://tools/viewport_capture.gd").encode(image, get_viewport().use_hdr_2d).save_png(out_dir.path_join("%s_%s.png" % [data.id, pose]))
		print("STANCE_SHOT %s" % data.id)
	await finish()


func _film(data: EnemyData, camera: Camera2D) -> void:
	var enemy := spawn_enemy(data.resource_path, HOME / 16.0, FLOOR)
	var speed := data.move_speed
	var fight := OS.get_cmdline_user_args().has("--fight")
	enemy.data = data.duplicate()
	if fight:
		player.teleport_to(Vector2(HOME - 70.0, FLOOR))
		player.health.setup(9999, 0.0)
	else:
		enemy.data.detect_range = 0.0
		enemy.data.attack_range = 0.0
	enemy.facing = -1
	camera.zoom = Vector2.ONE * get_viewport().get_visible_rect().size.y / maxf(CLIP_SPAN, data.body_size.y * 1.5)
	var began := Engine.get_physics_frames()
	var due := [] if fight else BEATS.duplicate()
	var frame := 0  # 用物理影格算，錄 30 格的影片時快慢才一樣
	while frame < CLIP_FRAMES:
		frame = Engine.get_physics_frames() - began
		while not due.is_empty() and due[0][0] <= frame:
			var beat: Array = due.pop_front()
			enemy.data.move_speed = speed if beat[1] else 0.01  # 0 會被當成固定在地上
			if beat[2]:
				enemy.facing = -enemy.facing
		camera.global_position = Vector2(enemy.global_position.x, FLOOR - maxf(CLIP_SPAN, data.body_size.y * 1.5) * 0.5 + BELOW * 1.5)
		await get_tree().physics_frame
		await get_tree().process_frame
		var feet: Array[String] = []
		for foot in StanceAudit.FEET:
			var low := Vector2(0.0, -INF)
			for point in StanceAudit.sole_points(enemy.rig, foot):
				var at := enemy.rig.to_global(point / enemy.rig.body_scale())
				low = at if at.y > low.y else low
			feet.append("%.2f %.2f" % [low.x, low.y - FLOOR])
		print("STANCE_TRACE %s %d %.2f %d %.2f %s" % [data.id, frame, enemy.global_position.x, enemy.facing, enemy.rig.animator.bone_pos(&"hip").y, " ".join(feet)])


func _list(flag: String, fallback: String) -> PackedStringArray:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(flag):
			return arg.trim_prefix(flag).split(",", false)
	return fallback.split(",", false)
