class_name PartsSuite
extends TestSuite
## 武器零件（NE-641、NE-643、NE-645）：隨機買、升、換、退、存讀一萬次，錢和材料一分不差；換零件不會多出子彈；
## 舊改裝換成零件；沾在身上的火怎麼燒、雨裡短一點、機器短一點、拍火越來越短、盾擋不住。

const LEVEL := "res://tools/dev_jump/heavy_shot_level.tres"
const SHOTGUN := "res://data/weapons/spread.tres"
const DRAGON := &"spread_dragon"
const FLOOR := 352.0
const STEPS := 10000

var _level: Level


func run() -> void:
	var saved := Progression.snapshot()
	_test_catalog()
	_test_random_trades()
	_test_magazine()
	_test_shared_data()
	_test_broken_save()
	_test_old_upgrades()
	Progression.reset_run()
	await _test_burning()
	Progression.restore(saved)


func _test_catalog() -> void:
	check(not PartCatalog.all().is_empty(), "找得到零件")
	for part in PartCatalog.all():
		check(part.validate().is_empty(), "零件 %s 的資料合理：%s" % [part.id, part.validate()])
		for language: String in ["en", "ja"]:
			check(part.localized_names.has(language) and part.localized_goods.has(language) and part.localized_bads.has(language)
					and part.levels.all(func(level: PartLevelData) -> bool: return level.localized_notes.has(language)), "零件 %s 有 %s 文字" % [part.id, language])


## 手上的加上放進零件裡的，永遠等於拿到過的減去花在別處的。
func _test_random_trades() -> void:
	Progression.reset_run()
	var rng := RandomNumberGenerator.new()
	rng.seed = 641
	var weapon := load(SHOTGUN) as WeaponData
	var loadout := Loadout.new()
	loadout.reset(load("res://data/weapons/pistol.tres") as WeaponData)
	loadout.equip(weapon)
	var slot := loadout.find_slot(weapon.id)
	Progression.upgrades_changed.connect(loadout.retune)
	var total := Vector3i(Progression.credits, 0, 0)
	var rounds := loadout.mag_in(slot) + loadout.reserve_in(slot)
	var older := {"save": _through_json(Progression.snapshot()), "total": total}
	var wrong := ""
	var done: Dictionary[String, int] = {}
	var parts := PartCatalog.all()
	for step in STEPS:
		var part := parts[rng.randi() % parts.size()]
		var act: String = ["buy", "upgrade", "upgrade", "refund", "give_back", "fit", "unfit", "earn", "spend", "find", "save_setup", "use_setup", "load", "load_older", "keep_older"][rng.randi() % 15]
		var before := _wealth()
		var ok := true
		match act:
			"buy":
				ok = PartShop.buy(part.id)
			"upgrade":
				ok = PartShop.upgrade(part.id)
			"refund":
				ok = PartShop.refund(part.id)
			"give_back":
				ok = PartShop.give_back(part.id)
			"fit":
				ok = PartShop.fit(part.owner, part.slot, part.id)
			"unfit":
				PartShop.fit(part.owner, part.slot, &"")
			"earn":
				var had := Progression.credits
				Progression.add_credits(rng.randi_range(1, 900))
				total.x += Progression.credits - had
				var gained := PartShop.add_materials(rng.randi_range(0, 12), rng.randi_range(0, 2))
				total += Vector3i(0, gained.x, gained.y)
			"spend":
				var cost := rng.randi_range(0, 200)
				if Progression.spend(cost):
					total.x -= cost
			"find":
				ok = PartShop.grant(part.id)
			"save_setup":
				PartShop.save_setup(rng.randi() % PartLedger.SETUPS)
			"use_setup":
				ok = PartShop.use_setup(rng.randi() % PartLedger.SETUPS)
			"load":
				Progression.restore(_through_json(Progression.snapshot()))
				Progression.upgrades_changed.emit()
			"load_older":
				Progression.restore(older["save"])
				total = older["total"]
				Progression.upgrades_changed.emit()
			"keep_older":
				older = {"save": _through_json(Progression.snapshot()), "total": total}
		if ok:
			done[act] = done.get(act, 0) + 1
		elif _wealth() != before:
			wrong = "第 %d 步 %s %s 沒做成卻動到錢" % [step, act, part.id]
		if _wealth() != total:
			wrong = "第 %d 步 %s %s 之後是 %s，應該是 %s" % [step, act, part.id, _wealth(), total]
		if loadout.mag_in(slot) + loadout.reserve_in(slot) > rounds:
			wrong = "第 %d 步 %s 之後子彈變多" % [step, act]
		if step % 200 == 0:
			var prepared := Progression.prepare_install(_through_json(Progression.snapshot()))
			if prepared.has("error"):
				wrong = "第 %d 步的存檔讀不進來：%s" % [step, prepared["error"]]
		if not wrong.is_empty():
			break
	Progression.upgrades_changed.disconnect(loadout.retune)
	check(wrong.is_empty(), "隨機 %d 次之後總和對得上：%s" % [STEPS, wrong])
	check(done.size() == 14, "每一種動作都做過：%s" % done)
	check(loadout.mag_in(slot) + loadout.reserve_in(slot) == rounds, "換來換去子彈數不變")


func _wealth() -> Vector3i:
	return Vector3i(Progression.credits, Progression.parts.scrap, Progression.parts.factory) + Progression.parts.invested()


func _through_json(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data))


func _level_of(stats: Dictionary[StringName, float]) -> PartLevelData:
	var level := PartLevelData.new()
	level.stats = stats
	return level


## 同類加成相加、有上限；彈匣變小退回備彈、變大不送。
func _test_magazine() -> void:
	var weapon := load(SHOTGUN) as WeaponData
	var big := WeaponTuning.apply(weapon, [], [_level_of({&"magazine": 2.0, &"fire_rate": 0.15}), _level_of({&"fire_rate": 0.15, &"pellets": 9.0})])
	check(big.magazine_size == weapon.magazine_size + 2, "彈匣多兩發")
	check(is_equal_approx(big.fire_interval, weapon.fire_interval / (1.0 + WeaponTuning.MAX_FIRE_RATE)), "射速加成有上限")
	check(big.pellets * big.projectile.damage <= weapon.pellets * weapon.projectile.damage * (1.0 + WeaponTuning.MAX_DAMAGE), "傷害加成有上限（含彈丸數）")
	var loadout := Loadout.new()
	loadout.reset(load("res://data/weapons/pistol.tres") as WeaponData)
	loadout.equip(weapon)
	var slot := loadout.find_slot(weapon.id)
	loadout.set_ammo(slot, 6, weapon.max_reserve)
	loadout._weapons[slot] = big
	loadout.set_ammo(slot, 8, weapon.max_reserve)
	loadout.retune()
	check(loadout.mag_in(slot) == 6 and loadout.reserve_in(slot) == weapon.max_reserve + 2, "換回小彈匣，多的兩發退回備彈（%d＋%d）" % [loadout.mag_in(slot), loadout.reserve_in(slot)])


func _test_shared_data() -> void:
	Progression.reset_run()
	var weapon := load(SHOTGUN) as WeaponData
	check(Progression.tuned(weapon) == weapon, "沒裝零件就是原本那一把")
	Progression.add_credits(1000)
	PartShop.buy(DRAGON)
	var tuned := Progression.tuned(weapon)
	check(tuned.projectile.status != null and tuned.projectile.status.kind == HitStatusData.Kind.BURN, "裝上龍息口，子彈會燒人")
	check(weapon.projectile.status == null and weapon.charged.shot.projectile.status == null, "原本的武器資料沒被改到")
	check(tuned.charged.shot.projectile.status != null, "重彈也會燒人")
	check(PartShop.preview(tuned, DRAGON).projectile.status != null and not PartShop.fit(&"rifle", &"muzzle", DRAGON), "別的槍裝不上")


func _test_broken_save() -> void:
	for broken: Variant in [7, {"scrap": -1}, {"owned": {"spread_dragon": [[1, 2]]}}, {"fitted": {"spread": {"muzzle": "spread_dragon"}}}, {"setups": [1]}, {"what": 1}]:
		var issues := PackedStringArray()
		PartLedger.parse(broken, issues)
		check(not issues.is_empty(), "壞掉的零件存檔指得出哪裡壞：%s" % [issues])
	var raw := {"credits": 100, "upgrades": {}, "parts": {"scrap": 1, "owned": {"no_such_part": [[50, 2, 0], [30, 0, 1]]}}}
	Progression.restore(raw)
	check(Progression.credits == 180 and Progression.parts.scrap == 3 and Progression.parts.factory == 1, "認不得的零件把付過的還給玩家（¥%d）" % Progression.credits)


## 舊改裝有對應的零件就換成零件，值多少記多少；讀第二次不會再換一次。
func _test_old_upgrades() -> void:
	for part in PartCatalog.all():
		if part.replaces_upgrade == &"":
			continue
		var raw := {"credits": 10, "upgrades": {String(part.owner): [String(part.replaces_upgrade)]}}
		Progression.restore(raw)
		check(Progression.parts.fitted(part.owner, part.slot) == part.id and Progression.parts.invested().x == part.replaces_price and Progression.credits == 10, "舊改裝 %s 換成 %s" % [part.replaces_upgrade, part.id])
		var once := Progression.snapshot()
		Progression.restore(_through_json(once))
		check(Progression.snapshot() == once, "再讀一次結果一樣")


# ---------------------------------------------------------------------------
# 燒
# ---------------------------------------------------------------------------

func _test_burning() -> void:
	var culling := Enemy.activation_culling_enabled
	Enemy.activation_culling_enabled = false
	_level = await start_level(load(LEVEL) as LevelData)
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	_level.player.teleport_to(Vector2(136.0, FLOOR))
	var dragon := PartCatalog.find(DRAGON)
	var plain := dragon.at_level(1).status
	var stops := dragon.at_level(2).status

	var man := _spawn("grunt", 40)
	_light(man, plain)
	await physics_frames(200)
	check(man.health.current == 40 - plain.damage and not man.status_effects().has(HitStatusData.Kind.BURN), "燒完剛好扣 %d（剩 %d）" % [plain.damage, man.health.current])
	_light(man, plain)
	await physics_frames(60)
	_light(man, plain)
	check(is_equal_approx(man.status_effects().left(HitStatusData.Kind.BURN), plain.seconds), "再打中只把時間補滿")

	var machine := _spawn("collector_heavy", 40)
	_light(machine, plain)
	var share := machine.status_effects().left(HitStatusData.Kind.BURN) / plain.seconds
	check(is_equal_approx(share, StatusEffects.MACHINE_BURN if machine.hurtbox.material_id() in StatusEffects.MACHINE_MATERIALS else 1.0), "機器燒得短（%.1f）" % share)

	var pats: Array[float] = []
	man.status_effects().clear()
	man.status_effects().stopped.connect(func(_kind: HitStatusData.Kind, seconds: float) -> void: pats.append(seconds))
	for i in 4:
		_light(man, stops)
		man.status_effects().clear()
	check(pats.size() == 3 and is_equal_approx(pats[0], stops.stop_time) and pats[1] < pats[0] and pats[2] < pats[1], "拍火一次比一次短：%s" % [pats])

	check(not RainLayer.falls_on(man._center()), "沒有雨就淋不到")
	var rain := RainLayer.new()
	rain.rain = 1.0
	_level.add_child(rain)
	check(RainLayer.falls_on(man._center()), "下雨時站在外面會淋到")
	man.status_effects().clear()
	_light(man, plain)
	await physics_frames(roundi(plain.seconds * 60.0 / StatusEffects.RAIN_SPEED) + 3)
	check(not man.status_effects().has(HitStatusData.Kind.BURN), "淋雨時火三倍快燒完")
	rain.queue_free()
	await physics_frames(2)
	check(not RainLayer.falls_on(man._center()), "雨停了就淋不到")

	var guarded := DamageInfo.create(1, Combat.Team.PLAYER, &"test", Vector2(100, 0))
	guarded.status = dragon.at_level(3).status
	man.status_effects().clear()
	man._on_blocked(guarded)
	check(is_equal_approx(man.status_effects().left(HitStatusData.Kind.BURN), guarded.status.seconds * guarded.status.through_guard), "第三級的火穿過盾，燒一半的時間")
	await _test_page()
	await end_level(_level)
	Enemy.activation_culling_enabled = culling


## 改裝頁：買、升到頂、拆下、退回都按得到，錢照算。
func _test_page() -> void:
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	await physics_frames(3)
	Progression.reset_run()
	Progression.add_credits(620)
	PartShop.add_materials(20)
	_level.player.loadout.equip(load(SHOTGUN) as WeaponData)
	var bag := _level._inventory
	var page := bag._pages[bag.page_index(UpgradesPage)] as UpgradesPage
	page.page_shown(false)
	for step: Array in [["buy", 1, 440], ["upgrade", 2, 320], ["upgrade", 3, 120], ["fit", 3, 120], ["refund", 1, 440]]:
		var row := -1
		for i in page._entries.size():
			if page._entries[i].id == StringName("part:%s:%s" % [DRAGON, step[0]]):
				row = i
		page._run_action(row)
		check(row >= 0 and Progression.parts.level(DRAGON) == step[1] and Progression.credits == step[2],
				"改裝頁 %s 之後是第 %d 級、¥%d" % [step[0], Progression.parts.level(DRAGON), Progression.credits])
	check(Progression.parts.fitted(&"spread", &"muzzle") == &"" and Progression.parts.scrap == 20, "拆下了，材料也全拿回來")


func _light(enemy: Enemy, status: HitStatusData) -> void:
	var info := DamageInfo.create(1, Combat.Team.PLAYER, &"player_spread", Vector2(100, 0))
	enemy.status_effects().take(status, info)


func _spawn(id: String, toughness: int) -> Enemy:
	var enemy := _level._create_enemy(load("res://data/enemies/%s.tres" % id) as EnemyData)
	enemy.position = Vector2(420.0, FLOOR)
	_level._entities.add_child(enemy)
	enemy.health.max_health = toughness
	enemy.health.current = toughness
	return enemy
