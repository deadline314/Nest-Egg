class_name PartShowScenario
extends PartTrialScenario
## 其他六個霰彈槍零件各演一次（NE-641）：收束口、電叉口、重彈機、長彈倉、反衝托、鋸掉的托。
## 用法：python tools/remote_run.py movie --scenario=part_show --seconds=40


func run() -> void:
	setup_stage()
	await _enter()
	Progression.reset_run()
	Progression.add_credits(9000)
	PartShop.add_materials(99, 9)
	player.loadout.select(player.loadout.equip(load("res://data/weapons/spread.tres") as WeaponData))
	await wait(0.6)
	print("REEL start %d" % Engine.get_process_frames())
	await _fade(0.0)

	for with: bool in [false, true]:
		if with: _wear(&"spread_choke", 1)
		_note.text = "收束口：遠一點也打得到" if with else "原本的槍，九格遠"
		await _one("grunt", 9.0, 0.7)
	_wear(&"spread_fork", 2)
	_note.text = "電叉口二級：機器停住，電跳到旁邊那台"
	var beside := _put("pump_inspector", 8.0)
	await _one("pump_inspector", 5.0, 1.6)
	beside.queue_free()
	_note.text = "電叉口：人只閃一下"
	await _one("grunt", 5.0, 1.0)
	_strip(&"muzzle")

	_note.text = "重彈機：本來就有，按住再放開"
	var a := _put("grunt", 5.0)
	a.health.setup(4, 0.0)
	await wait(0.3)
	AimInput._last_stick_dir = Vector2.RIGHT
	Input.action_press(&"shoot")
	await wait(1.0)
	Input.action_release(&"shoot")
	await wait(1.2)

	_wear(&"spread_long_tube", 2)
	_note.text = "長彈倉二級：裝到一半也能開槍"
	player.loadout.set_ammo(player.loadout.active_slot, 0, 24)
	player.loadout.start_reload()
	a = _put("grunt", 5.0)
	await wait(1.5)
	await _shoot(a)
	await wait(0.6)
	a.queue_free()
	_strip(&"magazine")

	for level_shown: int in [1, 3]:
		_wear(&"spread_recoil", level_shown)
		_note.text = "反衝托%s：跳起來往下開槍" % ("三級，推兩次" if level_shown == 3 else "")
		await _hop(2 if level_shown == 3 else 1)
	_strip(&"stock")

	_wear(&"spread_sawn", 2)
	_note.text = "鋸掉的托二級：滑步時照樣換彈"
	player.loadout.set_ammo(player.loadout.active_slot, 0, 24)
	player.loadout.start_reload()
	await wait(0.4)
	Input.action_press(&"dash")
	await wait(0.1)
	Input.action_release(&"dash")
	await wait(1.6)
	await _fade(1.0)
	print("REEL end %d" % Engine.get_process_frames())
	AimInput.set_virtual_gamepad(player, false)
	await finish()


func _wear(id: StringName, level_wanted: int) -> void:
	if not Progression.parts.owns(id) and not PartShop.buy(id):
		PartShop.grant(id)
	while Progression.parts.level(id) < level_wanted and PartShop.upgrade(id):
		pass
	var part := PartCatalog.find(id)
	PartShop.fit(part.owner, part.slot, id)


func _strip(slot: StringName) -> void:
	PartShop.fit(&"spread", slot, &"")


func _one(id: String, tiles: float, after: float) -> void:
	var foe := _put(id, tiles)
	await wait(0.4)
	await _shoot(foe)
	await wait(after)
	foe.queue_free()


func _hop(shots: int) -> void:
	AimInput._last_stick_dir = Vector2.DOWN
	Input.action_press(&"jump")
	await wait(0.45)
	Input.action_release(&"jump")
	for i in shots:
		Input.action_press(&"shoot")
		await wait(0.06)
		Input.action_release(&"shoot")
		await wait(0.65)
	await wait(0.8)
	AimInput._last_stick_dir = Vector2.RIGHT
