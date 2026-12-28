class_name WalkingSuite
extends TestSuite
# changed-test-inputs: art/motion/*.json art/rigs/body_model.json game/rig/walk_cycle.gd game/rig/npc_animator.gd game/rig/humanoid_animator.gd game/cutscene/play/walk_to.gd game/cutscene/cutscene_actor.gd game/player/player_visual.gd
## 走路不會一頓一頓（NE-704）：過場走位、交給玩家走的一段、關卡裡走和跑各走三秒，逐格量。
## 退回過三次的樣子是：後腿太早縮、前腿停在最前面，兩條腿一起停十格左右再很快換腳，身體同時往下一沉。

const WalkWatch := preload("res://tests/helpers/walk_watch.gd")
const DT := 1.0 / 60.0
const SECONDS := 3.0
const PACES := {"很慢": 0.66, "慢慢走": 1.21, "走": 1.75, "快走": 2.2}  ## 每秒幾個腿長
const LEVEL_PACES := {"慢走": 56.0, "小跑": 100.0, "全速跑": INF}
const HOLD_MOST := 0.2  ## 兩條腿一起停住最多佔一步的幾成（鐘擺是 0.1）；改之前是 0.3～0.5
const PEAK_MOST := 2.5   ## 換腳最快時是平均的幾倍；改之前是 2.7～3.0
const BODY_SWAY := 0.02  ## 身體、骨盆每格前進量偏離平均幾成
const HEAD_SWAY := 0.25
const SLIP_MOST := 0.05  ## 踩平的腳滑動，是走路速度的幾成；改之前主角在關卡裡是 0.15
const TURN_DROP := 0.05  ## 走到一半轉身，骨盆一格最多上下多少個腿長；踏錯腳時會掉 0.4
const KNEE_MOST := 0.45  ## 身體經過支撐腳正上方時膝蓋最多彎多少（弧度）；一直半蹲著走，身體會被腿卡住一頓一頓
const HANG_MOST := 0.04  ## 往前跨的腳在空中停住最多幾秒就要踩地（NE-704）；改之前主角慢慢走是 0.05、小跑 0.067
const TWIST_LEAST := 0.045  ## 肩膀和骨盆至少反向轉多少（弧度）；0 就是腰以上一整塊板子
const ARM_LEAST := 0.3   ## 走路時手臂至少擺多少（弧度）


func run() -> void:
	var people := _walkers()
	check(people.size() > 15, "劇本裡找得到走路的人（%d 個）" % people.size())
	for person: String in people:
		await _test_stage_walk(person)
	await _test_turn("old_k")
	await _test_walk_to()
	await _test_level()


## 所有過場裡走過路的外觀；新的人寫進劇本就會自動量到。
func _walkers() -> Array:
	var found := {}
	for id: Variant in Story._scenes:
		var kinds := {}
		for step: Variant in (Story._scenes[id] as Dictionary).get("steps", []):
			if not step is Dictionary:
				continue
			if step.get("do") == "actor" and step.has("kind"):
				kinds[step.get("id")] = str(step["kind"])
			elif step.get("do") == "move" and str(step.get("pose", "walk")) == "walk" and kinds.has(step.get("id")):
				found[kinds[step["id"]]] = true
	return found.keys()


func _judge(label: String, watch: WalkWatch, arms := true) -> Dictionary:
	var r := watch.report()
	check(not r.is_empty(), "%s：有走超過一秒的等速" % label)
	if r.is_empty():
		return r
	check(float(r["hold"]) <= HOLD_MOST and float(r["peak"]) <= PEAK_MOST, "%s：腿一直在動，沒有停住再很快換腳（停 %.0f%% 步、最快 %.1f 倍）" % [label, 100.0 * float(r["hold"]), r["peak"]])
	check(float(r["body"]) <= BODY_SWAY and float(r["hip"]) <= BODY_SWAY and float(r["head"]) <= HEAD_SWAY,
			"%s：前進得平順（身體 %.2f、骨盆 %.2f、頭 %.2f）" % [label, r["body"], r["hip"], r["head"]])
	check(float(r["slip"]) <= SLIP_MOST, "%s：踩平的腳不滑（%.2f）" % [label, r["slip"]])
	check(float(r["hang"]) <= HANG_MOST, "%s：腳一跨到最前面就踩下去（在空中停了 %.3f 秒）" % [label, r["hang"]])
	check(float(r["twist"]) >= TWIST_LEAST, "%s：肩膀和骨盆有反向轉（%.2f 弧度）" % [label, r["twist"]])
	if arms:
		check(float(r["knee"]) <= KNEE_MOST, "%s：撐著身體的那條腿幾乎打直（膝蓋 %.2f）" % [label, r["knee"]])
		check(float(r["arm"]) >= ARM_LEAST, "%s：手臂跟著步子擺（%.2f）" % [label, r["arm"]])
	return r


func _stage(steps: Array, camera := 60.0) -> CutscenePlayer:
	var player := CutscenePlayer.new()
	runner.add_child(player)
	player.play(&"walking_fixture", {"steps": [{"do": "scene", "id": "ch1_pawnshop_shop_dawn", "pos": [camera, 256.5], "zoom": 1.4, "fade": 0}] + steps + [{"do": "wait", "time": 60.0}]})
	return player


## 過場的走位：起步加速後等速，人照自己每格移動的距離踏步。
func _test_stage_walk(person: String) -> void:
	var player := _stage([{"do": "actor", "id": person, "kind": person, "pos": [-120, 292], "facing": 1, "scale": 2.0, "pose": "idle"}])
	await frames(3)
	var actor := player.actor_named(StringName(person))
	check(actor != null and actor.rig != null, "%s 站在舞台上" % person)
	if actor == null or actor.rig == null:
		player.queue_free()
		return
	actor.set_process(false)
	var steps := PackedFloat64Array()
	for pace: String in PACES:
		actor.position.x = -120.0
		actor.set_pose(&"idle")
		for i in 60:
			actor._process(DT)
		var watch := WalkWatch.new(actor.rig, actor.get_parent())
		var speed := watch.leg * float(PACES[pace])
		actor.set_pose(&"walk")
		for i in int(SECONDS / DT):
			actor.position.x += speed * minf(1.0, i * DT / CutscenePlayer.WALK_EASE) * DT
			actor._process(DT)
			watch.take(DT, actor.facing, actor.position.x)
		var r := _judge("%s 過場%s" % [person, pace], watch)
		steps.append(float(r.get("step", 0.0)))
	check(steps[0] < steps[1] and steps[1] < steps[2] and steps[2] < steps[3], "%s 走慢時步子比較小（%.2f、%.2f、%.2f、%.2f 腿長）" % [person, steps[0], steps[1], steps[2], steps[3]])
	player.cancel()
	player.queue_free()
	await frames(2)


## 交給玩家走的一段：第一格起鏡頭就不往反方向退；人在畫面外時直接切過去。
## 走到一半就轉身（面向換了、人還在移動）：不管腳踏到哪一刻，身體不往下掉，踩著的腳留在原地。
func _test_turn(person: String) -> void:
	var worst := 0.0
	var control := 0.0
	for wait in range(60, 90, 3):
		var player := _stage([{"do": "actor", "id": person, "kind": person, "pos": [-120, 292], "facing": 1, "scale": 2.0, "pose": "idle"}])
		await frames(3)
		var actor := player.actor_named(StringName(person))
		actor.set_process(false)
		actor.set_pose(&"walk")
		var leg: float = actor.rig.animator._leg_length * 2.0
		var height := NAN
		for frame in wait + 24:
			if frame == wait:
				actor.face(-1)
			actor.position.x += PACES["慢慢走"] * leg * DT
			actor._process(DT)
			var now := (actor.get_parent() as Node2D).to_local(actor.rig.bone(&"hip").global_position).y / leg
			if frame >= wait - 20:
				if frame < wait:
					control = maxf(control, absf(now - height))
				else:
					worst = maxf(worst, absf(now - height))
			height = now
		player.cancel()
		player.queue_free()
		await frames(1)
	check(control > 0.0 and worst <= TURN_DROP, "%s 走到一半轉身，身體一格最多動 %.3f 個腿長（平常走 %.3f）" % [person, worst, control])


func _test_walk_to() -> void:
	for camera: float in [180.0, -60.0]:  # 她在畫面右半邊、她在畫面外
		var player := _stage([{"do": "actor", "id": "rin", "kind": "rin", "pos": [320, 292], "facing": -1, "scale": 2.0, "pose": "idle"},
			{"do": "play", "game": "walk_to", "id": "rin", "to": -120, "range": [-128, 330], "text": "走", "prompt": "停"}], camera)
		await frames(3)
		var game := player._playable
		var actor := player.actor_named(&"rin")
		check(game != null and actor != null, "輪到玩家走")
		if game == null or actor == null:
			player.queue_free()
			continue
		game.set_process(false)
		actor.set_process(false)
		var half: float = game._half_view()
		check(absf(actor.position.x - player.cam_pos.x) <= half, "開始時看得到人（人 %.0f、鏡頭 %.0f）" % [actor.position.x, player.cam_pos.x])
		for i in 60:
			actor._process(DT)
		var watch := WalkWatch.new(actor.rig, actor.get_parent())
		var back := 0.0
		var jerk := 0.0
		var last := player.cam_pos.x
		var last_step := 0.0
		Input.action_press(&"move_left")
		for i in int(SECONDS / DT):
			game.advance(DT)
			actor._process(DT)
			watch.take(DT, actor.facing, actor.position.x, player.cam_pos.x)
			var moved := last - player.cam_pos.x
			back = maxf(back, -moved)
			jerk = maxf(jerk, absf(moved - last_step))
			last = player.cam_pos.x
			last_step = moved
		Input.action_release(&"move_left")
		check(back <= 0.01 and jerk <= 0.2, "鏡頭平順地跟上，不往反方向退（退 %.2f、變化 %.2f）" % [back, jerk])
		var r := _judge("交給玩家走", watch)
		check(float(r.get("speed", 9.0)) < 1.9, "在家裡是慢慢走（每秒 %.2f 個腿長）" % float(r.get("speed", 9.0)))
		player.cancel()
		player.queue_free()
		await frames(2)


func _test_level() -> void:
	var level := await start_level(NewEnemiesSuite.arena_data())
	var player := level.player
	player.health.setup(999, 0.0)
	AimInput.set_virtual_gamepad(player, true)
	AimInput.restore_direction(Vector2.RIGHT)
	var rig := player.find_children("*", "CharacterRig", true, false)[0] as CharacterRig
	var from := player.global_position
	for pace: String in LEVEL_PACES:
		player.global_position = from
		player.velocity = Vector2.ZERO
		await physics_frames(60)
		var watch := WalkWatch.new(rig, player.get_parent())
		Input.action_press(&"move_right")
		for i in int(SECONDS / DT):
			player.pace_limit = LEVEL_PACES[pace]
			await runner.get_tree().physics_frame
			watch.take(DT, player.facing, player.position.x)
		Input.action_release(&"move_right")
		player.pace_limit = INF
		_judge("關卡裡%s" % pace, watch, false)
	AimInput.set_virtual_gamepad(player, false)
	await end_level(level)
