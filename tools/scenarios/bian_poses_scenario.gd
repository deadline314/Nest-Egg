class_name BianPosesScenario
extends ScenarioBase
## 必安在後巷裡站著、撐傘、扛著人、蹲下，兩套衣服各拍一張拉近的圖。

const ZOOM := 3.0
const SHOTS := [["stand", "bian"], ["over", "bian"], ["carry", "bian"], ["give", "bian"], ["shield", "bian"], ["broken", "bian"],
	["stand", "bian_uncoated"], ["carry", "bian_uncoated"], ["give", "bian_uncoated"]]


func run() -> void:
	Story.auto_skip = true
	GameState.start_new_run(GameState.difficulties[1])
	var data := (load("res://data/levels/ch5_basement_stair.tres") as LevelData).duplicate()
	data.intro_scene = &""
	data.show_chapter_card = false
	level = Level.new()
	level.configure(data)
	add_child(level)
	await settle(40)
	player = level.player
	player.health.setup(999, 0.0)
	level.hud.visible = false
	for prompt in level.find_children("*", "", true, false):
		if prompt is WorldPrompt:
			prompt.hide()
	await clear_enemies()
	for haul in level.find_children("*", "HaulEncounter", true, false):
		haul.free()
	await wait(1.0)
	var ground := player.global_position
	var camera := Camera2D.new()
	level.add_child(camera)
	camera.zoom = Vector2.ONE * ZOOM
	if "--walk" in OS.get_cmdline_user_args():
		await _walk(ground, camera)
		await finish()
		return
	for shot: Array in SHOTS:
		var porter := HaulPorter.new()
		level.add_child(porter)
		if not porter.setup(shot[1], {}):
			failures += 1
			continue
		porter.global_position = ground + Vector2(70, 0)
		porter.z_index = WorldLayers.level_actor_z(6)
		porter.show_lantern(1.0)
		if shot[0] == "broken":
			porter.break_umbrella(true)
		porter.take(&"over" if shot[0] == "broken" else StringName(shot[0]), 0.1)
		var carrying: bool = shot[0] == "carry"
		player.visible = carrying
		player.set_physics_process(not carrying)
		for i in 90:
			if carrying:
				player.shouldered = 1
				player.facing = -1
				player.velocity = Vector2.ZERO
				player.global_position = porter.shoulder() + HaulEncounter.HIP
				player.z_index = WorldLayers.level_actor_z(4)
			camera.make_current()
			camera.global_position = porter.global_position + Vector2(4, -46)
			camera.reset_smoothing()
			await get_tree().process_frame
		await capture("%s_%s" % [shot[1], shot[0]])
		camera.zoom = Vector2.ONE * 8.0
		for spot: Array in [["hand", porter.actor.hand_contact_global(&"front")], ["far", porter.actor.hand_contact_global(&"back")], ["feet", porter.global_position + Vector2(2, -14)], ["chest", porter.global_position + Vector2(0, -52)]]:
			camera.global_position = spot[1]
			await settle(2)
			await capture("%s_%s_%s" % [shot[1], shot[0], spot[0]])
		camera.zoom = Vector2.ONE * ZOOM
		player.shouldered = 0
		porter.queue_free()
	await finish()


func _walk(ground: Vector2, camera: Camera2D) -> void:
	for leg: Array in [["over", "bian"], ["carry", "bian"], ["stand", "bian_uncoated"], ["carry", "bian_uncoated"]]:
		var porter := HaulPorter.new()
		level.add_child(porter)
		porter.setup(leg[1], {})
		porter.global_position = ground + Vector2(20, 0)
		porter.z_index = WorldLayers.level_actor_z(6)
		porter.show_lantern(1.0)
		porter.take(StringName(leg[0]), 0.0)
		var carrying: bool = leg[0] == "carry"
		player.visible = carrying
		player.set_physics_process(not carrying)
		camera.make_current()
		var left := 4.0
		porter.walking(true)
		while left > 0.0:
			var delta := get_process_delta_time()
			left -= delta
			porter.actor.position.x += (52.0 if carrying else 42.0) * delta
			if carrying:
				player.shouldered = 1
				player.facing = -1
				player.velocity = Vector2.ZERO
				player.global_position = porter.shoulder() + HaulEncounter.HIP
				player.z_index = WorldLayers.level_actor_z(4)
			camera.global_position = porter.global_position + porter.actor.position + Vector2(4, -46)
			await get_tree().process_frame
		player.shouldered = 0
		porter.queue_free()
