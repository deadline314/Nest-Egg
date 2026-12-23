extends Node
## 開發工具：把每個角色擺成固定的八種姿勢，護甲穿著與掉光各一列，用來找斷手斷腳、台階邊與露出的切口。
## 直接轉骨頭，不經過動畫器，所以改動作不會影響結果，前後可以同一格比較。
## 用法：godot --path . res://tools/rig_part_check.tscn -- --out=/絕對路徑/資料夾 [--chars=trooper,flamer]（省略＝全部人形角色）
## 每個角色一張 <id>.png；背景是單一灰色、不打光，看到的就是零件圖本來的樣子。

const COLUMNS := 8
const CELL := Vector2(360, 460)
const BACKDROP := Color("6e7680")
## 骨頭 → 轉角（弧度）。大腿往前是負、小腿往後彎是正、手臂往前是負。
const POSES: Array[Dictionary] = [
	{"arm_front_upper": -0.35, "arm_front_lower": -0.2, "arm_back_upper": 0.35, "arm_back_lower": -0.2, "leg_front_upper": -0.12, "leg_back_upper": 0.12},
	{"arm_front_upper": 0.6, "arm_front_lower": -0.7, "arm_back_upper": -0.7, "arm_back_lower": -0.7, "leg_front_upper": -0.6, "leg_front_lower": 0.25, "leg_back_upper": 0.5, "leg_back_lower": 0.7},
	{"arm_front_upper": -0.2, "arm_front_lower": -1.57, "arm_back_upper": -1.2, "arm_back_lower": -0.8, "leg_front_upper": -1.3, "leg_front_lower": 1.4, "leg_back_upper": 0.1, "leg_back_lower": 1.6, "foot_back": 0.5},
	{"arm_front_upper": 0.3, "arm_front_lower": -2.1, "arm_back_upper": 0.9, "arm_back_lower": -0.3, "leg_front_upper": -2.0, "leg_front_lower": 2.2, "leg_back_upper": -0.4, "leg_back_lower": 2.2, "chest": 0.3},
	{"arm_front_upper": -2.7, "arm_front_lower": -0.4, "arm_back_upper": -2.2, "arm_back_lower": -0.2, "leg_front_upper": -1.57, "leg_front_lower": 1.57, "leg_back_upper": -1.4, "leg_back_lower": 1.4, "chest": -0.15},
	{"arm_front_upper": 1.3, "arm_front_lower": -0.4, "arm_back_upper": -1.57, "arm_back_lower": 0.0, "leg_front_upper": -1.2, "leg_front_lower": 0.1, "leg_back_upper": 0.8, "leg_back_lower": 0.1, "chest": 0.2},
	{"hip": 1.5, "arm_front_upper": -2.7, "arm_front_lower": -0.4, "arm_back_upper": -1.9, "arm_back_lower": -0.9, "leg_front_upper": 0.05, "leg_front_lower": 1.0, "leg_back_upper": -0.2, "leg_back_lower": 0.25, "foot_front": 1.25, "foot_back": 0.9, "hand_front": 0.6, "head": -0.3},
	{"hip": -1.5, "arm_front_upper": 0.4, "arm_front_lower": -0.5, "arm_back_upper": -2.4, "arm_back_lower": -0.4, "leg_front_upper": -0.9, "leg_front_lower": 1.6, "leg_back_upper": 0.0, "leg_back_lower": 0.1, "foot_front": 0.7, "foot_back": -0.6, "hand_back": -0.7, "head": 0.2},
]


func _ready() -> void:
	var out := ""
	var chars := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--chars="):
			chars = arg.trim_prefix("--chars=").split(",", false)
	if out.is_empty():
		push_error("[rig_part_check] --out=<資料夾> 必填")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	if chars.is_empty():
		chars = DirAccess.get_directories_at("res://art/characters")
	var failed := false
	for id in chars:
		failed = not await _sheet(id, out.path_join(id + ".png")) or failed
	get_tree().quit(1 if failed else 0)


func _sheet(id: String, path: String) -> bool:
	var view := SubViewport.new()
	view.size = Vector2i(CELL.x * COLUMNS, CELL.y * 2)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var backdrop := ColorRect.new()
	backdrop.color = BACKDROP
	backdrop.size = view.size
	backdrop.z_index = -100
	view.add_child(backdrop)
	for row in 2:
		for column in COLUMNS:
			var rig := CharacterRig.new()
			rig.use_level_lighting = false
			view.add_child(rig)
			if not rig.setup(id):
				view.queue_free()
				return false
			rig.set_process(false)
			if not rig.has_bone(&"leg_front_upper"):
				view.queue_free()
				return true  # 四足與機械不是這張表的對象
			rig.set_armor_ratio(1.0 - row, false)
			var bones := {}
			for bone_name in rig.bone_order():
				var rest := rig.rest(bone_name)
				var turn: float = POSES[column].get(str(bone_name), 0.0)
				if bone_name in [&"hand_front", &"hand_back"]:
					turn += HumanoidAnimator.HAND_FOLLOWS_FOREARM  # 手的零件圖是橫著畫的，遊戲裡也是多轉這個角度才順著前臂
				bones[str(bone_name)] = [turn, rest.x, rest.y, 1.0, 1.0]
			rig.apply_pose_snapshot({"facing": 1, "bones": bones})
			var tall := absf(rig.rest(&"hip").y) * 2.05
			var zoom := CELL.y * 0.78 / tall
			rig.scale = Vector2.ONE * zoom
			# 骨盆放在格子中間偏下，躺平的姿勢才不會出格。
			rig.position = CELL * Vector2(column + 0.5, row + 0.52) - rig.rest(&"hip") * zoom
	for i in 3:
		await RenderingServer.frame_post_draw
	var ok := view.get_texture().get_image().save_png(path) == OK
	view.queue_free()
	return ok
