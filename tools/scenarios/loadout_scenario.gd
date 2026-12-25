extends ScenarioBase
## 三層選單（NE-639、NE-665）：身上 → 拆開 → 靠近槍口換零件 → 回來看左臂。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=loadout [--look=<武器檔名>] [--spots]（身上每個位置）
## 霰彈槍的零件是真的；身上的零件還沒有資料，用放進記憶體的樣本頂著，不寫進資料檔。

const SAMPLES := [
	["body_spark_coil", "body", "back", "打火輪", "滑步會在後面留下一道火。", "連續滑步會燒到自己。", 2, 4, 3],
	["body_hard_grip", "body", "right_hand", "老虎鉗", "丟出去的東西傷害更高。", "手上拿著東西時走得比較慢。", 0, 2, 1],
	["body_mirror", "body", "left_arm", "折疊臂盾", "普通格擋也能彈回子彈。", "擋近戰時消耗比較多。", 1, 3, 2],
	["body_old_jacket", "body", "coat", "舊外套", "沒有特別的效果。", "", 0, 2, 1],
	["body_quiet_soles", "body", "legs", "軟鞋底", "走路沒有聲音。", "滑步比較短。", 0, 2, 1],
]

var bag: InventoryScreen
var page: LoadoutPage


func run() -> void:
	_add_samples()
	await open_arena("", 12.0)
	Progression.credits = 422
	Progression.parts.scrap = 14
	var weapon := "spread"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--look="):
			weapon = argument.trim_prefix("--look=")
	player.loadout.equip(load("res://data/weapons/%s.tres" % weapon))
	player.loadout.select(player.loadout.find_slot(StringName(weapon.get_file())))
	_fit_all()
	bag = level._inventory
	await _time_open("first")
	bag.close()
	await wait(0.6)
	await _time_open("again")
	page = bag._pages[bag.page_index(LoadoutPage)] as LoadoutPage
	if OS.get_cmdline_user_args().has("--spots"):
		await _every_spot()
		return
	await _step("1_carried", 1.6)
	press(&"ui_accept")
	await _step("2_apart", 1.3)
	press(&"ui_left")
	await wait(0.5)
	press(&"ui_right")
	await _step("2_muzzle", 0.7)
	press(&"ui_accept")
	await _step("3_close", 1.1)
	press(&"ui_down")
	await wait(0.45)
	press(&"ui_accept")
	await _step("3_swapped", 1.1)
	press(&"ui_cancel")
	await wait(0.7)
	press(&"ui_cancel")
	await _step("4_back", 0.8)
	press(&"ui_up")
	await _step("5_left_arm", 1.2)
	press(&"ui_accept")
	await _step("6_close_arm", 1.1)
	print("LOADOUT layer=%d spot=%s slot=%s" % [page.layer, page._spot, page._slot])
	await finish()


## 身上每個位置：選到時、靠近時各一張。
func _every_spot() -> void:
	await wait(0.6)
	for spot: StringName in page._spots:
		if spot == LoadoutPage.GUN or not page._spots[spot].visible:
			continue
		page._pick_spot(spot)
		await _step("spot_%s" % spot, 1.3)
		page.activate()
		await _step("spot_%s_close" % spot, 1.0)
		page.handle_back()
		await wait(0.5)
	await finish()


## 打開要多久、最慢的一格多久、用多少顯示記憶體。
func _time_open(title: String) -> void:
	var before := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	var began := Time.get_ticks_usec()
	bag.open()
	bag.select_tab(bag.page_index(LoadoutPage))
	var opened := Time.get_ticks_usec()
	var frames: Array[String] = []
	var last := began
	for i in 12:
		await RenderingServer.frame_post_draw
		frames.append("%.0f" % ((Time.get_ticks_usec() - last) / 1000.0))
		last = Time.get_ticks_usec()
	var after := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	print("LOADOUT %s open=%.1fms frames=%s video=%.0fMB (+%.0f)" % [title, (opened - began) / 1000.0, " ".join(frames), after / 1048576.0, (after - before) / 1048576.0])


func press(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)


func _step(title: String, seconds: float) -> void:
	await wait(seconds)
	capture(title)


static func _add_samples() -> void:
	PartCatalog.all()
	for row: Array in SAMPLES:
		var part := PartData.new()
		part.id = StringName(row[0])
		part.owner = StringName(row[1])
		part.slot = StringName(row[2])
		part.display_name = row[3]
		part.good = row[4]
		part.bad = row[5]
		part.rarity = row[6]
		part.order = 20 + PartCatalog._parts.size()
		for i: int in row[7]:
			var step := PartLevelData.new()
			step.credits = 120 + i * 60
			step.scrap = 4 + i * 2
			step.note = "再久一點。"
			part.levels.append(step)
		part.set_meta(&"sample_level", row[8])
		PartCatalog._parts[part.id] = part


static func _fit_all() -> void:
	var parts := Progression.parts
	for part in PartCatalog.all():
		for i: int in part.get_meta(&"sample_level", 2):
			parts.add_level(part.id, Vector3i.ZERO)
		if part.id not in [&"spread_choke", &"spread_fork"]:
			parts.fit(part.owner, part.slot, part.id)
	for entry: Array in [["貼身打", 1], ["摸黑", 2], ["噴火的", 0]]:
		parts.save_setup(entry[1])
		parts.rename_setup(entry[1], entry[0])
	for i: int in [1, 2]:
		parts._setups[i]["fitted"][&"spread"].erase(&"muzzle")
