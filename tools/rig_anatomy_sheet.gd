extends Node2D
## 開發工具：骨架解剖對照圖（NE-585）。每個角色一列、每個姿勢一格，左邊是正常畫面，右邊疊上骨架線、關節點、
## 全身重心（BodyMass）的垂線與兩腳的支撐範圍；同時印出重心偏離支撐範圍多少與各關節角度。
## 用法：godot --path . --resolution 1920x1080 res://tools/rig_anatomy_sheet.tscn -- --out=<絕對路徑.png> --chars=rin,old_k
##   --poses=stand,talk,sit,crouch,walk,stoop,low_kneel,kneel_both,half_squat,carried,lean（預設前七個）
##   --zoom=3.4（過場倍率）、--time=秒（各姿勢模擬多久再拍，預設 3）、--facing=-1、--plain（只要正常畫面）、--bright
##   同一個姿勢可以指定時間：--poses=walk@2.0,walk@2.1

const DT := 1.0 / 60.0
const POSES: PackedStringArray = ["stand", "talk", "sit", "crouch", "walk", "stoop", "low_kneel"]

var _out := ""
var _chars: PackedStringArray = ["rin", "old_k"]
var _poses := POSES
var _zoom := 3.4
var _time := 3.0
var _facing := 1
var _plain := false
var _bright := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--out": _out = value
			"--chars": _chars = value.split(",", false)
			"--poses": _poses = value.split(",", false)
			"--zoom": _zoom = float(value)
			"--time": _time = float(value)
			"--facing": _facing = -1 if int(value) < 0 else 1
			"--plain": _plain = true
			"--bright": _bright = true
	RenderingServer.set_default_clear_color(Color("c9ccd2") if _bright else Color("2b313b"))
	var copies := 1 if _plain else 2
	var cell := 640.0 / float(_poses.size() * copies)
	var row_h := 360.0 / float(_chars.size())
	for row in _chars.size():
		var floor_y := row_h * float(row + 1) - 10.0
		_line(self, [Vector2(0, floor_y), Vector2(640, floor_y)], Color("5a6678"), 0.5)
		for i in _poses.size():
			for copy in copies:
				_cell(_chars[row], _poses[i], Vector2(cell * (float(i * copies + copy) + 0.5), floor_y), copy == 1)
	for spot: Vector2 in [Vector2(160, 40), Vector2(480, 40), Vector2(320, 220)]:
		var light := LightKit.create_point_light(Color("f0f4ff"), 900.0, 0.7)
		light.position = spot
		add_child(light)
	if not _out.is_empty():
		for i in 3:
			await get_tree().process_frame
		preload("res://tools/viewport_capture.gd").image(get_viewport()).save_png(_out)
		print("saved ", _out)
	get_tree().quit()


func _cell(skin: String, spec: String, at: Vector2, overlay: bool) -> void:
	var pose := spec.get_slice("@", 0)
	var until := float(spec.get_slice("@", 1)) if "@" in spec else _time
	var holder := Node2D.new()
	holder.position = at
	holder.scale = Vector2.ONE * _zoom
	add_child(holder)
	var rig := CharacterRig.new()
	holder.add_child(rig)
	if not rig.setup(skin, "npc"):
		push_error("[rig_anatomy_sheet] 角色不存在：%s" % skin)
		return
	rig.set_weapon("")
	var input := RigInput.new()
	input.two_handed = false
	input.facing = _facing
	input.aim_dir = Vector2(float(_facing), 0.0)
	match pose:
		"stand": pass
		"talk": input.talking = true
		"walk":
			input.velocity = Vector2(34.0 * float(_facing), 0.0)
			input.stage_grounded = true
		"kneel": input.crouching = true
		_: input.npc_pose = StringName(pose)
	var t := 0.0
	while t < until:
		rig.animate(DT, input)
		t += DT
	if not overlay:
		return
	var points: Dictionary[StringName, Vector2] = {}
	for bone_name in rig.bone_order():
		points[bone_name] = holder.to_local(rig.bone(bone_name).global_position)
	for bone_name in rig.bone_order():
		var parent := rig.parent_of(bone_name)
		if parent == &"" or String(bone_name).begins_with("hair") or String(bone_name).begins_with("coat"):
			continue
		_line(holder, [points[parent], points[bone_name]], Color("ff5a4a") if "back" in String(bone_name) else Color("38ff9c"), 0.35)
		var dot := Polygon2D.new()
		var circle := PackedVector2Array()
		for k in 10:
			circle.append(points[bone_name] + Vector2.from_angle(TAU * k / 10.0) * 0.55)
		dot.polygon = circle
		dot.color = Color.YELLOW
		dot.light_mask = 0
		dot.z_index = 60
		holder.add_child(dot)
	var com := BodyMass.center(points)
	var support := BodyMass.support(points)
	_line(holder, [com, Vector2(com.x, 0.0)], Color("4ab8ff"), 0.45)
	_line(holder, [Vector2(support.x, 0.8), Vector2(support.y, 0.8)], Color("ffd23c"), 0.8)
	var angles := PackedStringArray()
	for bone_name: StringName in [&"hip", &"chest", &"neck", &"head", &"arm_front_upper", &"arm_front_lower", &"arm_back_upper", &"arm_back_lower", &"leg_front_upper", &"leg_front_lower", &"leg_back_upper", &"leg_back_lower"]:
		angles.append("%.2f" % rig.bone(bone_name).rotation)
	print("ANATOMY %s %s com=%.1f support=[%.1f,%.1f] outside=%.1f hip=%s ankle_f=%s ankle_b=%s hip/chest/neck/head/armF/armB/legF/legB=[%s]" % [skin, spec, com.x, support.x, support.y,
		maxf(maxf(support.x - com.x, com.x - support.y), 0.0), points[&"hip"].snappedf(0.1), points[&"foot_front"].snappedf(0.1), points[&"foot_back"].snappedf(0.1), " ".join(angles)])


func _line(parent: Node, points: Array, color: Color, width: float) -> void:
	var line := Line2D.new()
	line.points = PackedVector2Array(points)
	line.width = width
	line.default_color = color
	line.light_mask = 0
	line.z_index = 59
	parent.add_child(line)
