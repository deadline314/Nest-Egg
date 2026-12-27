class_name SoundReelScenario
extends "res://tools/scenarios/combat_reel_scenario.gd"
## 給試聽頁配畫面的短片（NE-576）：受傷、子彈打中四種鐵、打倒六種敵人、撿起各類東西、熱刃與鞭子揮空和打中。
##   python tools/remote_run.py movie --scenario=sound_reel --sound-log --parts=hurt,metal --seconds=40
## --parts=plate 是穿護甲的人打穿前後的對照，不在預設的六段裡。
## 每一段開始時印 REEL <名稱> <第幾格>，剪片與對聲音都用這個格數。

const FIXTURE := "res://art/environment/props/%s.png"
## 打鐵那一段：薄鐵皮、厚鋼、空心桶、鐵鍊柵欄。圖、畫多高（像素）。
const METALS := {"thin": ["vending_machine", 54.0], "thick": ["container_back", 60.0], "hollow": ["barrels", 34.0], "fence": ["fence", 46.0]}
const KILLS := {"cloth": ["grunt", 0.0], "armor": ["collector_heavy", 0.0], "machine": ["custodian", 0.0], "dog": ["shock_hound", 0.0], "flying": ["drone", 46.0], "boss": ["ch1_inspector", 0.0]}


func run() -> void:
	_read_arguments()
	var parts: PackedStringArray = ["hurt", "metal", "kill", "pickup", "blade", "whip"]
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--parts="):
			parts = argument.trim_prefix("--parts=").split(",", false)
	seed(576)
	await _open()
	for actor in get_tree().get_nodes_in_group(NpcActor.GROUP):
		(actor as Node2D).visible = false  # 不刪掉，街上的事件還要找得到人
		actor.process_mode = Node.PROCESS_MODE_DISABLED
	level.child_entered_tree.connect(_hide_prompt)
	for vent in find_children("*", "SteamValve", true, false):  # 蒸汽會擋住畫面，也會燙到她
		(vent as Node2D).visible = false
		vent.process_mode = Node.PROCESS_MODE_DISABLED
	for part in parts:
		await clear_enemies()
		await _stand()
		await wait(0.6)
		_mark(part)
		match part:
			"hurt": await _hurt()
			"metal": await _metal()
			"kill": await _kill()
			"pickup": await _pick_up()
			"plate": await _plate()
			"blade", "whip": await _swing("melee_" + part, 26.0 if part == "blade" else 64.0)
			_: push_error("[SoundReel] 沒有這一段：%s" % part)
	_mark("end")
	await finish()


func _mark(name: String) -> void:
	print("REEL %s %d" % [name, Engine.get_frames_drawn()])


## 輕傷四下、重傷三下，最後一下掉進危險區。
func _hurt() -> void:
	player.health.setup(12, 0.0)
	for amount: int in [1, 1, 1, 1, 2, 2, 2]:
		var info := DamageInfo.create(amount, Combat.Team.ENEMY, &"sound_reel", Vector2(-120.0, 0.0))
		info.is_projectile = true
		info.origin = player.global_position + Vector2(48.0, -22.0)
		player.hurtbox.receive(info)
		await wait(0.8 if amount == 1 else 1.1)
	player.health.setup(999, 0.0)
	await wait(0.6)


func _metal() -> void:
	_take("pistol")
	for kind: String in METALS:
		var target := MaterialDummy.new()
		target.setup(&"metal")
		target.position = Vector2(_x + 6.5 * TILE, _floor)
		level._entities.add_child(target)
		target.self_modulate.a = 0.0
		target.add_child(_picture(METALS[kind][0], METALS[kind][1]))
		await settle(4)
		AimInput._last_stick_dir = (target.hurtbox.center() - player.aim_origin()).normalized()
		_mark("metal_" + kind)
		for i in 4:
			_hold(&"shoot", true)
			await wait(0.08)
			_hold(&"shoot", false)
			await wait(0.5)
		await wait(0.3)
		target.queue_free()


func _kill() -> void:
	_take("pistol")
	for kind: String in KILLS:
		var foe := spawn_enemy("res://data/enemies/%s.tres" % KILLS[kind][0], _x / TILE + 6.0, _floor - float(KILLS[kind][1]))
		foe.facing = -1
		await settle(8)
		foe.set_physics_process(false)
		foe.health.setup(1, 0.0)
		AimInput._last_stick_dir = (foe._center() - player.aim_origin()).normalized()
		await wait(0.4)
		foe.set_physics_process(true)
		_mark("kill_" + kind)
		var fatal := DamageInfo.create(50, Combat.Team.PLAYER, &"sound_reel", Vector2(120.0, 0.0))
		fatal.is_projectile = true
		fatal.bypass_guard = true
		fatal.origin = player.aim_origin()
		_hold(&"shoot", true)
		await wait(0.1)
		_hold(&"shoot", false)
		if is_instance_valid(foe) and not foe.is_dying():
			foe.hurtbox.receive(fatal)
		if is_instance_valid(foe) and foe.rig != null:
			print("REEL fall_%s %.3f" % [kind, foe.rig.fall_time()])
		await wait(2.1)
		await clear_enemies()


## 穿護甲的人：還沒打穿和已經打穿（剩四成血），各打四槍、砍三刀。
func _plate() -> void:
	if DisplayServer.get_name() == "headless":
		Enemy.activation_culling_enabled = false  # 沒有畫面時不會有敵人醒來
	for stage: String in ["whole", "open"]:
		for tool: String in ["pistol", "melee/melee_blade"]:
			_take(tool)
			var blade := tool.begins_with("melee")
			var foe := spawn_enemy("res://data/enemies/ch1_inspector.tres", (player.global_position.x + (26.0 if blade else 96.0)) / TILE, _floor)
			foe.facing = -1
			foe.health.setup(9999, 0.0)
			await settle(8)
			foe.set_physics_process(false)
			if stage == "open":
				foe.health.current = 3999
			AimInput._last_stick_dir = (foe.rig.bone(&"chest").global_position - player.aim_origin()).normalized()
			await wait(0.4)
			_mark("plate_%s_%s" % [stage, "blade" if blade else "gun"])
			for i in 3 if blade else 4:
				if blade:
					await _strike("plate_cut", 0.6)
					continue
				_hold(&"shoot", true)
				await wait(0.08)
				_hold(&"shoot", false)
				await wait(0.5)
			await wait(0.4)
			await clear_enemies()


func _pick_up() -> void:
	_take("rifle")
	player.health.setup(20, 0.0)
	player.health.current = 4
	var medicine := ConsumablePickup.new()
	medicine.configure(load("res://data/consumables/med_injector.tres") as ConsumableData)
	var cell := ConsumablePickup.new()
	cell.configure(load("res://data/consumables/shield_cell.tres") as ConsumableData)
	var gun := WeaponPickup.new()
	gun.configure(load("res://data/weapons/spread.tres") as WeaponData)
	var paper := CollectiblePickup.new()
	paper.configure(load("res://data/story_items/doc_shift_note.tres") as StoryItemData)
	var things := {"money": CreditPickup.new(), "money2": CreditPickup.new(), "ammo": AmmoPickup.new(), "medicine": medicine, "iron": gun, "electronic": cell, "repair": HealthPickup.new(), "paper": paper}
	var from := player.global_position.x
	var step := 0
	for kind: String in things:
		step += 1
		var thing: Pickup = things[kind]
		thing.position = Vector2(from + 34.0 * step, _floor - 6.0)
		level._entities.add_child(thing)
	await wait(0.4)
	Input.action_press(&"move_right", 0.35)  # 慢慢走，一樣一樣分得開
	var names := things.keys()
	var at := 0
	while at < names.size() and player.global_position.x < from + 34.0 * (names.size() + 2):
		await get_tree().physics_frame
		if player.global_position.x >= from + 34.0 * (at + 1) - 10.0:
			var thing: Variant = things[names[at]]
			if is_instance_valid(thing) and not (thing as Pickup)._collection_finished:
				(thing as Pickup).complete_collection()
			_mark("pick_" + str(names[at]))
			at += 1
	_hold(&"move_right", false)
	player.health.setup(999, 0.0)
	await wait(0.8)


## 拿著、揮空三下、打中穿衣服的人、打中鐵櫃、收起來。
func _swing(id: String, reach: float) -> void:
	_take("melee/" + id)
	_mark(id + "_held")
	await wait(0.9)
	for i in 3:
		await _strike(id + "_air", 0.55)
	await wait(0.4)
	var man := spawn_enemy("res://data/enemies/grunt.tres", (player.global_position.x + reach) / TILE, _floor)
	man.facing = -1
	man.health.setup(9999, 0.0)
	await settle(6)
	man.set_physics_process(false)
	for i in 2:
		await _strike(id + "_cloth", 0.65)
	man.queue_free()
	await wait(0.3)
	var target := MaterialDummy.new()
	target.setup(&"metal")
	target.position = Vector2(player.global_position.x + reach, _floor)
	level._entities.add_child(target)
	target.self_modulate.a = 0.0
	target.add_child(_picture("vending_machine", 54.0))
	await settle(3)
	for i in 2:
		await _strike(id + "_metal", 0.65)
	target.queue_free()
	await wait(0.3)
	_mark(id + "_away")
	_take("pistol")
	await wait(0.9)


func _picture(name: String, height: float) -> Sprite2D:
	var body := Sprite2D.new()
	body.texture = load(FIXTURE % name)
	body.scale = Vector2.ONE * height / body.texture.get_height()
	body.position.y = -height * 0.5
	return body


func _strike(mark: String, seconds: float) -> void:
	_mark(mark)
	_hold(&"melee", true)
	await wait(0.08)
	_hold(&"melee", false)
	await wait(seconds)


func _take(id: String) -> void:
	player.loadout.select(player.loadout.equip(load("res://data/weapons/%s.tres" % id) as WeaponData))
	player.loadout.refill_all()
	AimInput._last_stick_dir = Vector2.RIGHT
