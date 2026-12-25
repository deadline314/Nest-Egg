extends Node
## 脫掉外套的凜（各種破損、各個小動作）放大拍下來：godot --path . res://tools/scenarios/bare_body_probe.tscn -- --out=<資料夾>
const SIZE := Vector2(640, 360)


func _ready() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	var back := ColorRect.new()
	back.color = Color(0.32, 0.36, 0.42)
	back.size = SIZE
	back.z_index = -50
	add_child(back)
	var her := HdPortrait.new()
	her.size = SIZE
	add_child(her)
	her.frame(Vector2(300, 356), 5.6)
	her.hold_gesture(&"")
	her._input.npc_fidget = false
	for ratio: float in [1.0, 0.8, 0.6, 0.4, 0.1]:
		her.set_health_ratio(ratio)
		await _shot(out, "stand_%02d" % int(ratio * 10), 40)
	her.set_health_ratio(0.6)
	for move: StringName in [&"stretch", &"hair_sweep", &"wrist_turn", &"weapon_check"]:
		her.play_gesture(move)
		for i in 3:
			await _shot(out, "%s_%d" % [move, i], 45)
		await _wait(120)
	her.face(-1)
	await _shot(out, "left", 60)
	her.queue_free()
	await _aims(out)
	get_tree().quit()


## 拿槍瞄各個方向（站著、蹲著），只看上半身。
func _aims(out: String) -> void:
	for gun: String in ["pistol", "shotgun", "rifle"]:
		for crouching: bool in [false, true]:
			var row: Array[HdPortrait] = []
			for i in 6:
				var her := HdPortrait.new()
				her.size = Vector2(212, 179)
				her.position = Vector2((i % 3) * 213, (i / 3) * 180)
				her.clip_contents = true
				add_child(her)
				her.frame(Vector2(80, 200 if crouching else 268), 3.6)
				her._rig.queue_free()  # 立繪用的是路人的動作，拿槍要用玩家的
				her._rig = CharacterRig.new()
				her._rig.use_level_lighting = false
				her._holder.add_child(her._rig)
				her._rig.setup("rin")
				her._rig.set_weapon(gun)
				her._rig.wear_by_health(0.6)
				her._input.two_handed = gun != "pistol"
				her._input.crouching = crouching
				her._input.aim_dir = Vector2.from_angle(deg_to_rad([-60.0, -30.0, 0.0, 30.0, 55.0, 78.0][i]))
				row.append(her)
			await _shot(out, "aim_%s_%d" % [gun, int(crouching)], 60)
			for her in row:
				her.queue_free()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _shot(out: String, shot: String, frames: int) -> void:
	await _wait(frames)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(shot + ".png"))
