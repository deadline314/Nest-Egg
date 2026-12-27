class_name ReachLimitsSuite
extends TestSuite
# changed-test-inputs: data/npcs/*.tres data/enemies/*.tres data/street_acts/*.json game/props/collector_round.gd game/rig/stance_audit.gd tests/helpers/elbow_checks.gd tools/scene_motion/*.gd data/story/*.json data/cutscene/stages/*.json art/rigs/*.json art/motion/*.json game/cutscene/*.gd game/rig/npc_animator.gd game/rig/humanoid_animator.gd
## 過場的伸手（NE-585）：把每一場照劇本播一遍，手腕彎曲、手肘夾角、站著往後仰都要在 art/rigs/body_model.json 的 arms 上限內，而且真的碰到指定的點。
## 用獨立程序跑 tools/scene_motion/reach_survey.tscn（固定 60 格，不受電腦快慢影響，約一分鐘）。
## 沒過會印出場次、步驟、角色、手、姿勢與角度；把站位或道具拉開一點，或換握法。

const SURVEY := "res://tools/scene_motion/reach_survey.tscn"
const ELBOWS := "res://tools/scene_motion/elbow_survey.tscn"


func run() -> void:
	_test_arm_limits()
	_test_elbow_behind()
	_test_armhole_cloth()
	_test_loose_hand()
	var people := _survey([], ELBOWS)   # 場景人物與敵人站、走、拿東西時手肘不從背後露出來（NE-695）
	check(people["reaches"] > 500, "every person and enemy stands, walks and holds something (%d cases)" % people["reaches"])
	for line: String in people["over"]:
		check(false, line)
	var all := _survey([])
	check(all["reaches"] > 300, "survey plays every cutscene that reaches (%d reaches)" % all["reaches"])
	for line: String in all["over"]:
		check(false, line)
	# 故意把上限改到做不到，同一支檢查要抓得出來
	var strict := _survey(["--scenes=ch4_t_homecoming", "--wrist=5"])
	check(strict["reaches"] > 0 and not (strict["over"] as Array).is_empty(), "a wrist limit nobody can keep is reported")


func _survey(extra: Array, tool := SURVEY) -> Dictionary:
	var output: Array = []
	var args := PackedStringArray(["--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"), tool, "--", "--top=0"])
	args.append_array(PackedStringArray(extra))
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var found := {"reaches": 0, "over": []}
	var done := false
	for line: String in "\n".join(PackedStringArray(output)).split("\n"):
		if line.begins_with("REACH_OVER") or line.begins_with("ELBOW_OUT"):
			(found["over"] as Array).append(line.strip_edges())
		elif line.begins_with("REACH_SURVEY_DONE") or line.begins_with("ELBOW_SURVEY_DONE"):
			done = true
			found["reaches"] = int(line.get_slice("reaches=" if "reaches=" in line else "cases=", 1).get_slice(" ", 0))
		elif line.begins_with("SCRIPT ERROR") or line.begins_with("ERROR: [Cutscene"):  # 劇本寫錯的伸手會被跳過，不能當成沒超過
			check(false, line.strip_edges())
	check(code == 0 and done, "reach survey finishes (exit %d)" % code)
	return found


## 蹲著排隊的護士手放在膝前：遠側的肩膀放回原位、手不動，同一支檢查要說手肘露在背後。
func _test_elbow_behind() -> void:
	var stage := Node2D.new()
	runner.add_child(stage)
	var npc := load("res://data/npcs/ch6_queue_nurse.tres") as NpcData
	var actor := CutsceneActor.new()
	stage.add_child(actor)
	actor.set_process(false)
	actor.setup(StringName(npc.rig_id), npc.rig_id, "", 1.0, "")
	actor.facing = npc.facing
	actor._shown_facing = npc.facing
	actor.pose = npc.pose
	for rest in npc.hand_rests:
		var step := rest.reach_step()
		if rest.hand == &"back":
			step["to"] = [-9.5, -17.0]   # 貼著膝蓋：肩膀不讓開，手肘就會頂到背後
		actor.set_hand_target(step)
	for i in 60:
		actor._process(1.0 / 30.0)
	var kept := ElbowChecks.excess(actor.rig, &"back")
	var animator := actor.rig.animator as NpcAnimator
	var wrist := animator.bone_pos(&"hand_back")
	animator._place_far_shoulder(0.0)
	animator._reach_arm(&"arm_back_upper", wrist, 0.0)
	animator._forward_chain(HumanoidAnimator.ARM_CHAINS[1])
	var out := ElbowChecks.excess(actor.rig, &"back")
	animator._place_far_shoulder(animator.bone_pos(&"neck").distance_to(animator.bone_pos(&"chest")) * 0.5)
	check(ElbowChecks.shoulder_out(actor.rig) > 0.0, "a far shoulder pushed out in front of the chest is reported (%.2f)" % ElbowChecks.shoulder_out(actor.rig))
	check(is_finite(kept) and kept <= 0.0 and out > 0.03, "a held thing keeps the far elbow behind the chest, and a shoulder left where it was is reported (%.2f, %.2f)" % [kept, out])
	stage.free()


## 收帳人的背心：近側手臂垂著時袖窿的布料蓋得住，手臂抬到擺幅以外時同一支檢查要說布料露出來。
func _test_armhole_cloth() -> void:
	var rig := CharacterRig.new()
	runner.add_child(rig)
	rig.setup("vig", "npc")
	rig.animate(1.0 / 30.0, RigInput.new())
	var kept := ElbowChecks.cloth_out(rig)
	rig.bone(&"arm_front_upper").global_rotation -= 1.2
	var out := ElbowChecks.cloth_out(rig)
	check(is_finite(kept) and kept <= 0.0 and out > 0.0, "the arm hides the cloth inside the vest's armhole, and cloth left showing is reported (%.2f, %.2f)" % [kept, out])
	rig.free()


## 遠側的手露出來時前臂要接得回身體（NE-530）：阿梨走路、收帳人抱帳本都做得到；帳本往胸口收 4 像素，前臂就藏到身體後面，要抓得到。
func _test_loose_hand() -> void:
	var walk := _loose_share("ali", Vector2.INF)
	check(walk < 0.2, "a far hand that swings forward shows its forearm (%.2f of the steps without)" % walk)
	var book := _loose_share("vig", CollectorRound.TUCK_HAND)
	var pulled := _loose_share("vig", CollectorRound.TUCK_HAND - Vector2(4.0, 0.0))
	check(book == 0.0 and pulled > 0.5, "the ledger rests on a hand whose forearm shows, and a hand alone in front of the chest is reported (%.2f, %.2f of the steps)" % [book, pulled])


## 走路時有幾成的格子只看得到手掌；hold 是遠側的手放在胸口哪裡（INF＝空手）。
func _loose_share(kind: String, hold: Vector2) -> float:
	var stage := Node2D.new()   # 手的目標從舞台座標換算，演員要站在一個 2D 節點下
	var actor := CutsceneActor.new()
	runner.add_child(stage)
	stage.add_child(actor)
	actor.set_process(false)
	actor.setup(StringName(kind), kind, "", 1.0, "")
	if hold.is_finite():
		actor.set_hand_target({"hand": "back", "space": "chest", "to": [hold.x, hold.y], "angle": CollectorRound.TUCK_ANGLE, "time": 0.0})
	actor.pose = &"walk"
	var floating := 0
	for i in 90:
		actor.position.x += 56.0 / 30.0
		actor._process(1.0 / 30.0)
		floating += int(i >= 30 and ElbowChecks.loose_hand(actor.rig) > 0.0)
	stage.free()
	return floating / 60.0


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
