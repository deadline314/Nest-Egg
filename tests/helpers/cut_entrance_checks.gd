extends RefCounted
## 切鏡後第一個看得見的格子，人就要到齊、手和手上的東西都在定位（ST-92）。
## 把每一場過場裡「換場景之後、第一個花時間的步驟之前」要伸手或拿東西的地方都走一遍。

const INSTANT: Array[String] = ["actor", "prop", "prop_visible", "prop_release", "prop_hold", "part_layer", "pose", "sfx", "branch", "gesture"]


static func run(s: TestSuite) -> void:
	var walked := 0
	for id: String in Story._scenes:
		var steps := _flat(Story._scenes[id].get("steps", []))
		for index in steps.size():
			if steps[index].get("do") != "scene":
				continue
			var setup := _setup_after(steps, index)
			if setup.any(func(step: Dictionary) -> bool: return step["do"] in ["reach", "prop_hold"]):
				walked += 1
				await _walk(s, "%s#%d" % [id, index], steps[index], setup)
	s.check(walked > 20, "走過每一場開場就伸手或拿著東西的鏡頭（%d 個）" % walked)
	await _turn_on_knees(s)
	await _feet_stay(s)


## 雙膝跪著轉身也要一步一步轉：翻面那一格身體是收窄的，不是直接變成另一邊（ST-92）。
static func _turn_on_knees(s: TestSuite) -> void:
	var host := Node2D.new()
	s.runner.add_child(host)
	var actor := CutsceneActor.new()
	host.add_child(actor)
	actor.setup(&"kneeler", "rin", "", 2.0, "")
	actor.set_pose(&"kneel_both")
	for frame in 5:
		await s.runner.get_tree().process_frame
	actor.face(-1)
	var narrowest := 1.0
	var waited := actor.turning()
	while actor._turn_t != INF:
		await s.runner.get_tree().process_frame
		narrowest = minf(narrowest, actor.rig.turn_width)
	s.check(waited and not actor.turning() and narrowest < 0.9, "跪著轉身會先收窄再翻面（最窄 %.2f）" % narrowest)
	host.free()


## 原地轉身，腳底不能換地方（單位是角色原尺寸的像素）：蹲著、彎著腰的整段都不離開原地；站著的一腳一腳踏過去，踩著的那隻腳不能滑，踏完兩腳中間也還在原地。
const FEET_STAY := 2.0


static func _feet_stay(s: TestSuite) -> void:
	for pose: StringName in CutsceneActor.FEET_PIVOT_POSES:
		var actor := await _turner(s, pose)
		var started := actor.position.x
		for direction: int in [-1, 1]:
			var before := actor.feet_middle() / actor.scale.x
			var farthest := 0.0
			actor.face(direction)
			while actor._turn_t != INF:
				await s.runner.get_tree().process_frame
				farthest = maxf(farthest, absf(actor.feet_middle() / actor.scale.x - before))
			s.check(farthest <= FEET_STAY, "%s 轉向 %d：腳底留在原地（最多差 %.2f 像素）" % [pose, direction, farthest])
		s.check(is_equal_approx(actor.position.x, started), "%s 轉過去再轉回來，站的位置和原來一樣（%.2f → %.2f）" % [pose, started, actor.position.x])
		actor.get_parent().free()
	for pose: StringName in [&"idle", &"listen", &"wave"]:
		var actor := await _turner(s, pose)
		for direction: int in [-1, 1]:
			var before := _ankles(actor)
			var planted := before.duplicate()
			var slid := 0.0
			actor.face(direction)
			for frame in 90:  # 踏完兩步約 0.5 秒
				await s.runner.get_tree().process_frame
				var now := _ankles(actor)
				for i in 2:
					if absf(now[i].y - before[i].y) > 0.1:
						planted[i] = Vector2.INF  # 抬起來了：下一次著地重新算
					elif planted[i] == Vector2.INF:
						planted[i] = now[i]
					else:
						slid = maxf(slid, absf(now[i].x - planted[i].x))
			var after := _ankles(actor)
			var moved := absf(after[0].x + after[1].x - before[0].x - before[1].x) * 0.5
			s.check(slid <= FEET_STAY and moved <= FEET_STAY, "%s 轉向 %d：踩著的腳沒有滑（%.2f 像素），踏完還在原地（差 %.2f 像素）" % [pose, direction, slid, moved])
		actor.get_parent().free()


static func _turner(s: TestSuite, pose: StringName) -> CutsceneActor:
	var host := Node2D.new()
	s.runner.add_child(host)
	var actor := CutsceneActor.new()
	host.add_child(actor)
	actor.setup(&"turner", "nurse", "", 1.75, "")
	actor.position = Vector2(200, 300)
	actor.ground_y = 300.0
	actor.set_pose(pose)
	for frame in 50:
		await s.runner.get_tree().process_frame
	return actor


static func _ankles(actor: CutsceneActor) -> Array[Vector2]:
	return [actor.rig.bone(&"foot_front").global_position / actor.scale.x, actor.rig.bone(&"foot_back").global_position / actor.scale.x]


static func _flat(steps: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for step: Dictionary in steps:
		if step.get("do") == "branch":
			out.append_array(_flat(step.get("steps", [])))
		else:
			out.append(step)
	return out


static func _setup_after(steps: Array[Dictionary], scene_index: int) -> Array[Dictionary]:
	var setup: Array[Dictionary] = []
	for step in steps.slice(scene_index + 1):
		var kind: String = step["do"]
		var instant: bool = kind in INSTANT or kind == "letterbox" and not step.get("wait", false) \
				or kind in ["reach", "prop_move"] and is_zero_approx(float(step.get("time", 1.0)))
		if not instant:
			break
		setup.append(step)
	return setup


static func _walk(s: TestSuite, label: String, scene: Dictionary, setup: Array[Dictionary]) -> void:
	var steps: Array = [scene.merged({"fade": 0.0}, true)]
	steps.append_array(setup)
	steps.append({"do": "wait", "time": 60.0})
	var player := CutscenePlayer.new()
	s.runner.add_child(player)
	player.play(&"test_cut", {"mode": "animated", "steps": steps})
	var tree := s.runner.get_tree()
	for frame in 5:
		await tree.process_frame
		if player._stage != null:
			break
	var people := {}
	for step in setup:
		if step["do"] == "actor":
			people[step["id"]] = true
	s.check(is_zero_approx(player._fade.color.a) and player._step_at == steps.size() and player._actors.size() == people.size(),
			"%s：切鏡後第一格就全部就位（人 %d／%d，步驟 %d／%d）" % [label, player._actors.size(), people.size(), player._step_at, steps.size()])
	player.cancel()
	await tree.process_frame
