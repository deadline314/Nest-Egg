class_name ShopCounterScenario
extends ScenarioBase
## 當舖的櫃台（NE-614）：買一支針、當掉、贖回，看右邊換槍口，再看左邊的帳本。照玩家真的按的鍵走。
## --only=trade,mat,arms,ledger 只看那幾段（arms：身上的零件和每一把武器攤開的樣子）；--gun=<武器 id> 換手上那把。

const SHOP := "ch1_pawnshop"

var _counter: ShopCounter


func run() -> void:
	Story.auto_skip = true
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in [&"ch1_prologue_exit", RecorderLoop.RETURNED]:
		GameState.set_flag(flag, true)
	var data := (load("res://data/levels/%s.tres" % SHOP) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	level = Level.new()
	level.configure(data)
	add_child(level)
	await settle(30)
	player = level.player
	var station: ShopStation = level.find_children("*", "ShopStation", true, false)[0]
	player.global_position.x = station.global_position.x - 10.0
	snap_camera()
	Progression.add_credits(420)
	Progression.parts.scrap = 14
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--gun="):
			var weapon := load("res://data/weapons/%s.tres" % argument.get_slice("=", 1)) as WeaponData
			player.loadout.equip(weapon)
	await wait(TITLE_CARD_TIME)
	await _tap(&"interact")
	_counter = station._counter
	await wait(1.5)
	await capture("open")
	if _wants("trade"):
		await _trade()
	if _wants("mat"):
		await _mat()
	if _wants("arms"):
		await _arms()
	if _wants("ledger"):
		await _tap(&"inventory_prev_tab")
		await wait(1.2)
		if _counter.cell != ShopCounter.Cell.LEDGER:
			await _tap(&"inventory_prev_tab")
			await wait(1.2)
		await capture("ledger")
	await _tap(&"ui_cancel")
	await wait(1.3)
	await capture("closed")
	await finish()


func _trade() -> void:
	await _film(&"ui_accept", "buy")
	await _tap(&"ui_down")
	await wait(0.7)
	await capture("mine")
	await _film(&"ui_accept", "pawn")
	if not _counter._at.begins_with("redeem"):   # 她還有別支：往上走到票那邊
		await _tap(&"ui_up")
		await _tap(&"ui_right")
		await _tap(&"ui_right")
	await wait(0.7)
	await capture("ticket")
	await _film(&"ui_accept", "redeem")
	await wait(0.6)


func _mat() -> void:
	await _tap(&"inventory_next_tab")
	await wait(1.3)
	await capture("mat")
	for i in 4:
		if _counter.page._slot == &"muzzle":
			break
		await _tap(&"ui_right")
		await wait(0.35)
	await capture("mat_muzzle")
	await _tap(&"ui_accept")
	await wait(0.9)
	await capture("mat_close")
	await _tap(&"ui_down")
	await wait(0.4)
	await _tap(&"ui_accept")
	await wait(1.0)
	await capture("mat_fitted")
	await _tap(&"ui_cancel")
	await wait(1.0)
	await capture("mat_after")


func _arms() -> void:
	if _counter.cell != ShopCounter.Cell.MODS:
		await _tap(&"inventory_next_tab")
		await wait(1.3)
	await _tap(&"ui_up")
	await wait(0.6)
	await capture("body")
	await _tap(&"ui_accept")
	await wait(0.9)
	await capture("body_close")
	await _tap(&"ui_cancel")
	await wait(0.9)
	await _tap(&"ui_right")
	await wait(0.6)
	await capture("back")
	for ability: CyberAbilityData in Progression.ability_catalog():   # 裝了哪個能力，盒子的燈就是哪個顏色
		Progression.add_credits(ability.unlock_cost)
		Progression.unlock_ability(ability)
		Progression.equip_ability(ability.id)
		_counter.page.refresh()
		await wait(0.4)
		await capture("back_" + ability.id)
	await _tap(&"ui_down")
	await wait(0.6)
	for id: String in ["spread", "smg", "rifle", "railgun", "laser", "launcher", "melee/melee_blade", "melee/melee_dagger", "melee/melee_glaive", "melee/melee_maul", "melee/melee_whip"]:
		var path := "res://data/weapons/%s.tres" % id
		if not ResourceLoader.exists(path):
			continue
		player.loadout.equip(load(path) as WeaponData)
		_counter.page._weapon = null   # 頁面記著上一把，清掉才會照手上這把擺
		_counter.page._slot = &""
		_counter.page.refresh()
		_counter.page._side(false)
		await wait(0.7)
		await capture("arm_" + id.get_file())


## 按一下，拍手從碰到、握住、推過去到放開。
func _film(action: StringName, name_of: String) -> void:
	await _tap(action)
	for i in 6:
		await capture("%s_%d" % [name_of, i])
		await wait(0.12)
	await wait(0.4)


func _wants(part: String) -> bool:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			return part in argument.get_slice("=", 1).split(",")
	return true


func _tap(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame
