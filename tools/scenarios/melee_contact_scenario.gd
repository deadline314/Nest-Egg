class_name MeleeContactScenario
extends ScenarioBase
## 命中回饋的位置（NE-268、NE-675）：每把近戰武器用真正的按鍵打每種敵人一下，放慢時間拍打中的那一格、後兩格，再拍 0.3 秒後身上留下的痕跡，鏡頭拉近。
## 火花、閃光要在武器碰到的地方，不在腰上或腳底，也不蓋住臉。開 --hurtboxes 可對照受擊範圍。
## 用法：godot res://tools/screenshot.tscn -- --out=/絕對路徑 --scenario=melee_contact [--blades=blade,dagger,glaive] [--foes=grunt,collector_heavy] [--hurtboxes]

const LIGHTING := "res://data/lighting/neutral.tres"
const REACH := {"dagger": 14.0, "glaive": 50.0, "whip": 48.0, "maul": 28.0}  ## 站幾像素外出手，沒寫是 24

var _camera: Camera2D


func run() -> void:
	var blades: PackedStringArray = ["blade", "dagger", "glaive"]
	var foes: PackedStringArray = ["grunt", "collector_heavy"]
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--blades="):
			blades = argument.trim_prefix("--blades=").split(",", false)
		elif argument.begins_with("--foes="):
			foes = argument.trim_prefix("--foes=").split(",", false)
	await open_arena(LIGHTING, 30.0)
	AimInput.set_virtual_gamepad(player, true)
	_camera = Camera2D.new()
	_camera.zoom = Vector2.ONE * 3.0
	level.add_child(_camera)
	_camera.make_current()
	Input.action_press(&"aim_right")
	for foe in foes:
		for blade in blades:
			await _strike(foe, blade)
	Input.action_release(&"aim_right")
	AimInput.set_virtual_gamepad(player, false)
	await finish()


func _strike(id: String, blade: String) -> void:
	await clear_enemies()
	player.loadout.select(player.loadout.equip(load("res://data/weapons/melee/melee_%s.tres" % blade) as WeaponData))
	place_player(30.0)
	var foe := spawn_enemy("res://data/enemies/%s.tres" % id, 30.0 + float(REACH.get(blade, 24.0)) / 16.0)
	foe.data = foe.data.duplicate()
	foe.data.detect_range = 0.0
	foe.data.attack_range = 0.0
	foe.data.move_speed = 0.0
	foe.contact.active = false  # 站得很近，不讓主角被身體撞開
	foe.facing = -1
	foe.health.setup(999, 0.0)
	_camera.global_position = foe.global_position + Vector2(-14.0, -30.0)
	_camera.reset_smoothing()
	await wait(0.6)
	Engine.time_scale = 0.1
	var hits: Array[Vector2] = []
	var on_hit := func(at: Vector2, _killed: bool) -> void: hits.append(at)
	EventBus.hit_confirmed.connect(on_hit)
	Input.action_press(&"melee")
	for i in 900:  # 放慢十倍時每格只走十分之一的時間
		await get_tree().physics_frame
		if not hits.is_empty():
			break
	Input.action_release(&"melee")
	await settle(2)
	capture("%s-%s-hit" % [id, blade])
	print("CONTACT %s %s at=%s screen=%s" % [id, blade, hits, get_viewport().get_canvas_transform() * hits[0] if not hits.is_empty() else Vector2.INF])
	await get_tree().physics_frame
	await get_tree().physics_frame
	await settle(1)
	capture("%s-%s-after" % [id, blade])
	Engine.time_scale = 1.0
	EventBus.hit_confirmed.disconnect(on_hit)
	await wait(0.3)
	capture("%s-%s-mark" % [id, blade])
	await wait(0.6)
