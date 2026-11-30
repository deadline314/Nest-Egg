extends Node
## 開發工具：零件式生物（有四足動作層的）在固定速度下的步態量測（NE-532）。
## 用法：godot --headless --path . res://tools/creature_gait_probe.tscn -- --creature=watchdog [--speeds=30,160,330] [--state=idle]
## 每個速度跑 6 秒，取後 4 秒：每隻腳掌關節在踩地期間每格的水平位移（應 ≤ 1 像素）、腳掌底的位移、IK 搆不到目標的格數、
## 每隻腳第一次落地的時間（看落地順序）。

const STEP := 1.0 / 60.0

var _creature_id := "watchdog"
var _speeds := PackedFloat32Array([30.0, 160.0, 330.0])
var _state := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--creature="):
			_creature_id = arg.trim_prefix("--creature=")
		elif arg.begins_with("--speeds="):
			_speeds = PackedFloat32Array(Array(arg.trim_prefix("--speeds=").split(",", false)).map(func(v: String) -> float: return float(v)))
		elif arg.begins_with("--state="):
			_state = arg.trim_prefix("--state=")
	for speed in _speeds:
		print(probe(self, _creature_id, speed, StringName(_state if not _state.is_empty() else ("run" if speed > 200.0 else "idle"))))
	get_tree().quit()


static func probe(host: Node, creature_id: String, speed: float, state: StringName) -> String:
	var creature := PartCreature.new()
	host.add_child(creature)
	if not creature.setup(creature_id) or creature.motion() == null:
		creature.free()
		return "%s：沒有四足動作層" % creature_id
	var paws := ["front_paw", "far_front_paw", "rear_paw", "far_rear_paw"]
	var prev := {}
	var slide_joint := {}
	var slide_sole := {}
	var lifted := {}
	var first_down := {}
	for frame in 360:
		creature.position.x += speed * STEP
		creature.animate(STEP, state, Vector2(speed, 0), 1)
		for name: String in paws:
			var joint := creature.joint_of(name)
			var at := joint.get_global_transform().origin
			var sole := joint.get_global_transform() * Vector2(0, 6.6)
			var planted := creature.motion().is_planted(name)
			if frame >= 120 and planted and prev.has(name) and bool((prev[name] as Array)[2]):
				slide_joint[name] = maxf(float(slide_joint.get(name, 0.0)), absf(at.x - (prev[name] as Array)[0].x))
				slide_sole[name] = maxf(float(slide_sole.get(name, 0.0)), absf(sole.x - (prev[name] as Array)[1].x))
			if frame >= 120 and planted and lifted.get(name, false) and not first_down.has(name):
				first_down[name] = frame
			lifted[name] = not planted
			prev[name] = [at, sole, planted]
	var out := PackedStringArray()
	for name: String in paws:
		out.append("%s 關節滑 %.2f／腳底滑 %.2f／先落地 %s" % [name, float(slide_joint.get(name, 0.0)), float(slide_sole.get(name, 0.0)), first_down.get(name, "-")])
	var clamps := creature.motion().clamp_frames()
	creature.free()
	return "速度 %.0f（%s）：%s；搆不到 %d 格" % [speed, state, "、".join(out), clamps]
