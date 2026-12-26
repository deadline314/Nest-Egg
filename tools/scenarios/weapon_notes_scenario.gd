extends ScenarioBase
## 武器說明分兩行（NE-694）：地上的武器、背包第二層、換槍機那一頁；中日英文、鍵盤和手把各一次。
## 用法（原生 Forward+）：godot --path . --resolution 1920x1080 res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=weapon_notes

const WEAPONS: Array[String] = ["melee/melee_maul", "melee/melee_dagger", "rifle", "railgun", "pistol", "spread"]


func run() -> void:
	await open_arena("", 12.0)
	Progression.credits = 422
	for part in PartCatalog.for_slot(&"spread", &"action"):
		Progression.parts.add_level(part.id, Vector3i.ZERO)
	var bag := level._inventory
	for setup: Array in [["zh", false], ["zh", true], ["en", false], ["ja", true]]:
		Story.language = setup[0]
		InputBindings._set_device(setup[1])
		var tag := "%s_%s" % [setup[0], "pad" if setup[1] else "key"]
		for file in WEAPONS:
			var weapon := load("res://data/weapons/%s.tres" % file) as WeaponData
			var pickup := WeaponPickup.new()
			pickup.configure(weapon)
			pickup.position = level._entities.to_local(player.global_position + Vector2(34, 0))
			level._entities.add_child(pickup)
			await wait(0.7)
			capture("world_%s_%s" % [tag, file.get_file()])
			pickup.queue_free()
			await wait(0.4)
		for file in WEAPONS:
			player.loadout.select(player.loadout.equip(load("res://data/weapons/%s.tres" % file) as WeaponData))
			var page := bag._pages[bag.page_index(LoadoutPage)] as LoadoutPage
			page._weapon = null  # 頁面記得上次看的那把
			bag.open()
			bag.select_tab(bag.page_index(LoadoutPage))
			await wait(0.4)
			page.activate()
			await wait(1.2)
			capture("bag_%s_%s" % [tag, file.get_file()])
			if file == "spread":
				page._pick_slot(&"action")
				page.activate()
				await wait(1.0)
				for i in page._options.size():
					page._pick_choice(i)
					await wait(0.3)
					capture("part_%s_%d" % [tag, i])
			bag.close()
			await wait(0.4)
	await finish()
