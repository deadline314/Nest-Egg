class_name RinLowScenario
extends ScenarioBase
## 凜的低姿勢（NE-661）：空手蹲、持槍單膝跪，真的用按鍵操作。
## 先拍蹲下、起身、跪下、邊跪邊開槍、站起來的連續畫面（每 0.04 秒一張），再把衣服的每一級破損各拍一張蹲、一張跪。
## 用法：screenshot.tscn -- --out=<資料夾> --scenario=rin_low

const MAX_HEALTH := 6
const ZOOM := 5.0
const FILM_STEP := 0.04

var _camera: Camera2D


func run() -> void:
	var original := preload("res://tools/scenarios/ui_clutter_scenario.gd").isolate_settings("user://ui-audit-settings.cfg")
	await open_arena("res://data/lighting/transfer.tres", 20.0)
	player.health.setup(MAX_HEALTH, 0.0)
	var lamp := LightKit.create_point_light(Color(1.0, 0.92, 0.8), 190.0, 1.6, false)
	lamp.global_position = player.global_position + Vector2(-26, -64)
	level.add_child(lamp)
	_camera = Camera2D.new()
	_camera.zoom = Vector2.ONE * ZOOM
	_camera.global_position = player.global_position + Vector2(0.0, -26.0)
	add_child(_camera)
	_camera.make_current()
	var rifle := load("res://data/weapons/rifle.tres") as WeaponData
	AimInput.set_virtual_gamepad(player, true)
	AimInput.restore_direction(Vector2.RIGHT)
	for gun: WeaponData in [null, rifle]:
		var low := "squat" if gun == null else "kneel"
		player.loadout.reset(gun)
		await wait(0.6)
		Input.action_press(&"move_down")
		await _film(low + "_down", 9)
		await wait(0.5)
		if gun != null:
			Input.action_press(&"shoot")
			await _film("kneel_fire", 8)
			Input.action_release(&"shoot")
			await wait(0.3)
		Input.action_release(&"move_down")
		await _film(low + "_up", 9)
	var spot := player.global_position
	Input.action_press(&"move_down")
	for level_of_damage in MAX_HEALTH:
		if level_of_damage > 0:
			var info := DamageInfo.create(1, Combat.Team.ENEMY, &"test")
			info.ignore_invulnerability = true
			player.health.take_damage(info)
			await wait(1.0)
			player.global_position = spot  # 挨打會被推開，回到鏡頭前再拍
		for gun: WeaponData in [null, rifle]:
			player.loadout.reset(gun)
			await wait(0.7)
			var worn := player._visual.rig.active_pose_parts()
			var wanted: StringName = &"crouch" if gun == null else &"kneel"
			if worn != wanted:
				failures += 1
				push_error("[RinLowScenario] 破損 %d：該換上 %s 的腿，現在是「%s」" % [level_of_damage, wanted, worn])
			capture("rin_low_torn%d_%s" % [level_of_damage, wanted])
	Input.action_release(&"move_down")
	AimInput.set_virtual_gamepad(player, false)
	Settings.use_storage(original)
	await finish()


func _film(title: String, frames: int) -> void:
	for i in frames:
		capture("rin_low_%s_%02d" % [title, i])
		await wait(FILM_STEP)
