class_name PartShowScenario
extends PartTrialScenario
## 霰彈槍的零件各演一次（NE-641），每一段開頭印 PART <零件> <影格>，方便剪開。龍息口另有 part_trial。
## 鏡頭拉近、固定不動，每一段都站回同一個地方。
## 用法：python tools/remote_run.py movie --scenario=part_show --seconds=55

const VIEW := 3.0
const HOP_VIEW := 1.7

var _camera: Camera2D


func run() -> void:
	_at = "ch1_street:123:48"
	setup_stage()
	await _enter()
	Progression.reset_run()
	Progression.add_credits(9000)
	PartShop.add_materials(99, 9)
	player.loadout.select(player.loadout.equip(load("res://data/weapons/spread.tres") as WeaponData))
	_camera = Camera2D.new()
	level.add_child(_camera)
	_frame(VIEW, 46.0)
	_camera.make_current()
	await wait(0.6)
	print("REEL start %d" % Engine.get_process_frames())
	await _fade(0.0)

	await _mark("choke")
	for with: bool in [false, true]:
		if with: _wear(&"spread_choke", 1)
		_note.text = "收束口：遠一點也打得到" if with else "原本的槍，九格遠"
		await _one("grunt", 9.0, 0.7)
	await _mark("fork")
	_wear(&"spread_fork", 2)
	_note.text = "電叉口二級：機器停住，電跳到旁邊那台"
	var beside := _put("pump_inspector", 8.0)
	await _one("pump_inspector", 5.0, 1.6)
	beside.queue_free()
	_note.text = "電叉口：人只閃一下"
	await _one("grunt", 5.0, 1.0)
	_strip(&"muzzle")

	await _mark("slug")
	_note.text = "重彈機：本來就有，按住再放開"
	var a := _put("grunt", 5.0)
	a.health.setup(4, 0.0)
	await wait(0.3)
	AimInput._last_stick_dir = Vector2.RIGHT
	Input.action_press(&"shoot")
	await wait(1.0)
	Input.action_release(&"shoot")
	await wait(1.2)

	await _mark("long_tube")
	_wear(&"spread_long_tube", 2)
	_note.text = "長彈倉二級：裝到一半也能開槍"
	player.loadout.set_ammo(player.loadout.active_slot, 0, 24)
	player.loadout.start_reload()
	a = _put("grunt", 5.0)
	await wait(1.3)
	await _shoot(a)
	await wait(0.9)
	a.queue_free()
	_note.text = "長彈倉：一發一發推進去"
	player.loadout.set_ammo(player.loadout.active_slot, 0, 24)
	player.loadout.start_reload()
	await wait(2.6)
	_strip(&"magazine")

	await _mark("recoil")
	_wear(&"spread_recoil", 1)
	_note.text = "反衝托：站著開槍，簧壓一下再彈回"
	a = _put("grunt", 5.0)
	await wait(0.4)
	for i in 2:
		await _shoot(a)
		await wait(0.7)
	a.queue_free()
	_frame(HOP_VIEW, 88.0)
	for level_shown: int in [1, 3]:
		await _stand()
		_wear(&"spread_recoil", level_shown)
		_note.text = "反衝托%s：跳起來往下開槍" % ("三級，推兩次" if level_shown == 3 else "")
		await _hop(2 if level_shown == 3 else 1)
	_strip(&"stock")

	await _mark("sawn")
	_wear(&"spread_sawn", 2)
	_note.text = "鋸掉的托二級：衝刺不會中斷換彈"
	player.loadout.set_ammo(player.loadout.active_slot, 0, 24)
	player.loadout.start_reload()
	await wait(0.4)
	Input.action_press(&"dash")
	await wait(0.1)
	Input.action_release(&"dash")
	await wait(1.6)
	await _stand()
	_note.text = "鋸掉的托：散得比較開"
	await _one("grunt", 4.0, 1.0)
	_strip(&"stock")

	await _mark("dump")
	_wear(&"spread_dump", 1)
	_note.text = "連放機：按住再放開，剩下的一次打完"
	player.loadout.set_ammo(player.loadout.active_slot, 6, 24)
	a = _put("grunt", 4.0)
	await wait(0.4)
	Input.action_press(&"shoot")
	await wait(1.1)
	Input.action_release(&"shoot")
	await wait(2.4)
	await _fade(1.0)
	print("REEL end %d" % Engine.get_process_frames())
	AimInput.set_virtual_gamepad(player, false)
	await finish()


func _frame(zoom: float, height: float) -> void:
	_camera.zoom = Vector2.ONE * zoom
	_camera.global_position = Vector2(_x + 56.0, _floor - height)


func _mark(part: String) -> void:
	_frame(VIEW, 46.0)
	await clear_enemies()
	Fx.marks().clear()
	await _stand()
	player.loadout.refill_all()
	AimInput._last_stick_dir = Vector2.RIGHT
	_note.text = ""
	await wait(0.4)
	print("PART %s %d" % [part, Engine.get_process_frames()])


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
