class_name ClimbScenario
extends ScenarioBase
## 爬梯子（待看第 46 項）：當舖的梯子、地上的艙蓋、井底的爬梯，上去和下來。--only=ladder,shaft,hatch；連續影格每 0.1 秒一張。

const PLACES := {"ladder": ["ch1_pawnshop", "pawn_stairs"], "shaft": ["ch3_pump", "pump_shaft"], "hatch": ["ch3_mezzanine", "mezz_shaft"]}
const EVERY := 0.1


func run() -> void:
	for place: String in PLACES:
		var wanted := true
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--only="):
				wanted = place in argument.get_slice("=", 1).split(",")
		if wanted:
			await _film(place, PLACES[place][0], StringName(PLACES[place][1]))
	await finish()


func _film(place: String, id: String, portal_id: StringName) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var data := (load("res://data/levels/%s.tres" % id) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	data.outro_scene = &""
	if is_instance_valid(level):
		level.queue_free()
		await settle(4)
	level = Level.new()
	level.configure(data)
	add_child(level)
	await settle(30)
	player = level.player
	var portal: Portal
	for node in level.find_children("*", "", true, false):
		if node is Portal and (node as Portal).data.id == portal_id:
			portal = node
	player.global_position = portal.global_position + Vector2(26.0 * portal._shaft.act_side(), -2.0)
	snap_camera()
	await wait(TITLE_CARD_TIME)
	for way: String in ["go", "come"]:
		var act: DoorAct = DoorAct.start(portal._shaft, player, true, Callable()) if way == "go" else portal._shaft.arrive(player)
		var shot := 0
		var next := 0.0
		var time := 0.0
		while is_instance_valid(act) and not act.is_queued_for_deletion() and time < 6.0:
			if time >= next:
				next += EVERY
				await capture("%s_%s_%02d" % [place, way, shot])
				print("[Climb] %s_%s_%02d %s" % [place, way, shot, portal.get_global_transform_with_canvas().origin])   # 拼連續影格時照這個裁
				shot += 1
			await get_tree().physics_frame
			time += get_physics_process_delta_time()
		await wait(0.6)
