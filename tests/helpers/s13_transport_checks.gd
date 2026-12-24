extends RefCounted
## NE-507：S13 抬人的那一段用正式劇本實際播放檢查。
## 1. 抬起與放下不演（NE-501）：鷺離開地面而不在擔架墊上的每一格，畫面都在淡出的黑幕裡；淡入後她躺在擔架墊上。
## 1b. 淡入後量她畫出來的輪廓（CutsceneOutline）：肩到小腿每一欄的最低點對床墊面，八成以上壓進 1 像素以上、
##     沒有一欄浮起來、最深不超過床墊正面擋得住的高度（MATTRESS_BAND）。量的是輪廓，不是骨頭或接點。
## 2. 握點對得上：每一隻已經到位的手（托腋下、托膝窩、握把手、扶側欄），掌心離目標不超過 MAX_GAP 像素；
##    手搆不到目標時 IK 會留在原本的姿勢，這裡就會量到很大的距離——搆不到＝失敗。
## 抬人之前的步驟快轉（時間歸零），從前搬運工伸手托腋下開始照正常速度播到她躺回擔架。

const SCENE := &"ch2_t_s13_fall"
const MAX_GAP := 3.0
const FLOOR := 296.0
## 擔架貼圖床墊面以下不透明的高度（舞台像素）：陷進去的部分被床墊正面擋住
const MATTRESS_BAND := 7.5


static func run(suite: TestSuite) -> void:
	var authored: Array = Story.audit_data()["scenes"][SCENE]["steps"]
	var start := authored.find_custom(func(step: Dictionary) -> bool:
		return step.get("do") == "reach" and step.get("id") == "porter_front" and step.get("target_actor") == "egret")
	var settle := -1
	for i in range(maxi(start, 0), authored.size()):
		var step: Dictionary = authored[i]
		if step.get("do") == "move" and step.get("id") == "egret" and step.get("then") == "lie_pillow":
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
		elif step.get("do") == "face":
			steps.append({"do": "wait", "time": 0.5})  # 轉身要真的時間：還沒轉完就伸手，手搆不到桌上的油布
	steps.append({"do": "wait", "time": 1.4})  # 姿勢切換（跪低）要真的時間
	steps.append_array(authored.slice(start, settle + 22))  # 一直播到淡入後她躺在擔架上
	steps.append({"do": "wait", "time": 0.6})
	var player := CutscenePlayer.new()
	suite.runner.get_tree().root.add_child(player)
	player.play(SCENE, {"steps": steps})
	var worst := 0.0
	var worst_where := ""
	var lifted_frames := 0
	var shown_lifted := 0
	var deck_frames := 0
	var outline := {}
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
		var on_deck := deck != null and deck.visible and egret.pose == &"lie_pillow"
		if on_deck:
			if player._fade.color.a < 0.5:
				deck_frames += 1
			if outline.is_empty() and player._fade.color.a < 0.01:
				outline = _mattress_contact(egret, deck)
			continue
		lifted_frames += 1
		if player._fade.color.a < 0.99:
			shown_lifted += 1
	suite.check(deck_frames > 10, "淡入後看得到鷺躺在擔架墊上（%d 格；播到第 %d／%d 步，鷺最高到 y=%.1f）" % [deck_frames, reached, steps.size(), lowest])
	suite.check(shown_lifted == 0, "鷺離開地面、還沒躺上擔架的每一格都在黑幕裡（%d 格露出來，共 %d 格懸空）" % [shown_lifted, lifted_frames])
	suite.check(not outline.is_empty() and float(outline["pressed"]) >= 0.8 and float(outline["worst_gap"]) <= 0.0 and float(outline["deepest"]) <= MATTRESS_BAND,
		"淡入後鷺畫出來的輪廓貼在床墊上：肩到小腿 %d 欄裡 %.0f%% 壓進 1 像素以上、最大空隙 %.2f、最深 %.2f（床墊擋得住 %.1f）" % [
			int(outline.get("columns", 0)), 100.0 * float(outline.get("pressed", 0.0)), float(outline.get("worst_gap", INF)), float(outline.get("deepest", INF)), MATTRESS_BAND])
	suite.check(worst <= MAX_GAP, "到位的手掌都貼在目標上（最大差 %.2f 像素，%s）" % [worst, worst_where])
	if is_instance_valid(player):
		player.cancel()
	await suite.frames(2)


## 鷺仰躺在擔架上時，畫出來的輪廓（手臂以外）每一欄的最低點對床墊面（擔架貼圖 y=20）：
## {columns, pressed（壓進 1 以上的比例）, worst_gap（最大浮起，正＝露出空隙）, deepest（最深壓進）}。肩到小腿＝鷺原點 x−55～+33。
static func _mattress_contact(egret: CutsceneActor, deck: Node2D) -> Dictionary:
	var holder := egret.get_parent() as Node2D
	var surface := deck.position.y + 20.0 * deck.scale.y
	var columns := CutsceneOutline.lowest_by_column(egret, holder, CutsceneOutline.is_limb_or_glow)
	var total := 0
	var pressed := 0
	var worst_gap := -INF
	var deepest := 0.0
	for x in range(int(egret.position.x) - 55, int(egret.position.x) + 34):
		if not columns.has(x):
			continue
		total += 1
		var depth := float(columns[x]) - surface
		if depth >= 1.0:
			pressed += 1
		worst_gap = maxf(worst_gap, -depth)
		deepest = maxf(deepest, depth)
	return {"columns": total, "pressed": float(pressed) / maxf(total, 1), "worst_gap": worst_gap, "deepest": deepest}
