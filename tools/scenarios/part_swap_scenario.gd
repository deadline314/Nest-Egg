class_name PartSwapScenario
extends PartShowScenario
## 換零件的動作（NE-641）：每個位置各拆裝一次、連續換、換到一半開槍、一次換四個。每段開頭印 PART <名稱> <影格>。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<資料夾> --scenario=part_swap [--view=6] [--only=stock]（只拍一個位置：換上、換另一個、換到一半開槍）

const EACH := 0.95
const EACH_ALONE := 2.7

var _view := 6.0
var _only := &""


func run() -> void:
	_at = "ch1_street:123:48"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--view="): _view = float(a.trim_prefix("--view="))
		if a.begins_with("--only="): _only = StringName(a.trim_prefix("--only="))
	setup_stage()
	await _enter()
	Progression.reset_run()
	player.loadout.select(player.loadout.equip(load("res://data/weapons/spread.tres") as WeaponData))
	for slot in PartData.GUN_SLOTS:
		for part in PartCatalog.for_slot(&"spread", slot):
			PartShop.grant(part.id)
		PartShop.fit(&"spread", slot, &"")
	_camera = Camera2D.new()
	level.add_child(_camera)
	_close_up()
	_camera.make_current()
	await wait(1.0)
	print("REEL start %d" % Engine.get_process_frames())
	await _fade(0.0)
	for step: Array in [
		[&"muzzle", &"spread_choke", "槍口：旋上去"], [&"muzzle", &"spread_dragon", "收束口換龍息口"], [&"muzzle", &"spread_fork", "電叉口：套上去"],
		[&"muzzle", &"", "拆下來，裝回原本的"], [&"magazine", &"spread_long_tube", "長彈倉：旋在管子前面"], [&"action", &"spread_dump", "槍機：從上面壓進去"],
		[&"stock", &"spread_recoil", "槍托：滑進去"], [&"stock", &"spread_sawn", "反衝托換鋸掉的托"],
	]:
		if _only != &"" and step[0] != _only:
			continue
		await _mark(String(step[1]) if step[1] != &"" else "off")
		_note.text = step[2]
		PartShop.fit(&"spread", step[0], step[1])
		await wait(EACH if _only == &"" else EACH_ALONE)
	if _only != &"":
		await _fire_midway(_only, PartCatalog.for_slot(&"spread", _only)[0].id)
		await _mark("reload")
		_note.text = "裝子彈"
		player.loadout.set_ammo(player.loadout.active_slot, 0, 24)
		player.loadout.start_reload()
		await wait(3.0)
		await _finish_reel()
		return
	await _mark("quick")
	_note.text = "連續換：從眼前這一個接下去"
	for id: StringName in [&"spread_choke", &"spread_dragon", &"spread_fork", &"spread_choke", &"spread_dragon"]:
		PartShop.fit(&"spread", &"muzzle", id)
		await wait(0.22)
	await wait(0.8)
	await _fire_midway(&"muzzle", &"spread_choke")
	await _mark("all")
	_note.text = "一次換四個位置"
	for slot in PartData.GUN_SLOTS:
		PartShop.fit(&"spread", slot, &"")
	await wait(1.8)
	await _finish_reel()


func _fire_midway(slot: StringName, id: StringName) -> void:
	await _mark("fire")
	_note.text = "換到一半開槍：照樣打得出去"
	PartShop.fit(&"spread", slot, id)
	await wait(PartSwap.hands_of(slot).get("time", PartSwap.TIME) * 0.42)
	Input.action_press(&"shoot")
	await wait(0.1)
	Input.action_release(&"shoot")
	await wait(1.0)


func _finish_reel() -> void:
	await _fade(1.0)
	print("REEL end %d" % Engine.get_process_frames())
	AimInput.set_virtual_gamepad(player, false)
	await finish()


func _mark(part: String) -> void:
	await super(part)
	_close_up()
	await wait(0.2)


func _close_up() -> void:
	_frame(_view, 34.0)
	_camera.global_position.x = _x + 10.0
