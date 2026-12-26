class_name ShoulderCarryScenario
extends ScenarioBase
## 把人扛在肩上的近照（NE-638、NE-559）：灰道的六個人和後巷扛著凜的那一種，各停在走路的不同時候，放大看手和前後順序。
## 用法：godot res://tools/screenshot.tscn -- --out=<資料夾> --scenario=shoulder_carry [--tag=名稱]  → shoulder-carry-<名稱>.png

const ZOOM := 9.0
const APART := 30.0
const SHOTS := 3


func run() -> void:
	var tag := "now"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tag="):
			tag = arg.trim_prefix("--tag=")
	get_window().content_scale_size = get_window().size
	RenderingServer.set_default_clear_color(Color(0.42, 0.44, 0.48))
	var camera := Camera2D.new()
	camera.zoom = Vector2.ONE * ZOOM
	camera.position = Vector2(APART * 3.0, -38.0)
	add_child(camera)
	camera.make_current()
	var pairs: Array[Dictionary] = []
	for i in GrayPassage.PEOPLE.size() + 1:
		pairs.append(_pair("" if i == GrayPassage.PEOPLE.size() else GrayPassage.PEOPLE[i], i))
	for shot in SHOTS:
		for frame in 17:
			for pair in pairs:
				var porter: HaulPorter = pair["porter"]
				var rider: CharacterRig = pair["rider"]
				var input: RigInput = pair["input"]
				input.action_t = fposmod(input.action_t + 1.0 / 60.0 / GrayPassage.STEP, 1.0)
				rider.animate(1.0 / 60.0, input)
				rider.global_position += porter.shoulder() - rider.bone(&"hip").global_position
			await get_tree().process_frame
		capture("shoulder-carry-%s-%d" % [tag, shot])
	await finish()


func _pair(person: String, at: int) -> Dictionary:
	var porter := HaulPorter.new()
	porter.z_index = WorldLayers.level_actor_z(at * 3 + 2)
	add_child(porter)
	porter.setup(GrayPassage.COAT, {})
	porter.actor.position = Vector2(at * APART, 0.0)
	porter.has_whistle = false
	porter.reachable(false)
	porter.face(-1)
	porter.take(&"carry" if person.is_empty() else &"bear", 0.0)
	porter.walking(true)
	porter.actor.warm_up(at * 0.21)
	var rider := CharacterRig.new()
	add_child(rider)
	rider.setup("rin" if person.is_empty() else person)
	rider.z_index = porter.z_index - WorldLayers.CHARACTER_SPAN
	var input := RigInput.new()
	input.facing = 1
	input.on_floor = false
	input.action = GrayPassage.HANG
	return {"porter": porter, "rider": rider, "input": input}
