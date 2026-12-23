class_name ReachLimitsSuite
extends TestSuite
# changed-test-inputs: data/story/*.json data/cutscene/stages/*.json art/rigs/*.json art/motion/*.json game/cutscene/*.gd game/rig/npc_animator.gd game/rig/humanoid_animator.gd
## 過場的伸手（NE-585）：把每一場照劇本播一遍，手腕彎曲、手肘夾角、站著往後仰都要在 art/rigs/body_model.json 的 arms 上限內，而且真的碰到指定的點。
## 用獨立程序跑 tools/scene_motion/reach_survey.tscn（固定 60 格，不受電腦快慢影響，約一分鐘）。
## 沒過會印出場次、步驟、角色、手、姿勢與角度；把站位或道具拉開一點，或換握法。

const SURVEY := "res://tools/scene_motion/reach_survey.tscn"


func run() -> void:
	_test_arm_limits()
	var all := _survey([])
	check(all["reaches"] > 300, "survey plays every cutscene that reaches (%d reaches)" % all["reaches"])
	for line: String in all["over"]:
		check(false, line)
	# 故意把上限改到做不到，同一支檢查要抓得出來
	var strict := _survey(["--scenes=ch4_t_homecoming", "--wrist=5"])
	check(strict["reaches"] > 0 and not (strict["over"] as Array).is_empty(), "a wrist limit nobody can keep is reported")


func _survey(extra: Array) -> Dictionary:
	var output: Array = []
	var args := PackedStringArray(["--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"), SURVEY, "--", "--top=0"])
	args.append_array(PackedStringArray(extra))
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var found := {"reaches": 0, "over": []}
	var done := false
	for line: String in "\n".join(PackedStringArray(output)).split("\n"):
		if line.begins_with("REACH_OVER"):
			(found["over"] as Array).append(line.strip_edges())
		elif line.begins_with("REACH_SURVEY_DONE"):
			done = true
			found["reaches"] = int(line.get_slice("reaches=", 1).get_slice(" ", 0))
		elif line.begins_with("SCRIPT ERROR") or line.begins_with("ERROR: [Cutscene"):  # 劇本寫錯的伸手會被跳過，不能當成沒超過
			check(false, line.strip_edges())
	check(code == 0 and done, "reach survey finishes (exit %d)" % code)
	return found


## 手的目標掃過身體前後與頭附近：擺出來的手臂，手肘不高過下巴、前臂不橫過臉；夠得到又合理的地方照樣碰得到。
func _test_arm_limits() -> void:
	var rig := CharacterRig.new()
	rig.setup("rin", "npc")
	runner.add_child(rig)
	var input := RigInput.new()
	input.on_floor = true
	input.facing = 1
	for i in 30:
		rig.animate(1.0 / 60.0, input)
	var space: Node2D = rig._skeleton
	var worst_elbow := -INF
	var worst_face := 0.0
	var reached := 0
	var low := 0
	for x in range(-14, 24, 2):
		for y in range(-22, 26, 2):
			rig.animate(0.0, input)
			var shoulder := space.to_local(rig.bone(&"arm_front_upper").global_position)
			var at := shoulder + Vector2(x, y)
			var touched := rig.place_hand(&"front", space.to_global(at), 0.0)
			var elbow := space.to_local(rig.bone(&"arm_front_lower").global_position)
			var wrist := space.to_local(rig.bone(&"hand_front").global_position)
			var chin := space.to_local(rig.bone(&"head").global_position)
			worst_elbow = maxf(worst_elbow, ArmLimits.elbow_over(elbow, chin, Vector2.UP))
			worst_face = maxf(worst_face, ArmLimits.face_overlap(elbow, wrist, chin, space.get_global_transform().affine_inverse().basis_xform(rig.bone(&"head").global_transform.x).angle()))
			if y >= 4 and x >= 6 and Vector2(x, y).length() < 16.0:
				rig.animate(0.0, input)
				if rig.place_hand(&"front", space.to_global(at), 0.0, 1.0, null, 0.0, true):  # 沒有限制時夠得到
					low += 1
					reached += 1 if touched else 0
	check(worst_elbow < 0.6, "no target lifts the elbow over the chin (%.2f px)" % worst_elbow)
	check(worst_face < 0.6, "no target lays the forearm across the face (%.2f px)" % worst_face)
	check(low > 8 and reached == low, "targets in front of the chest are still reached (%d of %d)" % [reached, low])
	rig.queue_free()
