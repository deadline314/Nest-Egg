extends ScenarioBase
## 選單裡換零件（NE-665、NE-641）：每個位置拆下來、裝上去，連續換，一鍵換整套，回到第一層看樣子。每段開頭印 PART <名稱> <影格>。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=loadout_swap

const STEPS := [
	[&"muzzle", [&"spread_choke", &"spread_dragon", &"spread_fork"]],
	[&"magazine", [&"spread_long_tube"]],
	[&"action", [&"spread_dump"]],
	[&"stock", [&"spread_recoil", &"spread_sawn"]],
]

var _page: LoadoutPage


func run() -> void:
	await open_arena("", 12.0)
	Progression.reset_run()
	player.loadout.select(player.loadout.equip(load("res://data/weapons/spread.tres") as WeaponData))
	for slot in PartData.GUN_SLOTS:
		for part in PartCatalog.for_slot(&"spread", slot):
			PartShop.grant(part.id)
			PartShop.fit(&"spread", slot, &"")
	PartShop.save_setup(0)
	var bag := level._inventory
	bag.open()
	bag.select_tab(bag.page_index(LoadoutPage))
	_page = bag._pages[bag.page_index(LoadoutPage)] as LoadoutPage
	await wait(1.0)
	_mark("start")
	_page.activate()
	await wait(0.9)
	for step: Array in STEPS:
		_page._pick_slot(step[0])
		_page.activate()
		await wait(0.75)
		for id: StringName in step[1]:
			await _wear(id, 0.95)
		_page.handle_back()
		await wait(0.55)
	_page._pick_slot(&"muzzle")
	_page.activate()
	await wait(0.7)
	_mark("quick")
	for id: StringName in [&"spread_choke", &"spread_dragon", &"spread_fork"]:
		await _wear(id, 0.25)
	await wait(0.8)
	_page.handle_back()
	await wait(0.6)
	PartShop.save_setup(1)
	_mark("setup")
	for i: int in [0, 1]:
		_page._use_setup(i)
		await wait(1.1)
		capture("setup_%d" % i)
	_page.handle_back()
	await wait(1.4)
	capture("carried")
	_mark("end")
	await finish()


func _mark(title: String) -> void:
	print("PART %s %d" % [title, Engine.get_process_frames()])


func _wear(id: StringName, seconds: float) -> void:
	for i in _page._options.size():
		if _page._options[i].part != null and _page._options[i].part.id == id:
			_page._pick_choice(i)
	await wait(0.1)
	_mark(id)
	_page.activate()
	await wait(seconds)
	if seconds > 0.5:
		capture("fit_%s" % id)
