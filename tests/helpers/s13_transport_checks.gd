extends RefCounted
## NE-507：S13 抬人的那一段用正式劇本實際播放檢查。
## 1. 被抬的人每一格都有支撐：離開地面而不在擔架墊上時，兩個搬運工的手都要扣在她身上。
## 2. 握點對得上：每一隻已經到位的手（托腋下、托膝窩、握把手、扶側欄），掌心離目標不超過 MAX_GAP 像素；
##    手搆不到目標時 IK 會留在原本的姿勢，這裡就會量到很大的距離——搆不到＝失敗。
## 抬人之前的步驟快轉（時間歸零），從前搬運工伸手托腋下開始照正常速度播到她躺回擔架。

const SCENE := &"ch2_t_s13_fall"
const MAX_GAP := 3.0
const FLOOR := 296.0


static func run(suite: TestSuite) -> void:
	var authored: Array = Story.audit_data()["scenes"][SCENE]["steps"]
	var start := authored.find_custom(func(step: Dictionary) -> bool:
		return step.get("do") == "reach" and step.get("id") == "porter_front" and step.get("target_actor") == "egret")
	var settle := -1
	for i in range(maxi(start, 0), authored.size()):
		var step: Dictionary = authored[i]
		if step.get("do") == "move" and step.get("id") == "egret" and step.get("then") == "lie":
			settle = i
			break
	suite.check(start > 0 and settle > start, "S13 的劇本有托腋下到放回擔架的一段（%d～%d 步）" % [start, settle])
	if start <= 0 or settle <= start:
		return
	var steps: Array = []
	for i in start:
		var step: Dictionary = (authored[i] as Dictionary).duplicate(true)
		if step.get("do") in ["say", "narrate"]:
			continue
		for key: String in ["time"]:
			if step.has(key):
				step[key] = 0.0
		if step.get("do") == "wait":
			continue
		steps.append(step)
		# 倒下、跪下這些姿勢切換要真的時間（動畫器照實際秒數走），快轉時在姿勢步驟後等它做完
		if step.get("do") == "pose" or (step.get("do") == "move" and step.has("then") and step["then"] != "idle"):
			steps.append({"do": "wait", "time": 1.8 if step.get("pose") == "lie" else 1.1})
	steps.append({"do": "wait", "time": 1.4})  # 姿勢切換（跪低）要真的時間
	steps.append_array(authored.slice(start, settle + 6))
	steps.append({"do": "wait", "time": 0.6})
	var player := CutscenePlayer.new()
	suite.runner.get_tree().root.add_child(player)
	player.play(SCENE, {"steps": steps})
	var worst := 0.0
	var worst_where := ""
	var lifted_frames := 0
	var unsupported := 0
	var reached := 0
	var lowest := INF
	for _frame in 6000:
		await suite.frames(1)
		await suite.runner.get_tree().create_timer(0.0, true, false, true).timeout
		if not is_instance_valid(player) or not player.is_running():
			break
		reached = maxi(reached, player.steps_run)
		if player.steps_run < start:
			continue
		for id: StringName in player._actors:
			var actor := player._actors[id] as CutsceneActor
			if not is_instance_valid(actor):
				continue
			for index in 2:
				var hand := &"front" if index == 0 else &"back"
				var reach: CutsceneReach = actor._reaches[index]
				if not actor.hand_target_settled(hand):
					continue
				var parent := actor.get_parent() as Node2D
				var target: Vector2 = parent.to_global(actor.position + reach.target if reach._actor_space else reach.target)
				var gap := target.distance_to(actor.hand_contact_global(hand)) / maxf(parent.global_scale.x, 0.0001)
				if gap > worst:
					worst = gap
					worst_where = "%s/%s 第 %d 步" % [id, hand, player.steps_run]
		var egret := player._actors.get(&"egret") as CutsceneActor
		if egret != null:
			lowest = minf(lowest, egret.position.y)
		if egret == null or egret.position.y > FLOOR - 0.5:
			continue
		var deck := player._stage.prop_node("transport_cot")
		var on_deck := deck != null and deck.visible and absf(egret.position.y - (deck.position.y + 20.0 * deck.scale.y)) < 1.0
		if on_deck:
			continue
		lifted_frames += 1
		var held := 0
		for id: StringName in [&"porter_front", &"porter_rear"]:
			var porter := player._actors.get(id) as CutsceneActor
			if porter != null and porter.hand_target_settled(&"front") and porter._reaches[0]._binding != null:
				held += 1
		if held < 2:
			unsupported += 1
	suite.check(lifted_frames > 10, "播到了鷺被托離地面的畫面（%d 格；播到第 %d／%d 步，鷺最高到 y=%.1f）" % [lifted_frames, reached, steps.size(), lowest])
	suite.check(unsupported == 0, "鷺離開地面、還沒躺上擔架的每一格，兩個搬運工的手都扣在她身上（%d 格沒有）" % unsupported)
	suite.check(worst <= MAX_GAP, "到位的手掌都貼在目標上（最大差 %.2f 像素，%s）" % [worst, worst_where])
	if is_instance_valid(player):
		player.cancel()
	await suite.frames(2)
