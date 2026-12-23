extends Node
## 骨架效能量測：用法 godot --headless --path . res://tools/rig_perf_probe.tscn [-- --count=10 --frames=600 --skin=rin] [--npc]
## --npc：量過場演員（站、坐、走輪替），比較原本的零件組與連續身體（NE-585）。
## --hit：所有人每半秒一起挨一下重擊，比較原本的反應與中招反應（NE-598），印每格的中位數與最慢百分之一。
## 同時建 count 隻人形，跑 frames 格跑步與蹲下輪替的動畫，印出每格 CharacterRig.animate 耗時的中位數（微秒；同一台電腦上別的程式造成的尖峰不算進去）：
## 剛體零件（舊）與關節網格（NE-204）各一次，以及網格增加的頂點數。只量腳本端的成本（無頭模式沒有繪圖）。


func _ready() -> void:
	var count := 10
	var frames := 600
	var skin := "rin"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--count="):
			count = int(arg.trim_prefix("--count="))
		elif arg.begins_with("--frames="):
			frames = int(arg.trim_prefix("--frames="))
		elif arg.begins_with("--skin="):
			skin = arg.trim_prefix("--skin=")
	if OS.get_cmdline_user_args().has("--npc"):
		var plain := _measure_npc(skin, count, frames, true)
		var soft := _measure_npc(skin, count, frames, false)
		print("%s ×%d NPC：零件組 %.1f µs/格，連續身體 %.1f µs/格（每人多 %.1f µs）" % [skin, count, plain, soft, (soft - plain) / count])
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--hit"):
		var order := [false, true, true, false]  # 交替量，電腦快慢變化不會只算在其中一邊
		var sums := {false: [0.0, 0.0], true: [0.0, 0.0]}
		for reacts: bool in order:
			var one := _measure_hits(skin, count, frames, reacts)
			for i in 2:
				sums[reacts][i] += one[i] / 2.0
		print("%s ×%d 同時挨打：原本 %.1f µs/格（最慢 1%% %.1f），中招反應 %.1f µs/格（最慢 1%% %.1f）" % [skin, count, sums[false][0], sums[false][1], sums[true][0], sums[true][1]])
		get_tree().quit()
		return
	var rigid := _measure(skin, count, frames, true)
	var mesh := _measure(skin, count, frames, false)
	print("%s ×%d：剛體 %.1f µs/格，關節網格 %.1f µs/格（多 %.1f µs，每隻多 %.1f µs），網格頂點 %d" % [skin, count, rigid[0], mesh[0], mesh[0] - rigid[0], (mesh[0] - rigid[0]) / count, mesh[1]])
	get_tree().quit()


func _measure_npc(skin: String, count: int, frames: int, plain: bool) -> float:
	CharacterRig.force_plain_body = plain
	var rigs: Array[CharacterRig] = []
	for i in count:
		var rig := CharacterRig.new()
		add_child(rig)
		rig.setup(skin, "npc")
		rig.set_weapon("")
		rigs.append(rig)
	CharacterRig.force_plain_body = false
	var input := RigInput.new()
	input.two_handed = false
	var started := Time.get_ticks_usec()
	for frame in frames:
		for i in count:
			var turn := (frame / 120 + i) % 3
			input.npc_pose = &"sit" if turn == 1 else &"stand"
			input.velocity = Vector2(40.0 if turn == 2 else 0.0, 0.0)
			input.stage_grounded = turn == 2
			rigs[i].animate(1.0 / 60.0, input)
	var elapsed := float(Time.get_ticks_usec() - started) / float(frames)
	for rig in rigs:
		rig.free()
	return elapsed


## 回傳 [中間那一格的微秒, 最慢百分之一的微秒]；用中位數，別的程式搶處理器時不會整個跑掉。
func _measure_hits(skin: String, count: int, frames: int, reacts: bool) -> Array[float]:
	var rigs: Array[CharacterRig] = []
	var input := RigInput.new()
	input.on_floor = true
	input.run_speed = 120.0
	input.ready_profile = CombatReadiness.profile_for(skin)
	input.hit_profile = HitReaction.profile_for(skin) if reacts else &""
	for i in count:
		var rig := CharacterRig.new()
		add_child(rig)
		rig.setup(skin)
		rigs.append(rig)
	var each := PackedFloat32Array()
	for frame in frames:
		var beat := frame % 30
		input.hurt = beat == 0
		input.hit_tier = 2
		input.hit_zone = [&"head", &"body", &"leg"][(frame / 30) % 3]
		input.hurt_dir = 1.0 if (frame / 30) % 2 == 0 else -1.0
		input.stagger_left = maxf(0.0, 0.4 - beat / 60.0)
		input.staggered = input.stagger_left > 0.0
		# 真的中刀會被往後推（擊退 180、每秒減 600），推著走的時候原本就會跑步態。
		input.velocity.x = -signf(input.hurt_dir) * maxf(0.0, 180.0 - 600.0 * beat / 60.0)
		for rig in rigs:
			rig.position.x += input.velocity.x / 60.0
		var started := Time.get_ticks_usec()
		for rig in rigs:
			rig.animate(1.0 / 60.0, input)
		each.append(float(Time.get_ticks_usec() - started))
	for rig in rigs:
		rig.free()
	each.sort()
	return [each[each.size() / 2], each[int(each.size() * 0.99)]]


## 回傳 [每格微秒的中位數, 每隻的網格頂點數]。
func _measure(skin: String, count: int, frames: int, rigid: bool) -> Array:
	CharacterRig.force_rigid_limbs = rigid
	var rigs: Array[CharacterRig] = []
	var inputs: Array[RigInput] = []
	for i in count:
		var rig := CharacterRig.new()
		add_child(rig)
		rig.setup(skin)
		rig.set_weapon("rifle")
		rigs.append(rig)
		inputs.append(RigInput.new())
	CharacterRig.force_rigid_limbs = false
	var vertices := 0
	for mesh in rigs[0].limb_meshes():
		vertices += mesh.vertex_count()
	var times := PackedInt64Array()
	for frame in frames:
		var started := Time.get_ticks_usec()
		for i in count:
			var input := inputs[i]
			input.facing = 1
			input.on_floor = true
			input.crouching = (frame / 120 + i) % 3 == 2
			input.velocity = Vector2(150.0 if (frame / 120 + i) % 3 != 1 else 0.0, 0.0)
			input.run_speed = 150.0
			input.aim_dir = Vector2.RIGHT
			rigs[i].animate(1.0 / 60.0, input)
		times.append(Time.get_ticks_usec() - started)
	times.sort()
	var elapsed := float(times[times.size() / 2])
	for rig in rigs:
		rig.queue_free()
	return [elapsed, vertices]
