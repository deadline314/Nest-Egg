class_name MinigameScenario
extends ScenarioBase
## 早上的櫃台（NE-562）：第二章當舖，站到櫃台前開始：老 K 交代規矩，三位客人各細看一處再決定，翻開帳本，闔上後老 K 說一句。
## 拍：交代規矩、客人上門、細看錶背刻字、蓋章、客人回話、相機號碼、推回去、戒指內圈、帳本、老 K 的一句。印出寫進的結果旗標。
## 結果旗標沒寫、或中途有東西沒畫出來就記錯誤。--lang=zh|ja|en 換語言。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=minigame [--lang=ja]

const LEVEL := "res://data/levels/ch2_pawnshop.tres"
const MINIGAME := &"ch2_pawnshop_appraisal"


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--lang="):
			Story.language = arg.trim_prefix("--lang=")
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(&"ch2_morning_settled", true, false)
	Story.auto_skip = true
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	level._next_story_trigger = level._layout.story_triggers.size()
	var station: MinigameStation
	for node in get_tree().get_nodes_in_group(MinigameStation.GROUP):
		if (node as MinigameStation).data.id == MINIGAME:
			station = node
	if station == null:
		failures += 1
		push_error("[MinigameScenario] %s 找不到櫃台 %s" % [LEVEL, MINIGAME])
		await finish()
		return
	await wait(TITLE_CARD_TIME)
	player.teleport_to(station.global_position - Vector2(20, 0))
	player.velocity = Vector2.ZERO
	await wait(0.4)
	snap_camera()
	await wait(0.3)
	Story.auto_skip = false
	var lang := Story.language
	station.start()
	await wait(1.6)
	capture("NE-562-%s-0-handoff" % lang)
	var waited := 0.0
	while not is_instance_valid(station._screen) and waited < 30.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	var screen := station._screen as AppraisalScreen
	if screen == null:
		failures += 1
		push_error("[MinigameScenario] 交代完規矩後櫃台沒有打開")
		await finish()
		return
	await wait(1.0)
	capture("NE-562-%s-1-customer" % lang)
	# 第一位：榕伯的錶，看錶背刻字，收下。
	screen.look(0)
	await wait(0.9)
	capture("NE-562-%s-2-engraving" % lang)
	screen.put_down()
	await wait(0.2)
	screen.decide(&"taken")
	await wait(0.4)
	capture("NE-562-%s-3-stamp" % lang)
	await wait(0.9)
	capture("NE-562-%s-4-reply" % lang)
	await _next(screen)
	# 第二位：相機，看頂蓋號碼，還是收下（老 K 之後會說一句）。
	screen.look(0)
	await wait(0.9)
	capture("NE-562-%s-5-serial" % lang)
	screen.put_down()
	await wait(0.2)
	screen.decide(&"taken")
	await wait(1.4)
	await _next(screen)
	# 第三位：利息的戒指，看內圈，推回去。
	screen.look(1)
	await wait(0.9)
	capture("NE-562-%s-6-ring" % lang)
	screen.put_down()
	await wait(0.2)
	screen.decide(&"returned")
	await wait(0.3)
	capture("NE-562-%s-7-push" % lang)
	await wait(0.6)
	await _next(screen)
	await wait(2.2)
	capture("NE-562-%s-8-ledger" % lang)
	screen._close()
	await wait(1.4)
	capture("NE-562-%s-9-old-k" % lang)
	var flags := {}
	for flag in [&"appraisal_watch", &"appraisal_camera", &"appraisal_ring", station.data.done_flag()]:
		flags[flag] = GameState.get_flag(flag)
	print("MINIGAME %s %s" % [MINIGAME, flags])
	if flags[&"appraisal_watch"] != "taken" or flags[&"appraisal_camera"] != "taken" or flags[&"appraisal_ring"] != "returned" or not flags[station.data.done_flag()]:
		failures += 1
		push_error("[MinigameScenario] 結果旗標不對：%s" % flags)
	await finish()


## 客人回完話：跳過等待，等下一位入座。
func _next(screen: AppraisalScreen) -> void:
	while screen.phase != AppraisalScreen.Phase.REACT:
		await get_tree().process_frame
	await wait(AppraisalScreen.REACT_MIN + 0.05)
	screen._enter(AppraisalScreen.Phase.LEAVE)
	await wait(AppraisalScreen.LEAVE_SECONDS + AppraisalScreen.ARRIVE_SECONDS + 0.2)
