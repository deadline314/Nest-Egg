class_name AreaFilmScenario
extends ScenarioBase
## 進場短片（NE-638）：從出入口第一次走進正式關卡，照玩家看到的演完，再交還操作往前走幾步。
##   --area=ch1_warehouse　--from=wh_street（從哪個出入口進來）　--reduced 打開「減少動態」　--skip=秒 到這一秒按跳過
##   --title 演完或跳過以後馬上存一張（地名和彈數）　--shots=秒,秒,… 各存一張圖　--survey=x,x,… 不演，只在這幾欄各拍一張拉遠的全景（擺位置用），--row= 換高度　--walk=秒 演完往右走多久
## 每個物理影格印一行 FILM_TRACE：秒、鏡頭 x y 倍率、第一件擺設的 x y 角度；
## 最後一行 FILM_RESULT 說演了幾秒、交還時鏡頭離平常的位置多遠、那一格跳了多少、玩家能不能動、有沒有受傷。
## 用法：godot res://tools/screenshot.tscn -- --out=<資料夾> --scenario=area_film --area=ch1_warehouse --from=wh_street

func run() -> void:
	var reduced := OS.get_cmdline_user_args().has("--reduced")
	Settings.use_storage("user://area_film_settings.cfg")  # 不改使用者自己的設定檔
	Settings.set_reduce_ui_motion(reduced)
	Settings.set_feel_scale("shake", 0.0 if reduced else 1.0)
	Story.auto_skip = true
	GameState.start_new_run(GameState.difficulties[1])
	GameState.pending_portal = StringName(_option("--from=", "wh_street"))
	var survey := _option("--survey=", "").split_floats(",", false)
	AreaFilm.enabled = survey.is_empty()
	level = Level.new()
	level.configure(load("res://data/levels/%s.tres" % _option("--area=", "ch1_warehouse")) as LevelData)
	add_child(level)
	await settle(3)
	player = level.player
	if not survey.is_empty():
		await _survey(survey)
	else:
		await _watch(reduced)
	Settings.set_reduce_ui_motion(false)
	await finish()


func _survey(columns: PackedFloat64Array) -> void:
	await settle(40)
	level.hud.visible = false
	level.camera.acquire_presentation_focus(self, level.camera.rest_point())
	for column in columns:
		level.camera.drive_presentation(self, Vector2(column * 16.0, float(_option("--row=", "42.75")) * 16.0), 0.72)
		await settle(12)
		await RenderingServer.frame_post_draw
		capture("survey_%d" % int(column))


func _watch(reduced: bool) -> void:
	var film := level.get_node_or_null(^"AreaFilm") as AreaFilm
	if film == null:
		failures += 1
		push_error("[AreaFilm] 沒有開始演")
		return
	var shots := _option("--shots=", "").split_floats(",", false)
	var skip := float(_option("--skip=", "-1"))
	var health := player.health.current
	var last := level.camera.get_screen_center_position()
	var played := 0.0
	while is_instance_valid(film) and not film._over:
		await get_tree().physics_frame
		if not is_instance_valid(film) or film._over:
			break
		played = film.time
		var lead: Node2D = film._movers[0]["node"] if not film._movers.is_empty() else level.player
		last = level.camera.get_screen_center_position()
		print("FILM_TRACE %.3f cam %.1f %.1f %.3f prop %.1f %.1f %.1f" % [played, last.x, last.y, level.camera._view_scale, lead.global_position.x, lead.global_position.y, rad_to_deg(lead.rotation)])
		if not shots.is_empty() and played >= shots[0]:
			shots.remove_at(0)
			await RenderingServer.frame_post_draw
			capture("film%s_%05.2f" % ["_reduced" if reduced else "", played])
		if skip >= 0.0 and played >= skip:
			var press := InputEventAction.new()
			press.action = &"ui_cancel"
			press.pressed = true
			Input.parse_input_event(press)
			skip = -1.0
	await settle(2)
	if OS.get_cmdline_user_args().has("--title"):   # 跳過以後地名還在，儀表也回來了：兩個不能疊
		await wait(0.5)
		capture("title")
	var jump := level.camera.get_screen_center_position().distance_to(last)
	var off := level.camera.get_screen_center_position().distance_to(level.camera.rest_point())
	await wait(0.8)
	var from := player.global_position.x
	Input.action_press(&"move_right")
	await wait(float(_option("--walk=", "0.9")))
	Input.action_release(&"move_right")
	print("FILM_RESULT seconds=%.2f handed_back_off_by=%.1f jump=%.1f moved=%.0f hurt=%d hud=%s seen=%s" % [
			played, off, jump, player.global_position.x - from, health - player.health.current, level.hud.visible, AreaFilm.seen(level.data.id)])
	if player.global_position.x - from < 8.0:
		failures += 1
		push_error("[AreaFilm] 演完之後玩家走不動")
	await wait(0.6)


func _option(flag: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(flag):
			return argument.trim_prefix(flag)
	return fallback
