extends Node2D
## 近戰招式的關鍵姿勢圖（NE-653）：先只擺姿勢，看剪影認不認得出是哪一招，才補中間格。
## 不用顯示卡：這裡把每個姿勢的零件位置寫成一份 json，python tools/melee_key_poses.py 畫成彩色與剪影兩張圖。
##   <godot> --headless --path . res://tools/melee_key_poses.tscn -- --poses=<json> --out=<零件 json> [--watch=<秒>]
##   --watch：姿勢檔一改就重做一次，閒置這麼多秒才結束（調數字時不用每次重開）
##   python tools/melee_key_poses.py <零件 json> <圖檔開頭>
## 姿勢檔：{"weapon": "maul", "rows": [[姿勢, …], …]}；一列一招、一格一個姿勢，欄位和遊戲的動作資料相同：
##   hip [前後, 上下]、yaw [骨盆, 胸口]、bones {骨頭: 角度}、feet [前腳 x, 前腳抬, 後腳 x, 後腳抬]（骨架像素，從待機站位算）、
##   path [握把方向, 距離, 武器傾角]、spin [骨盆, 胸口, 頭]（RigTurn.present_spin）、lag 武器比胸口多轉多少、x 這一格往前站多少、
##   slide 前手從握把往桿頭滑多少、second 後手握在離前手多遠（正往桿頭、負往桿尾）。

const DT := 1.0 / 60.0
const SETTLE := 45
const ACTION := &"rin.melee_key_pose"

var _atlas := preload("res://tools/motion_atlas.gd").new()


func _ready() -> void:
	var args := {}
	for arg in OS.get_cmdline_user_args():
		args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	var idle := 0.0
	var done := _export(args["--poses"], args["--out"])
	while args.has("--watch") and idle < float(args["--watch"]):
		await get_tree().create_timer(0.3).timeout
		idle += 0.3
		if FileAccess.get_modified_time(args["--poses"]) != done:
			done = _export(args["--poses"], args["--out"])
			idle = 0.0
	_atlas.free()
	get_tree().quit()


## 回傳這份姿勢檔的修改時間。
func _export(poses: String, out: String) -> int:
	var time := FileAccess.get_modified_time(poses)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(poses))
	if not data is Dictionary:
		push_error("[MeleeKeyPoses] 讀不懂 %s" % poses)
		return time
	var weapon := load("res://data/weapons/melee/melee_%s.tres" % data["weapon"]) as WeaponData
	var rows: Array = []
	for row: Array in data["rows"]:
		rows.append(row.map(_pose.bind(weapon)))
	var file := FileAccess.open(out + ".tmp", FileAccess.WRITE)
	file.store_string(JSON.stringify(rows))
	file.close()
	DirAccess.rename_absolute(out + ".tmp", out)
	print("saved ", out)
	return time


func _pose(pose: Dictionary, weapon: WeaponData) -> Dictionary:
	var rig := CharacterRig.new()
	add_child(rig)
	rig.setup("rin")
	rig.set_weapon("")
	rig.enable_turn()
	var hip: Array = pose.get("hip", [0, 0])
	var yaw: Array = pose.get("yaw", [0, 0])
	var key := {"t": 0.0, "hip_x": hip[0], "hip_y": hip[1], "yaw_hip": yaw[0], "yaw_chest": yaw[1], "bones": pose["bones"]}
	var name := StringName("%s_%d" % [ACTION, get_child_count()])
	(RigLibrary.load_json(HumanoidAnimator.ACTIONS_PATH)["actions"] as Dictionary)[String(name)] = {"skip_ik": true, "blend": 60, "sharpness": 60, "keys": [key]}
	var path: Array = pose["path"]
	var feet: Array = pose.get("feet", [0, 0, 0, 0])
	var input := RigInput.new()
	input.two_handed = false
	input.action = name
	input.melee_grip = true
	input.melee_stance = true
	input.melee_flow = true
	input.melee_clip_weight = 1.0
	input.melee_path_w = 1.0
	input.melee_path_angle = path[0]
	input.melee_path_reach = path[1]
	input.melee_path_weapon = float(path[0]) + float(path[2])
	input.melee_feet = Vector4(feet[0], feet[1], feet[2], feet[3])
	var art := MeleeArt.art(weapon)
	var size: Vector2 = art["size"]
	var grip: Vector2 = art["grip"] + Vector2(float(pose.get("slide", 0.0)), 0.0)
	var second := false
	for i in SETTLE:
		rig.turn.before_pose(1)
		rig.animate(DT, input)
		second = _hold_second(rig, input.melee_path_weapon, float(pose.get("second", 11.5)))
	var spin: Array = pose.get("spin", [0, 0, 0])
	rig.turn.present_spin(input, Vector3(spin[0], spin[1], spin[2]))
	rig.refresh_limbs(true)
	var width := cos(float(spin[1]) + float(pose.get("lag", 0.0)))
	var hand := rig.bone(&"hand_front").to_global(rig.hand_grip_offset(&"hand_front"))
	var along := Vector2(cos(input.melee_path_weapon) * width, sin(input.melee_path_weapon))
	var sprite := Sprite2D.new()
	sprite.name = "weapon"
	sprite.texture = art["lit_texture"]
	sprite.centered = false
	var scale := size / sprite.texture.get_size()
	sprite.offset = -grip / scale
	var side := 1.0 if along.x >= 0.0 else -1.0
	sprite.transform = Transform2D(along * scale.x, Vector2(-along.y, along.x).normalized() * scale.y * side, hand)
	sprite.z_index = int(pose.get("z", 8))
	rig.get_parent().add_child(sprite)
	print("KEY %s hand=%s head=%s hip=%s second=%s" % [pose.get("name", ""), hand.snappedf(0.1), (hand + along * (size.x - grip.x)).snappedf(0.1), rig.bone(&"hip").global_position.snappedf(0.1), second])
	var parts := _parts(rig)
	parts.append(_part(sprite, parts.size()))
	rig.queue_free()
	sprite.queue_free()
	return {"name": pose.get("name", ""), "x": pose.get("x", 0.0), "parts": parts}


func _parts(rig: CharacterRig) -> Array:
	var parts: Array = []
	for node in rig.find_children("*", "Node2D", true, false):
		var item := node as Node2D
		if (item is Sprite2D or item is Polygon2D) and item.is_visible_in_tree() and not str(item.name).to_lower().contains("glow"):
			var record := _part(item, parts.size())
			if not record.is_empty():
				parts.append(record)
	return parts


## 一個零件的貼圖與位置（格式同 motion_atlas，motion_atlas.py 的 raster_part 直接能畫）。
func _part(item: Node2D, order: int) -> Dictionary:
	var texture: Texture2D = item.get("texture")
	var path := _atlas._texture_path(texture) if texture != null else ""
	if path.is_empty():
		return {}
	var size := texture.get_size()
	var tint := item.modulate * item.self_modulate
	var record := {"n": str(item.name), "z": [_atlas._abs_z(item), order], "t": path, "ts": [size.x, size.y], "tint": [tint.r, tint.g, tint.b]}
	if item is Sprite2D:
		var m := item.global_transform * Transform2D(0.0, (item as Sprite2D).offset - (size * 0.5 if (item as Sprite2D).centered else Vector2.ZERO))
		var region := (item as Sprite2D).region_rect if (item as Sprite2D).region_enabled else Rect2(Vector2.ZERO, size)
		record.merge({"m": [m.x.x, m.x.y, m.y.x, m.y.y, m.origin.x, m.origin.y], "r": [region.position.x, region.position.y, region.size.x, region.size.y], "fl": [false, false]})
		return record
	var polygon := item as Polygon2D
	if polygon.uv.size() != polygon.polygon.size():
		return {}
	var world := PackedFloat32Array()
	for v in RigPartMesh.drawn_points(polygon):
		var w := polygon.global_transform * (v + polygon.offset)
		world.append_array([w.x, w.y])
	var uv := PackedFloat32Array()
	for v in polygon.uv:
		uv.append_array([v.x, v.y])
	record.merge({"v": world, "uv": uv, "tri": _atlas._triangles(polygon)})
	return record


## 後手沿著柄找搆得到的地方握，回傳有沒有握到。
func _hold_second(rig: CharacterRig, angle: float, wanted: float) -> bool:
	var front := rig.bone(&"hand_front").to_global(rig.hand_grip_offset(&"hand_front"))
	for i in 15:
		var s := move_toward(wanted, 0.0, i * 0.5)
		if absf(s) >= 4.0 and rig.place_second_hand(front + Vector2.from_angle(angle) * s, angle):
			return true
	return false
