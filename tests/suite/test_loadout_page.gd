class_name LoadoutPageSuite
extends TestSuite
## 三層選單（NE-639、NE-645、NE-665）：身上 → 拆開 → 靠近換零件，返回一次退一層；店裡才能買、升、退，
## 錢和材料照算；配置一鍵存一鍵換，打架時換不了並說原因；名字、連線不出畫面、不重疊。

const SHOTGUN := "res://data/weapons/spread.tres"
const RIFLE := "res://data/weapons/rifle.tres"
const WEAPON_FILES: Array[String] = ["pistol", "rifle", "spread", "smg", "laser", "launcher", "railgun", "mech_cannon",
		"melee/melee_blade", "melee/melee_dagger", "melee/melee_glaive", "melee/melee_maul", "melee/melee_whip"]
const DRAGON := &"spread_dragon"
const SCREEN := Rect2(0, 0, 640, 360)

var _level: Level
var _said: Array[String] = []


func run() -> void:
	var saved := Progression.snapshot()
	Progression.reset_run()
	_level = await start_level(PropsSuite.level_data())
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	await physics_frames(3)
	_level.player.loadout.equip(load(SHOTGUN) as WeaponData)
	_level.player.loadout.select(_level.player.loadout.find_slot(&"spread"))
	await _test_layers()
	_test_shop()
	_test_body()
	_test_setups()
	_test_calm()
	await _test_weapon_notes()
	_test_part_swap()
	_test_reforge()
	await _test_gestures()
	await end_level(_level)
	Progression.restore(saved)


func _page(at_shop: bool) -> LoadoutPage:
	var page := LoadoutPage.new()
	page.at_shop = at_shop
	page.context = InventoryContext.new(_level.player)
	page.context.message.connect(func(text: String, _warning: bool) -> void: _said.append(text))
	page.size = SCREEN.size
	runner.add_child(page)
	page.page_shown(false)
	return page


func _test_layers() -> void:
	var bag := _level._inventory
	bag.open()
	var page := bag._pages[bag.page_index(LoadoutPage)] as LoadoutPage
	await frames(3)
	check(page.layer == LoadoutPage.Layer.CARRIED and page._spot == LoadoutPage.GUN and page._weapon.id == &"spread", "先看到身上，選著手上那把")
	await _check_names(page._spots, "第一層")
	var held := _level.player.loadout.active_slot
	page.navigate(Vector2i.RIGHT)
	check(_level.player.loadout.active_slot != held and page._weapon == _level.player.loadout.active_weapon(), "左右換手上的武器")
	page.navigate(Vector2i.LEFT)
	check(_level.player.loadout.active_slot == held, "再按回來是原本那把")
	page.activate()
	check(page.layer == LoadoutPage.Layer.APART and not page._slot.is_empty(), "按下去武器拆開")
	await runner.get_tree().create_timer(LoadoutStage.MOVE + 0.3, true).timeout
	await _check_names(page._slots, "第二層")
	page._pick_slot(&"muzzle")
	page.activate()
	check(page.layer == LoadoutPage.Layer.CLOSE and page._options.all(func(choice: LoadoutChoice) -> bool: return choice.owned), "靠近看，背包裡只列已經有的")
	check(page._detail_next.text.contains("當舖"), "背包裡說去哪裡買")
	await runner._press_action(&"ui_cancel")
	check(page.layer == LoadoutPage.Layer.APART and bag.is_open(), "返回一次退一層")
	await runner._press_action(&"ui_cancel")
	await runner._press_action(&"ui_cancel")
	check(not bag.is_open(), "退到第一層再返回才關背包")


func _check_names(labels: Dictionary[StringName, LoadoutLabel], where: String) -> void:
	await frames(2)
	var taken: Array[Rect2] = []
	for id in labels:
		var label := labels[id]
		if not label.visible:
			continue
		var box := Rect2(label.position, Vector2(label.text_width(), label.size.y))
		check(SCREEN.encloses(box), "%s的「%s」在畫面裡 %s" % [where, id, box])
		check(not taken.any(func(other: Rect2) -> bool: return other.intersects(box)), "%s的「%s」沒有和別的名字疊在一起" % [where, id])
		taken.append(box)


## 走到某個位置，把清單選到標題是 title 的那一項。
func _open(page: LoadoutPage, body: bool, slot: StringName, title: String) -> LoadoutChoice:
	page._close_body = body
	page._slot = slot
	page._open_choices(LoadoutPage.BODY if body else page._weapon.id)
	for i in page._options.size():
		if page._options[i].title == title:
			page._pick_choice(i)
			return page._options[i]
	check(false, "%s 找得到 %s" % [slot, title])
	return null


func _test_shop() -> void:
	Progression.reset_run()
	var page := _page(true)
	var dragon := PartCatalog.find(DRAGON)
	var title := dragon.display_name_for(Story.language)
	var choice := _open(page, false, &"muzzle", title)
	_said.clear()
	page.activate()
	check(not choice.buy_reason.is_empty() and _said == [choice.buy_reason] and not Progression.parts.owns(DRAGON), "錢不夠買不了，說原因")
	Progression.add_credits(620)
	PartShop.add_materials(20)
	_open(page, false, &"muzzle", title)
	page.activate()
	check(Progression.parts.level(DRAGON) == 1 and Progression.credits == 440 and Progression.parts.fitted(&"spread", &"muzzle") == DRAGON, "買下就裝上，剩 ¥%d" % Progression.credits)
	page.handle_key(_action(&"interact"))
	check(Progression.parts.level(DRAGON) == 2 and Progression.credits == 320, "升級，剩 ¥%d" % Progression.credits)
	page.handle_key(_action(&"reload"))
	check(Progression.parts.level(DRAGON) == 1 and Progression.credits == 440 and Progression.parts.scrap == 20, "退回升級，錢和材料都拿回來")
	page.handle_key(_action(&"reload"))
	check(not Progression.parts.owns(DRAGON) and Progression.credits == 620, "再退一次整個還給店裡")
	# 舊的改裝還沒有零件取代的武器，照樣在同一個地方買。
	var rifle := load(RIFLE) as WeaponData
	_level.player.loadout.equip(rifle)
	page._weapon = _level.player.loadout.weapon_in(_level.player.loadout.find_slot(rifle.id))
	var upgrade := Progression.find_upgrade(&"mag_boost")
	_open(page, false, &"magazine", upgrade.display_name_for(Story.language))
	page.activate()
	check(Progression.has_upgrade(rifle, upgrade.id) and Progression.credits == 620 - upgrade.cost, "其他武器的改裝也在這裡買")
	page.queue_free()
	var bag_page := _page(false)
	var before := Progression.credits
	_open(bag_page, false, &"magazine", upgrade.display_name_for(Story.language))
	check(not bag_page.handle_key(_action(&"interact")) and not bag_page.handle_key(_action(&"reload")) and Progression.credits == before, "背包裡不能升級、退回")
	bag_page.queue_free()


func _test_body() -> void:
	Progression.reset_run()
	Progression.add_credits(5000)
	var page := _page(true)
	var abilities := Progression.ability_catalog()
	for ability in abilities:
		_open(page, true, &"back", ability.display_name_for(Story.language))
		page.activate()
		if Progression.equipped_ability() != ability:
			page.activate()
		check(Progression.is_ability_unlocked(ability.id) and Progression.equipped_ability() == ability, "%s 買下並裝到背上" % ability.id)
	for shield in Progression.arm_shield_catalog():
		_open(page, true, &"left_arm", shield.display_name_for(Story.language))
		page.activate()
		check(Progression.has_arm_shield_part(shield.id), "%s 裝到左臂" % shield.id)
	page.queue_free()


## 減少動態：鏡頭不推，立刻就在那裡（只淡入）。
func _test_calm() -> void:
	var before := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	var page := _page(false)
	page.activate()
	check(page.layer == LoadoutPage.Layer.APART and page._stage.arrival() == 1.0 and page._stage.modulate.a == 0.0, "減少動態時直接到位，用淡入")
	var stage := page._stage
	check(stage.is_hidden(&"left_arm") and not stage.is_hidden(&"right_hand"), "面向右時左臂在身體後面")
	stage.look_at_body(&"left_arm")
	check(not stage.is_hidden(&"left_arm") and stage.is_hidden(&"right_hand") and stage.is_hand_hidden(), "轉過來之後左臂在前面，換右手被擋住")
	page.queue_free()
	Settings.set_reduce_ui_motion(before)


## 武器說明（NE-694）：有特殊攻擊的分兩行，下面那行的鍵跟著裝置換；換了槍機，下面那行跟著換；三種語言都放得下。
func _test_weapon_notes() -> void:
	var language := Story.language
	var gamepad := InputBindings.using_gamepad
	var page := _page(false)
	for file: String in WEAPON_FILES:
		var weapon := load("res://data/weapons/%s.tres" % file) as WeaponData
		var hold := MeleeData.set_of(weapon).hold_hint() if weapon.is_melee() else ""
		check(weapon.special_for("zh").is_empty() == (hold.is_empty() and weapon.charged == null), "%s 有特殊攻擊才有第二行（%s）" % [file, weapon.special_for("zh")])
		check(weapon.special_for("zh").begins_with(hold), "%s 的第二行和招式資料說的是同一招（%s）" % [file, hold])
		check(not weapon.description.contains("長按"), "%s 的第一行只寫特點" % file)
		if weapon.special_for("zh").is_empty():
			page._weapon_text.show_weapon(weapon)
			check(not page._weapon_text._row.visible and page._weapon_text.lines()[1] == "", "%s 只有一行，沒有空的第二行" % file)
			continue
		var said := {}
		for each: String in StoryLocale.LANGUAGES:
			Story.language = each
			said[weapon.special_for(each)] = true
			page._weapon_text.show_weapon(weapon)
			for pad: bool in [false, true]:
				InputBindings._set_device(pad)
				check(page._weapon_text.lines()[1] == "%s %s" % [InputBindings.primary_label(&"shoot"), weapon.special_for(each)], "%s 的第二行用現在的攻擊鍵（%s）" % [file, page._weapon_text.lines()[1]])
			await frames(2)  # 換行要等寬度排好
			page._weapon_text.reset_size()
			check(page._weapon_text.size.x <= LoadoutPage.NOTE_WIDTH and page._weapon_text.get_rect().end.y <= page._weapon_stats.position.y,
					"%s 的說明 %s 放得下（%s）" % [file, each, page._weapon_text.get_rect()])
		check(said.size() == 3, "%s 的特殊攻擊三種語言都有" % file)
	Story.language = language
	InputBindings._set_device(gamepad)
	page.queue_free()

	Progression.reset_run()
	var base := load(SHOTGUN) as WeaponData
	var dump := PartCatalog.find(&"spread_dump")
	Progression.parts.add_level(dump.id, Vector3i.ZERO)
	Progression.parts.fit(base.id, dump.slot, dump.id)
	check(Progression.tuned(base).special_for("zh") == dump.special_for("zh", base) and dump.special_for("zh", base) != base.special_for("zh"), "換了槍機，特殊攻擊那一行跟著換")
	check(PartCatalog.find(&"spread_slug").special_for("zh", Progression.tuned(base)) == base.special_for("zh"), "原本的槍機寫的是槍原本的那一招")
	for part in PartCatalog.all():
		for file: String in WEAPON_FILES:
			if file.get_file() == String(part.owner):
				check(part.good.is_empty() != part.special_for("zh", load("res://data/weapons/%s.tres" % file) as WeaponData).is_empty(), "%s 的好處寫在一個地方" % part.id)


## 換零件：舊的拆下來、新的裝上去，和手上的槍同一套；裝到底時畫的是新的那一張，中途再換接著走；減少動態時直接換好。
func _test_part_swap() -> void:
	Progression.reset_run()
	for part in PartCatalog.all():
		if part.owner == &"spread":
			PartShop.grant(part.id)
			PartShop.fit(&"spread", part.slot, &"")
			check(ResourceLoader.exists(LoadoutGun.PART_DIR % part.id) or part.stock, "%s 在選單裡有自己的樣子" % part.id)
	_level.player.loadout.reset(load(SHOTGUN) as WeaponData)
	var page := _page(false)
	page.activate()
	page._pick_slot(&"muzzle")
	page.activate()
	page._stage.gun._process(1.0)
	var gun := page._stage.gun
	check(is_zero_approx(gun._open), "靠近看時整把合起來，零件才裝得到槍上")
	var calm := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(false)
	_wear(page, &"spread_choke")
	var swap := gun._parts[&"muzzle"]
	check(gun.is_swapping() and swap.shown() == &"", "先拆原本的")
	gun._process(LoadoutGun.SWAP_TIME * 0.6)
	check(gun.is_swapping() and swap.shown() == &"spread_choke" and swap.offset(Vector2(100, 100)).x > 0.0, "再裝新的，還沒到底")
	_wear(page, DRAGON)
	check(swap.shown() == &"spread_choke", "裝到一半又換，從眼前這一個接下去")
	gun._process(LoadoutGun.SWAP_TIME)
	gun._process(LoadoutGun.SWAP_TIME)
	check(not gun.is_swapping() and swap.shown() == DRAGON and gun._art[DRAGON] != null, "裝到底，畫的是新的那一張")
	Settings.set_reduce_ui_motion(true)
	_wear(page, &"spread_fork")
	check(not gun.is_swapping() and swap.shown() == &"spread_fork", "減少動態時直接換好")
	Settings.set_reduce_ui_motion(calm)
	page.queue_free()


func _wear(page: LoadoutPage, id: StringName) -> void:
	for i in page._options.size():
		if page._options[i].part != null and page._options[i].part.id == id:
			page._pick_choice(i)
	page.activate()


## 升到十級會演一段重鑄：演的時候不能亂按，按一下就跳到結果；減少動態時直接換好。
func _test_reforge() -> void:
	var before := Settings.get_reduce_ui_motion()
	var blade := load("res://data/weapons/melee/melee_blade.tres") as WeaponData
	var forge := MeleeForge.part_of(blade)
	_level.player.loadout.equip(blade)
	for calm: bool in [false, true]:
		Settings.set_reduce_ui_motion(calm)
		Progression.reset_run()
		Progression.add_credits(5000)
		PartShop.add_materials(200)
		for level in range(2, MeleeForge.STEP):
			PartShop.upgrade(forge.id)
		var page := _page(true)
		page._weapon = _level.player.loadout.weapon_in(_level.player.loadout.find_slot(blade.id))
		_open(page, false, &"blade", forge.display_name_for(Story.language))
		check(page._choice == 0, "刀身的等級排在最前面")
		page.handle_key(_action(&"interact"))
		check(MeleeForge.level_of(blade) == MeleeForge.STEP and page._stage.is_forging() != calm, "升到十級%s" % ("直接換好" if calm else "演一段重鑄"))
		if not calm:
			var credits := Progression.credits
			page.handle_key(_action(&"reload"))
			check(Progression.credits == credits and page._stage.is_forging(), "演的時候按退回沒有作用")
			page.handle_key(_action(&"interact"))
		check(not page._stage.is_forging() and page.layer == LoadoutPage.Layer.CLOSE and page._weapon.melee_profile == "thermal_blade_10", "結果是新的刀（%s）" % page._weapon.melee_profile)
		page.handle_key(_action(&"reload"))
		check(MeleeForge.level_of(blade) == 1 and page._weapon.melee_profile == "thermal_blade", "退回之後變回原本的刀")
		page.queue_free()
	Settings.set_reduce_ui_motion(before)


## 選到部位時抬起來給玩家看；她自己的小動作玩家一操作就放下。每個零件的大圖都在。
func _test_gestures() -> void:
	var before := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(false)
	var page := _page(false)
	var animator := page._stage.portrait()._rig.animator as NpcAnimator
	var started := Time.get_ticks_msec()  # 影格跑得很快時，三格還不夠骨架動第一次
	while animator._life == null and Time.get_ticks_msec() - started < 2000:
		await frames(1)
	var life := animator._life
	check(life != null, "選單裡的主角開始動了")
	if life == null:
		page.queue_free()
		return
	var body: Dictionary = LoadoutStage.data()["body"]
	for slot: String in body:
		page._stage.look_at_body(StringName(slot))
		await frames(2)
		check(life.current_gesture() == StringName(str(body[slot]["gesture"])), "選到%s時做給玩家看（%s）" % [slot, life.current_gesture()])
	var worn := page._stage.body_point(&"coat")
	page._stage.portrait().set_health_ratio(0.4)
	check(not page._stage.portrait().wears_coat() and page._stage.body_point(&"coat").x < worn.x - 5.0, "外套掉了，那條線改點在身上，不浮在空中")
	page._stage.portrait().set_health_ratio(1.0)
	page._stage.look_at_body(&"")
	await runner.get_tree().create_timer(0.3, true).timeout
	check(page._stage.portrait().play_gesture(&"stretch"), "自己伸懶腰")
	var waited := Time.get_ticks_msec()  # 慢的電腦半秒內跑不了幾格：等到鏡頭上去為止，最多兩秒
	while (page._stage.looking_up() <= 0.5 or page._arm_lines > 0.0) and Time.get_ticks_msec() - waited < 2000:
		await frames(1)
	check(page._stage.looking_up() > 0.5 and page._arm_lines == 0.0, "手舉過頭時鏡頭跟著往上，牽到手上的線淡掉")
	Input.action_press(&"ui_right")
	await frames(2)
	Input.action_release(&"ui_right")
	await runner.get_tree().create_timer(0.3, true).timeout
	check(life.current_gesture() == &"", "一操作就把手放下")
	await runner.get_tree().create_timer(0.6, true).timeout
	check(page._stage.looking_up() < 0.2 and page._arm_lines == 1.0, "鏡頭和線都回來了")
	page._weapon = load(SHOTGUN) as WeaponData
	for part in PartCatalog.all():
		if part.owner == &"spread" and part.slot != &"action" and not part.stock:
			PartShop.grant(part.id)
			PartShop.fit(part.owner, part.slot, part.id)
			page.refresh()
			var gun := page._stage.gun
			var art := gun._art.get(part.id) as Texture2D
			check(art != null, "%s 在選單裡有自己的大圖" % part.id)
			var at := Vector2i(gun.anchor(part.slot) - gun._offset(part.slot) - gun._corners[part.slot])
			check(art != null and art.get_image().get_pixelv(at).a > 0.4, "%s 的連線指得到東西" % part.id)
	page.queue_free()
	Settings.set_reduce_ui_motion(before)


func _test_setups() -> void:
	Progression.reset_run()
	var page := _page(false)
	PartShop.grant(DRAGON)
	PartShop.fit(&"spread", &"muzzle", DRAGON)
	page.refresh()
	page._pick_spot(LoadoutPage.SETUPS)
	page.activate()
	check(not Progression.parts.setup(0).is_empty(), "一鍵把這一身存起來")
	PartShop.fit(&"spread", &"muzzle", &"")
	page.handle_key(_key(KEY_1))
	check(Progression.parts.fitted(&"spread", &"muzzle") == DRAGON, "按 1 換回第一套")
	PartShop.fit(&"spread", &"muzzle", &"")
	HudRules.boss_fight = true
	_said.clear()
	page.handle_key(_key(KEY_1))
	check(Progression.parts.fitted(&"spread", &"muzzle") == &"" and not _said.is_empty() and page._setup_note.text == _said[0], "打架時換不了，寫出原因")
	HudRules.boss_fight = false
	page.queue_free()


static func _action(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


static func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	return event
