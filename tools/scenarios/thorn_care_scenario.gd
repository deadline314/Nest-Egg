class_name ThornCareScenario
extends ThornFightScenario
## 看護來接棘的母親（NE-566、NE-567）：斷線之後從下來到進屋。--seat 只拍她坐在椅子裡（遊戲倍率、過場倍率，燈亮著和屋頂停電以後）；--read 近拍她被讀走一次、椅子滅一盞燈；
## 其餘照正式流程走完，每 --step= 秒拍一張；--close 換成過場倍率、跟著他們走；--refused 是棘自己拒絕復原的那一種。連續影片用引擎的 --write-movie 錄。

const CLOSE := 3.4
const LIMIT := 75.0


func _play() -> void:
	_boss.fsm.transition(&"released")  # 不讓他打人
	var care: ThornCare = (_boss as ThornBoss).chair.care
	player.global_position = Vector2(60.0 * TILE, 19.0 * TILE)
	level.hud.visible = false
	snap_camera()
	await wait(1.2)
	if "--seat" in OS.get_cmdline_user_args():
		await _look(care, "seat")
		care.forget()
		await _look(care, "seat_faded")
		(_boss as ThornBoss)._roof_goes_dark()
		await wait(2.0)
		await _look(care, "seat_dark")
		return
	if "--read" in OS.get_cmdline_user_args():
		var chair := (_boss as ThornBoss).chair
		var view := Camera2D.new()
		view.zoom = Vector2.ONE * CLOSE
		level.add_child(view)
		view.global_position = care.mother.global_position + Vector2(-4.0, -26.0)
		view.make_current()
		await wait(1.0)
		chair.read_once()
		await wait(2.5)
		return
	var step := 0.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--step="):
			step = float(arg.trim_prefix("--step="))
	Story.auto_skip = false
	care.ended(&"refused" if "--refused" in OS.get_cmdline_user_args() else &"cut_before")
	GameState.set_flag(ThornCare.RESOLVED)
	var near: Camera2D = null
	if "--close" in OS.get_cmdline_user_args():
		near = Camera2D.new()
		near.zoom = Vector2.ONE * CLOSE
		level.add_child(near)
		near.make_current()
	var clock := 0.0
	var shot := 0.0
	while clock < LIMIT and not GameState.has_flag(ThornCare.SEEN):
		await get_tree().physics_frame
		clock += get_physics_process_delta_time()
		if near != null and care.mother != null:
			near.global_position = care.mother.global_position + Vector2(-14.0, -26.0)
		if step > 0.0 and clock >= shot:
			shot += step
			await RenderingServer.frame_post_draw
			capture("care_%05.1f" % clock)
	await wait(1.5)


## 同一刻拍遊戲倍率與過場倍率，她在畫面中間；用自己的鏡頭，不和戰鬥的鏡頭搶。
func _look(care: ThornCare, label: String) -> void:
	var game := get_viewport().get_camera_2d()
	var camera := Camera2D.new()
	level.add_child(camera)
	camera.global_position = care.mother.global_position + Vector2(-4.0, -26.0)
	for shot: Array in [["", game.zoom], ["_close", Vector2.ONE * CLOSE]]:
		camera.zoom = shot[1]
		camera.make_current()
		camera.reset_smoothing()
		await settle(6)
		await RenderingServer.frame_post_draw
		capture(label + shot[0])
	game.make_current()
	camera.queue_free()
