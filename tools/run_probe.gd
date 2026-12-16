extends ScenarioBase
## 主角跑步的逐格量測（NE-535 第二段：重做跑步）：無頭也能跑。
##   godot --headless --path . res://tools/run_probe.tscn --fixed-fps 60 -- --out=<絕對路徑.json> [--facing=-1] [--weapon=<loadout 武器 id>]
## 站 30 格 → 按住往前 120 格（起步、穩定跑）→ 放開 45 格（急停）。每個物理影格記下（相對骨盆、朝右座標）：
## 骨盆位置、胸與骨盆的傾角、頭、胸、槍口的位置、兩腳的位置、角色速度；腿長 L 用動畫器的 _leg_length。
## 摘要用 tools/run_probe.py。

const IDLE := 30
const RUN := 120
const STOP := 45

var _out := ""
var _facing := 1


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=").replace("\\", "/")
		elif argument.begins_with("--facing="):
			_facing = -1 if argument.trim_prefix("--facing=") == "-1" else 1
	_run.call_deferred()


func _run() -> void:
	Story.auto_skip = true
	var data := NewEnemiesSuite.arena_data()
	data.chapter = &"ch1_kasa"
	await open_arena("", 6.0 if _facing > 0 else 40.0, data)
	Engine.max_physics_steps_per_frame = 1
	player.facing = _facing
	player.aim_dir = Vector2(_facing, 0)
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = Vector2(_facing, 0)
	await settle(40)
	var rig: CharacterRig = player._visual.rig
	var frames: Array = []
	var action := &"move_right" if _facing > 0 else &"move_left"
	for i in IDLE + RUN + STOP:
		if i == IDLE:
			Input.action_press(action)
		elif i == IDLE + RUN:
			Input.action_release(action)
		await get_tree().physics_frame
		await get_tree().process_frame
		frames.append(_sample(rig, i))
	Input.action_release(action)
	var out := {"leg_length": float(rig.animator._leg_length), "idle": IDLE, "run": RUN, "stop": STOP, "frames": frames}
	if not _out.is_empty():
		var file := FileAccess.open(_out, FileAccess.WRITE)
		file.store_string(JSON.stringify(out))
		file.close()
	print("RUN_PROBE_DONE frames=%d L=%.2f" % [frames.size(), out["leg_length"]])
	await finish()
	await AudioRelease.settle(get_tree())
	get_tree().quit(0)


func _sample(rig: CharacterRig, i: int) -> Dictionary:
	var hip := rig.bone(&"hip").global_position
	var rel := func(p: Vector2) -> Array: return [snappedf((p.x - hip.x) * _facing, 0.01), snappedf(p.y - hip.y, 0.01)]
	var flip := func(angle: float) -> float: return snappedf(rad_to_deg(angle if _facing > 0 else PI - angle), 0.01)
	var chest_axis := rig.bone(&"neck").global_position - rig.bone(&"chest").global_position
	return {
		"i": i,
		"x": snappedf(player.global_position.x * _facing, 0.01),
		"vx": snappedf(player.velocity.x * _facing, 0.01),
		"ground": snappedf(player.global_position.y, 0.01),
		"hip": [snappedf(hip.x * _facing, 0.01), snappedf(hip.y, 0.01)],
		# 胸往前傾的角度（度，0＝直立，正＝往面向前傾）：頸相對胸的方向
		"lean": snappedf(rad_to_deg(atan2(chest_axis.x * _facing, -chest_axis.y)), 0.01),
		"hip_rot": flip.call(rig.bone(&"hip").global_rotation),
		"head": rel.call(rig.bone(&"head").global_position),
		"chest": rel.call(rig.bone(&"chest").global_position),
		"muzzle": rel.call(rig.muzzle_global()),
		"foot_f": rel.call(rig.bone(&"foot_front").global_position),
		"foot_b": rel.call(rig.bone(&"foot_back").global_position),
		"foot_f_abs": [snappedf(rig.bone(&"foot_front").global_position.x * _facing, 0.01), snappedf(rig.bone(&"foot_front").global_position.y, 0.01)],
		"foot_b_abs": [snappedf(rig.bone(&"foot_back").global_position.x * _facing, 0.01), snappedf(rig.bone(&"foot_back").global_position.y, 0.01)],
		"thigh_f": rel.call(rig.bone(&"leg_front_upper").global_position),
		"thigh_b": rel.call(rig.bone(&"leg_back_upper").global_position),
		"knee_f": rel.call(rig.bone(&"leg_front_lower").global_position),
		"knee_b": rel.call(rig.bone(&"leg_back_lower").global_position),
	}
