class_name RungClimberSuite
extends TestSuite
## 背對鏡頭爬梯子：踩著的腳和抓著的手不會離開橫桿、左右輪流、手腳不會拉長；上下梯子以後樣子有還回去、被打斷也一樣。

const PLACES := {"ladder": ["ch1_pawnshop", "pawn_stairs"], "hatch": ["ch3_mezzanine", "mezz_shaft"]}


func run() -> void:
	_test_steps()
	_test_rails()
	for place: String in PLACES:
		await _test_place(place, PLACES[place][0], StringName(PLACES[place][1]))
	GameState.start_new_run(GameState.difficulties[1])


func _test_steps() -> void:
	var climber := RungClimber.create(null)
	check(climber != null, "the pieces of the climber are all there")
	if climber == null:
		return
	var off := 0.0
	var long := 0.0
	var jump := 0.0
	var moved := {-1.0: 0, 1.0: 0}
	var was := {}
	for i in 401:
		climber.show_at(i * 0.01)
		var body := climber.pose()
		var f := fposmod(climber.up, 1.0)
		var mover := 1.0 if posmod(floori(climber.up), 2) == 0 else -1.0
		for side: float in [-1.0, 1.0]:
			var limb: Dictionary = body[side]
			for part: String in ["foot", "grip"]:
				var rungs: float = -(limb[part] as Vector2).y / RungClimber.PX / 10.0
				if side != mover:   # 沒輪到的那一邊踩著、抓著，停在一根橫桿上
					off = maxf(off, absf(rungs - roundf(rungs)))
				if not was.is_empty():
					jump = maxf(jump, (limb[part] as Vector2).distance_to(was[side][part]) / RungClimber.PX)
			long = maxf(long, (limb["grip"] as Vector2).distance_to(limb["shoulder"]) / RungClimber.ARM)
			long = maxf(long, (limb["ankle"] as Vector2).distance_to(limb["root"]) / (RungClimber.THIGH + RungClimber.SHIN))
			if side == mover and f > 0.4 and f < 0.45:
				moved[side] += 1
		was = body
	check(off < 0.05, "the hand and the foot that hold stay on their rung (off by %.2f of a rung)" % off)
	check(long < 1.04, "no arm or leg is stretched by more than you can see (x%.2f)" % long)
	check(jump < 1.6, "nothing jumps from one frame to the next (%.2f px in a hundredth of a rung)" % jump)
	check(absi(moved[-1.0] - moved[1.0]) <= 2 and moved[1.0] > 0, "left and right take turns")
	climber.show_at(0.0, 0.0)
	var body := climber.pose()
	check(absf(body[1.0]["foot"].y) < 0.01 and absf(body[-1.0]["foot"].y) < 0.01, "before she gets on, both feet are on the floor")
	climber.free()


func _test_rails() -> void:
	var shaft := ServiceShaft.new()
	shaft._down = true
	var climber := RungClimber.create(null)
	climber.rung_height = shaft._foothold
	climber.rail = shaft._handhold
	var apart := 0.0
	var off := 0.0
	for i in 301:
		climber.show_at(-1.0 - i * 0.01)
		var body := climber.pose()
		var mover := 1.0 if posmod(floori(climber.up), 2) == 0 else -1.0
		for side: float in [-1.0, 1.0]:
			var limb: Dictionary = body[side]
			apart = maxf(apart, (limb["grip"] as Vector2).distance_to(limb["elbow"]) - RungClimber.LOWER_ARM)
			if side != mover:
				var x := absf((limb["grip"] as Vector2).x) / RungClimber.PX
				off = maxf(off, minf(absf(x - ServiceShaft.RAIL_AT), absf(x - ServiceShaft.RIM_HAND)))
	check(apart < 1.0, "the forearm stays joined to the elbow on the way down (%.1f)" % apart)
	check(off < 1.0, "the hand that holds is on the rail or on the rim (%.1f px off)" % off)
	climber.free()
	shaft.free()


func _test_place(place: String, id: String, portal_id: StringName) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var data := (load("res://data/levels/%s.tres" % id) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	var level := await spawn_level(data)
	await physics_frames(30)
	var player := level.player
	var shaft: ServiceShaft
	for node in level.find_children("*", "", true, false):
		if node is Portal and (node as Portal).data.id == portal_id:
			shaft = (node as Portal)._shaft
	check(shaft != null, "%s: it can be climbed" % place)
	if shaft != null:
		var rig := (player._visual as PlayerVisual).rig
		for hit: bool in [false, true]:
			player.global_position = shaft.global_position + Vector2(20.0 * shaft.act_side(), -2.0)
			await physics_frames(20)
			var told := [false]
			DoorAct.start(shaft, player, true, func() -> void: told[0] = true)
			var climbed := false
			for i in 420:
				await physics_frames(1)
				climbed = climbed or is_instance_valid(shaft._climber) and not rig.visible and player.turned_away
				if told[0] or hit and climbed:
					break
			check(climbed and (told[0] or hit), "%s: she turns her back to us, climbs, and only then the area changes" % place)
			shaft.get_node(^"DoorAct").stop()
			await physics_frames(2)
			check(rig.visible and not player.turned_away and not is_instance_valid(shaft._climber) and player._visual.position == Vector2.ZERO, "%s: she is herself again when it stops (%s)" % [place, "halfway" if hit else "at the top"])
		var act := shaft.arrive(player)
		await physics_frames(30)
		check(not rig.visible, "%s: coming from the other end she is still climbing" % place)
		for i in 420:
			if not is_instance_valid(act):
				break
			await physics_frames(1)
		check(not is_instance_valid(act) and rig.visible and player.is_on_floor(), "%s: she ends up standing on the floor" % place)
	level.queue_free()
	await physics_frames(3)
