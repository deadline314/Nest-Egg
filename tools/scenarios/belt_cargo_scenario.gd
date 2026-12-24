class_name BeltCargoScenario
extends ScenarioBase
## 夾在輸送帶上的病房單子（NE-613）：第四章廠房接線廊，實際按住「往右」追上去。拍追之前、撿到的那一刻，印出追了幾秒。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=belt_cargo

const LEVEL := "res://data/levels/ch4_factory_relay.tres"


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level._next_story_trigger = level._layout.story_triggers.size()
	var belt := get_tree().get_first_node_in_group(Conveyor.GROUP) as Conveyor
	print("BELT player=%.0f belt=%.0f..%.0f list=%.0f" % [player.global_position.x, belt.global_position.x, belt.global_position.x + belt.length, belt._cargo.global_position.x])
	Input.action_press(&"move_right")
	while player.global_position.x < belt.global_position.x + 24.0:
		await get_tree().physics_frame
	capture("NE-613-belt-chase")
	var seconds := 0.0
	while not StoryItems.owns(&"ch4_ward_list") and seconds < 20.0:
		await get_tree().physics_frame
		seconds += get_physics_process_delta_time()
	Input.action_release(&"move_right")
	await wait(1.2)
	capture("NE-613-belt-taken")
	print("BELT caught=%s after %.1f s at %.0f" % [StoryItems.owns(&"ch4_ward_list"), seconds, player.global_position.x])
	if not StoryItems.owns(&"ch4_ward_list"):
		failures += 1
		push_error("[BeltCargoScenario] 追了 20 秒還拿不到單子")
	await finish()
