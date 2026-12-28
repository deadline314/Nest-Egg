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
	_test_kill_times()
	_test_looks()
	_test_swap_moves()
	_test_forge()
	Progression.reset_run()
	await _test_burning()
	Progression.restore(saved)


func _test_catalog() -> void:
	check(not PartCatalog.all().is_empty(), "找得到零件")
	for part in PartCatalog.all():
		check(part.validate().is_empty(), "零件 %s 的資料合理：%s" % [part.id, part.validate()])
		for language: String in ["en", "ja"]:
			check(part.localized_names.has(language) and (part.good.is_empty() or part.localized_goods.has(language)) and part.localized_bads.has(language)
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
	Progression.reset_run()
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
		var back := part.replaces_price if part.stock else 0  # 槍本來就有的：買過的錢還回來
		check(Progression.parts.fitted(part.owner, part.slot) == part.id and Progression.parts.invested().x == part.replaces_price - back and Progression.credits == 10 + back, "舊改裝 %s 換成 %s" % [part.replaces_upgrade, part.id])
		var once := Progression.snapshot()
		Progression.restore(_through_json(once))
		check(Progression.snapshot() == once, "再讀一次結果一樣")


## 每一級寫的是完整的樣子：升級之後開火的樣子不能不見。
func _test_looks() -> void:
	for part in PartCatalog.all():
		for level in part.levels:
			check(level.gunfire == part.levels[0].gunfire, "%s 升級後開火的樣子還在（%s）" % [part.id, level.gunfire])


## 每一種零件組合打倒士兵、重裝、頭目、機器要多久，都在原本的 0.7～1.35 倍之內。
## 不含砲塔這種矮小的目標：散開的槍在 64 像素外大半打空，收束口全中，時間只剩 0.4 倍；這是收束口的用處，不是漏算。
## 裝卸的動作：每個位置、每個零件都有寫；拆和裝接得起來；中途換掉從現在的位置接下去，不會跳。
func _test_swap_moves() -> void:
	for slot in PartData.GUN_SLOTS + PartData.MELEE_SLOTS:
		check(PartSwap.move_of(slot, &"") != PartSwap.FALLBACK, "%s 有自己的裝法" % slot)
	var data := RigLibrary.load_json(PartSwap.DATA)
	for id: String in data["parts"]:
		check(PartCatalog.find(StringName(id)) != null and PartSwap.move_of(&"", StringName(id)) != PartSwap.FALLBACK, "%s 的裝法寫對了" % id)
	var swap := PartSwap.new(&"muzzle", &"")
	swap.to(&"spread_dragon")
	var beats: Array[PartSwap.Beat] = []
	var took := 0.0
	while swap.is_moving():
		var beat := swap.tick(0.01)
		took += 0.01
		if beat != PartSwap.Beat.NONE: beats.append(beat)
	check(beats == [PartSwap.Beat.OFF, PartSwap.Beat.SEATED] and absf(took - PartSwap.TIME) < 0.02, "先拆下來再裝上去，%.2f 秒" % took)
	check(swap.shown() == &"spread_dragon" and is_zero_approx(swap.away()) and is_equal_approx(swap.squash(), 1.0), "裝好就在原位")
	var ids: Array[StringName] = [&"", &"spread_dragon", &"spread_choke", &"spread_fork"]
	seed(641)
	for i in 400:
		swap.tick(randf_range(0.0, 0.25))
		var id := swap.shown()
		var at := swap.away()
		swap.to(ids[randi() % ids.size()])
		if swap.shown() != id or absf(swap.away() - at) > 0.001:
			check(false, "中途再換，眼前那個不能跳（%s %.3f → %s %.3f）" % [id, at, swap.shown(), swap.away()])
			break
	var last := swap._now
	swap.tick(PartSwap.TIME)
	check(not swap.is_moving() and swap.shown() == last, "連換四百次，最後裝的是最後選的")


## 近戰武器的等級與重鑄（NE-655）：十級換一組招式和外觀，每秒的傷害不多過一成；退回去什麼都回到原樣。
func _test_forge() -> void:
	Progression.reset_run()
	Progression.add_credits(5000)
	PartShop.add_materials(200)
	var blade := load("res://data/weapons/melee/melee_blade.tres") as WeaponData
	var forge := MeleeForge.part_of(blade)
	check(forge != null and MeleeForge.level_of(blade) == 1 and Progression.tuned(blade).melee_profile == blade.melee_profile, "一開始是一級，和原本一樣")
	if forge == null:
		return
	var paid := Progression.credits
	var shape := blade.melee_profile
	for level in range(2, forge.levels.size() + 1):
		check(PartShop.upgrade(forge.id) and MeleeForge.level_of(blade) == level, "升得到 %d 級" % level)
		var tuned := Progression.tuned(blade)
		var moves := MeleeData.set_of(tuned)
		check(MeleeForge.is_reforge(level) == (tuned.melee_profile != shape), "只有整十級換樣子（%d 級是 %s）" % [level, tuned.melee_profile])
		shape = tuned.melee_profile
		check(moves.validate().is_empty() and not MeleeArt.art(tuned).is_empty(), "%d 級的招式和圖都在 %s" % [level, moves.validate()])
	var top := Progression.tuned(blade)
	var before := MeleeData.set_of(blade)
	var after := MeleeData.set_of(top)
	var gain := after.damage_per_second() / before.damage_per_second()
	check(after.combo().size() == before.combo().size() + 1 and gain >= 1.0 and gain <= 1.1, "十級連段多一刀，每秒的傷害是原本的 %.2f 倍" % gain)
	check(before.combo().all(func(id: Variant) -> bool: return after.attack(str(id))["path"] == before.attack(str(id))["path"]), "沒寫的地方沿用原本的招式")
	check(blade.melee_profile == "thermal_blade" and before.combo().size() == 3, "原本的武器資料沒被改到")
	Progression.restore(_through_json(Progression.snapshot()))
	check(Progression.tuned(blade).melee_profile == top.melee_profile, "存讀之後還是重鑄過的樣子")
	while PartShop.refund(forge.id):
		pass
	check(MeleeForge.level_of(blade) == 1 and Progression.credits == paid and Progression.tuned(blade).melee_profile == blade.melee_profile, "退到一級，錢還回來、樣子也變回來")


func _test_kill_times() -> void:
	var weapon := load(SHOTGUN) as WeaponData
	var sets: Array[Array] = [[]]
	for slot in PartData.GUN_SLOTS:
		var grown: Array[Array] = []
		for made in sets:
			grown.append(made)
			for part in PartCatalog.for_slot(weapon.id, slot):
				for level in part.levels.size():
					grown.append(made + [[part.id, level + 1]])
		sets = grown
	var out: Array[String] = []
	var range_seen := Vector2(INF, 0.0)
	for id: String in ["grunt", "heavy_gunner", "thorn", "janus"]:
		var foe := load("res://data/enemies/%s.tres" % id) as EnemyData
		var plain := _kill_time(weapon, foe)
		for made in sets:
			var levels: Array[PartLevelData] = []
			for entry: Array in made:
				levels.append(PartCatalog.find(entry[0]).at_level(entry[1]))
			var ratio := _kill_time(WeaponTuning.apply(weapon, [], levels), foe) / plain
			range_seen = Vector2(minf(range_seen.x, ratio), maxf(range_seen.y, ratio))
			if ratio < 0.7 or ratio > 1.35:
				out.append("%s %.2f %s" % [id, ratio, made])
	check(out.is_empty(), "%d 種組合的擊倒時間在 0.7～1.35 倍（%.2f～%.2f），超出 %d 組：%s" % [sets.size(), range_seen.x, range_seen.y, out.size(), out.slice(0, 6)])


## 站在 64 像素外按平常的節奏一直打，打空就換彈；算到倒下、可以再開下一槍為止。
func _kill_time(weapon: WeaponData, foe: EnemyData) -> float:
	const AWAY := 64.0
	var landed := 0
	for i in weapon.pellets:
		var angle := deg_to_rad(weapon.spread_degrees) * (float(i) / maxi(1, weapon.pellets - 1) - 0.5)
		if absf(tan(angle)) * AWAY <= foe.body_size.y * 0.5 and weapon.projectile.speed * weapon.projectile.lifetime >= AWAY:
			landed += 1
	var status := weapon.projectile.status
	var machine := foe.hit_material in StatusEffects.MACHINE_MATERIALS
	var lasting := 0.0
	var per_second := 0.0
	if status != null and (status.kind == HitStatusData.Kind.BURN or machine):
		lasting = status.seconds * (StatusEffects.MACHINE_BURN if status.kind == HitStatusData.Kind.BURN and machine else 1.0)
		per_second = status.damage / status.seconds
	var left := float(foe.max_health)
	var time := 0.0
	var mag := weapon.magazine_size
	while true:
		left -= landed * weapon.projectile.damage
		mag -= 1
		var wait := weapon.fire_interval if mag > 0 else weapon.reload_time
		if left <= 0.0:
			return time + weapon.fire_interval
		var burnt := per_second * minf(wait, lasting)
		if burnt >= left:
			return time + left / per_second + weapon.fire_interval
		left -= burnt
		time += wait
		if mag <= 0:
			mag = weapon.magazine_size
	return time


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
	await _test_shock()
	await _test_tricks()
	await _test_gun_art()
	await _test_moving_parts()
	await end_level(_level)
	Enemy.activation_culling_enabled = culling


## 電：機器停一下、會跳到旁邊那台；人不怕，除非站在雨裡。
func _test_shock() -> void:
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	await physics_frames(3)
	var fork := PartCatalog.find(&"spread_fork")
	var machine := _spawn("pump_inspector", 40)
	var beside := _spawn("mortar", 40)
	var man := _spawn("grunt", 40)
	beside.position.x += 60.0
	man.position.x -= 40.0
	await physics_frames(2)
	_light(machine, fork.at_level(1).status)
	check(not beside.status_effects().has(HitStatusData.Kind.SHOCK), "第一級的電不會跳")
	_light(man, fork.at_level(1).status)
	check(man._stop_due <= 0.0 and man.status_effects().left(HitStatusData.Kind.SHOCK) <= StatusEffects.TINGLE, "電不停人")
	await physics_frames(22)
	check(machine._flinch_left > 0.0, "機器停下來了（%.2f 秒）" % machine._flinch_left)
	await physics_frames(60)
	check(machine.health.current == 40 - fork.at_level(1).status.damage and man.health.current == 40, "電只傷機器（機器剩 %d、人剩 %d）" % [machine.health.current, man.health.current])
	_light(machine, fork.at_level(2).status)
	check(beside.status_effects().has(HitStatusData.Kind.SHOCK), "第二級的電會跳到旁邊那台")
	var rain := RainLayer.new()
	rain.rain = 1.0
	_level.add_child(rain)
	man.status_effects().clear()
	_light(man, fork.at_level(3).status)
	check(man._stop_due > 0.0, "第三級在雨裡也停得住人")
	rain.queue_free()


## 槍托、彈倉：空中推開自己、快拔、滑步換彈、裝到一半也能開。
## 手上的槍照裝著的零件換樣子：槍口往前移、護木和後手一起動、燈有子彈才亮；圖都找得到。
func _test_gun_art() -> void:
	Progression.reset_run()
	var player := _level.player
	player.loadout.select(player.loadout.equip(load(SHOTGUN) as WeaponData))
	await physics_frames(3)
	var rig := player._visual.rig
	var gun := player._visual._weapon_mechanism
	gun.finish_refit()  # 上一項測試的零件可能正拆到一半
	var bare := RigLibrary.vec2(rig.weapon_def()["muzzle"])
	var plain := rig._weapon_sprite.texture
	var drawn: Dictionary = RigLibrary.weapon("shotgun")["parts"]
	check(gun._has_pump() and rig._weapon_glow.visible, "護木是分開的一塊，有子彈時燈亮著")
	for id: String in drawn:
		var part := PartCatalog.find(StringName(id))
		check(part != null and PartShop.grant(part.id), "%s 是真的零件" % id)
		PartShop.fit(part.owner, part.slot, part.id)
		await physics_frames(2)
		check(gun.is_refitting() and (gun._swap.texture != null or GunArt.loose(rig.weapon_def(), part.slot, &"").is_empty()), "%s 看得到在換" % id)
		gun.finish_refit()
		check(rig._weapon_sprite.texture != plain and rig._weapon_sprite.texture.get_width() > int(drawn[id]["at"][0]) + 8, "%s 換了樣子" % id)
		var ahead := RigLibrary.vec2(rig.weapon_def()["muzzle"]).x - bare.x
		check(ahead > 5.0 if part.slot == &"muzzle" else is_zero_approx(ahead), "%s 的槍口在對的位置（%.1f）" % [id, ahead])
		PartShop.fit(part.owner, part.slot, &"")
		var behind := INF
		var covered := true
		for tick in ceili(PartSwap.hands_of(part.slot).get("time", PartSwap.TIME) * 60.0) + 110:
			await physics_frames(1)
			var elbow := rig.bone(&"arm_back_lower").global_position - rig.bone(&"arm_back_upper").global_position
			behind = minf(behind, elbow.x * player.facing)
			covered = covered and (elbow.x * player.facing > -2.5 or rig._hair_ahead)
		check(covered, "拆 %s 時遠側的手肘不會頂出背後，頂出去時馬尾蓋在袖子上（%.1f）" % [id, behind])
		check(not gun.is_refitting() and rig._weapon_sprite.texture == plain and RigLibrary.vec2(rig.weapon_def()["muzzle"]) == bare, "%s 拆下來就回到原本的槍" % id)
	check(not gun._hot.visible and not gun._sparks.has_area(), "拆下電叉後不發紅、不跳電")
	PartShop.fit(&"spread", &"muzzle", &"spread_dragon")
	PartShop.fit(&"spread", &"muzzle", &"")
	check(not gun.is_refitting() and not gun._swap.visible, "同一瞬間換上又換回來，不會卡在換零件")
	PartShop.fit(&"spread", &"stock", &"spread_sawn")
	await physics_frames(40)
	check(gun.refit_low() > 0.99, "換槍托時槍先放低")
	gun.finish_refit()
	PartShop.fit(&"spread", &"stock", &"")
	await physics_frames(1)
	var early := 0.0
	var apart := 0.0
	var opened := false
	var held_before := false
	var held_after := false
	var jump := 0.0
	var wrist := Vector2.INF
	for tick in 200:
		await physics_frames(1)
		var at := rig._weapon_root.to_local(rig.bone(&"hand_back").global_position)
		if wrist.is_finite():
			jump = maxf(jump, at.distance_to(wrist))
		wrist = at
		held_after = _cradles(rig)
		held_before = held_before or (held_after and not opened)
		if not gun.is_refitting():
			break
		opened = opened or gun.refit_hand_open()
		var away: float = gun._swap._swap.away() if gun._swap._swap.is_moving() else 0.0
		if gun._swap._held < 1.0 and not gun._swap._raising:
			early = maxf(early, away)
		if gun.refit_hand_over() and gun._swap.visible:
			var middle := gun._swap.to_global(gun._swap.texture.get_size() * 0.5)
			apart = maxf(apart, middle.distance_to(rig.hand_contact_global(&"back")))
			check(not _cradles(rig), "拿著槍托時手指不留在槍前面")
	print("STOCK apart=%.2f early=%.2f jump=%.2f" % [apart, early, jump])
	check(held_before and held_after, "換槍托前後左手都托著護木，手指蓋在護木前面")
	check(jump < 2.5, "左手離開和回到護木時手腕不跳（一格最多 %.2f 像素）" % jump)
	var empty_fist := false
	jump = 0.0
	wrist = Vector2.INF
	var step := Vector2.ZERO
	for tick in 240:
		await physics_frames(1)
		var at := player.to_local(rig.bone(&"hand_back").global_position)
		if wrist.is_finite():
			jump = maxf(jump, (at - wrist).distance_to(step))
			step = at - wrist
		wrist = at
		empty_fist = empty_fist or (rig.animator.readiness.stand > 0.0 and not rig.hand_grip_offset(&"hand_back").is_zero_approx() and not _cradles(rig) and rig._hand_grips.any(func(entry: Dictionary) -> bool: return entry["bone"] == &"hand_back" and entry["closed"]))
	print("STOCK drop=%.2f stand=%.2f" % [jump, rig.animator.readiness.stand])
	check(not empty_fist and rig.animator.readiness.stand > 0.5, "槍垂下去時左手張開，不捏著空拳")
	check(jump < 2.0, "左手垂下去時手腕不跳（一格的變化最多 %.2f 像素）" % jump)
	check(opened and early == 0.0, "左手握住槍托以前，槍托不動")
	check(apart < 2.0, "左手一直握著槍托（最遠差 %.1f 像素）" % apart)
	PartShop.fit(&"spread", &"stock", &"spread_sawn")
	await physics_frames(40)
	PartShop.fit(&"spread", &"stock", &"")
	gun.finish_refit()
	check(gun.refit_low() == 0.0, "直接裝好時槍不留在低的位置")
	PartShop.fit(&"spread", &"muzzle", &"spread_dragon")
	await physics_frames(3)
	PartShop.fit(&"spread", &"muzzle", &"spread_fork")
	PartShop.fit(&"spread", &"stock", &"spread_sawn")
	await physics_frames(2)
	check(gun.is_refitting(), "還沒裝好就再換，接著換")
	PartShop.fit(&"spread", &"stock", &"")
	player._fire_cooldown_left = 0.0
	PadInput.press(&"shoot")
	await physics_frames(2)
	PadInput.release(&"shoot")
	check(player._fire_cooldown_left > 0.0 and not gun.is_refitting() and not gun._swap.visible, "換到一半照樣開槍，零件直接裝好")
	await physics_frames(50)
	gun.warm(1.0, 0.0)
	check(gun._pump.self_modulate == rig._weapon_sprite.self_modulate, "護木和槍身一樣亮")
	check(gun._hot.visible and gun._hot.self_modulate.r > 0.5 and gun._sparks.has_area(), "電叉開過槍棒子發紅，兩根棒子之間跳電")
	gun.warm(0.0, 0.0)
	check(is_zero_approx(gun._hot.self_modulate.r), "涼了就不紅")
	PartShop.fit(&"spread", &"muzzle", &"")
	var slot := player.loadout.active_slot
	player.loadout.set_ammo(slot, 0, 24)
	await physics_frames(2)
	check(not rig._weapon_glow.visible, "打光子彈燈就熄")
	player.loadout.start_reload()
	var pulled := 0.0
	while player.is_reloading():
		await physics_frames(1)
		var moved := gun._pump.position.x - gun._pump_at.x
		if moved < 0.0:
			check(is_equal_approx(moved, player._visual._input.support_hand.x), "拉護木時後手跟著走")
		pulled = minf(pulled, moved)
	await physics_frames(2)
	check(is_equal_approx(pulled, -gun._pump_travel) and is_zero_approx(gun._pump.position.x - gun._pump_at.x), "換彈時護木拉到底再推回來（%.2f）" % pulled)
	check(rig._weapon_glow.visible, "裝好子彈燈又亮")
	player.loadout.select(player.loadout.equip(load("res://data/weapons/rifle.tres") as WeaponData))
	await physics_frames(2)
	check(not gun._has_pump() and gun._parts[0].visible, "換成別把槍，照原本的零件畫")
	for id: String in ["rifle", "railgun", "smg", "launcher", "laser"]:
		player.loadout.select(player.loadout.equip(load("res://data/weapons/%s.tres" % id) as WeaponData))
		player._visual.rig.animator.readiness.snap_ready()
		await physics_frames(20)
		check(_cradles(rig), "%s 的左手從另一側握住前握把，手指蓋在握把前面" % id)


## 會動的零件：反衝托的簧開槍時壓縮再彈回，連放機蓄力時槍機卡在後面、放開後把彈匣打完。
## 左手托著護木或握住直的前握把：手掌在槍後面、手指在槍前面，握點落在護木的扶握處。
func _cradles(rig: CharacterRig) -> bool:
	var hand := rig._visible_hand_sprite(&"back") as Sprite2D
	var fingers := hand.get_node_or_null(^"Over") as Sprite2D if hand != null else null
	if fingers == null or not fingers.visible:
		return false
	var rest := rig._weapon_sprite.to_global(RigLibrary.vec2(rig.weapon_def()["foregrip"]) + rig._weapon_sprite.offset)
	return hand.z_index < rig._weapon_root.z_index and hand.z_index + fingers.z_index > rig._weapon_root.z_index and rest.distance_to(rig.hand_contact_global(&"back")) < 2.0


func _test_moving_parts() -> void:
	Progression.reset_run()
	var player := _level.player
	player.loadout.select(player.loadout.equip(load(SHOTGUN) as WeaponData))
	for id: StringName in [&"spread_recoil", &"spread_dump", &"spread_dragon"]:
		PartShop.grant(id)
	PartShop.fit(&"spread", &"stock", &"spread_recoil")
	await physics_frames(3)
	var gun := player._visual._weapon_mechanism
	gun.finish_refit()
	check(gun._slides.size() == 1 and is_zero_approx(gun._slides[0].pressed()), "裝上反衝托，簧平常是鬆的")
	var spring := gun._slides[0]
	spring.fired()
	spring.tick(spring._time * spring.PEAK, Color.WHITE)
	check(is_equal_approx(spring._block.position.x, spring._travel) and spring._spring.scale.x < 0.7, "開槍時膠墊頂著、簧壓短（%.2f）" % spring._spring.scale.x)
	check(is_equal_approx(spring._spring.position.x + spring._spring.scale.x * spring._spring.region_rect.size.x, spring._width), "簧還接在槍身上")
	spring.tick(spring._time, Color.WHITE)
	check(is_zero_approx(spring._block.position.x) and is_equal_approx(spring._spring.scale.x, 1.0), "彈回原位")
	PartShop.fit(&"spread", &"action", &"spread_dump")
	PartShop.fit(&"spread", &"muzzle", &"spread_dragon")
	await physics_frames(50)
	check(gun._slides.size() == 2, "兩個會動的零件可以一起裝")
	var weapon := player.loadout.active_weapon()
	check(weapon.charged.shot.projectile.gunfire == weapon.projectile.gunfire and weapon.charged.shot.projectile.status != null, "連放也噴龍息口的火")
	var slot := player.loadout.active_slot
	player.loadout.set_ammo(slot, 6, 24)
	player.teleport_to(Vector2(400.0, FLOOR))
	player._fire_cooldown_left = 0.0
	PadInput.press(&"shoot")
	await physics_frames(60)
	check(player.charged.is_ready() and player.loadout.mag_in(slot) == 5, "蓄好了")
	check(gun._slides[0]._held == 1.0 or gun._slides[1]._held == 1.0, "蓄力時槍機卡在後面")
	var from := player.global_position.x
	PadInput.release(&"shoot")
	await physics_frames(50)
	check(player.loadout.mag_in(slot) == 0 or player.is_reloading(), "放開後全部打完（剩 %d 發）" % player.loadout.mag_in(slot))
	var slid := absf(player.global_position.x - from)
	check(slid > 12.0 and slid < 90.0, "後座把人往後頂（%.0f 像素）" % slid)
	for part_slot in PartData.GUN_SLOTS:
		PartShop.fit(&"spread", part_slot, &"")
	await physics_frames(50)
	check(gun._slides.is_empty(), "拆下來就沒有會動的那幾塊")


func _test_tricks() -> void:
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	await physics_frames(3)
	Progression.reset_run()
	Progression.add_credits(5000)
	PartShop.add_materials(200, 9)
	var player := _level.player
	player.loadout.equip(load(SHOTGUN) as WeaponData)
	var slot := player.loadout.find_slot(&"spread")
	check(PartShop.buy_block(&"spread_recoil") == PartShop.Block.NOT_SOLD and PartShop.grant(&"spread_recoil"), "孤品買不到，撿得到")
	check((await _air_shot(1, Vector2.DOWN)).y < -200.0, "空中往下打，把自己往上推")
	check((await _air_shot(1, Vector2.RIGHT)).x < -250.0 and (await _air_shot(2, Vector2.RIGHT)).x > -150.0, "往旁邊打把自己往後推，落地前只有一次")
	check((await _air_shot(1, Vector2.DOWN, 200.0)).y > -150.0, "第一級停不住掉落")
	PartShop.upgrade(&"spread_recoil")
	check((await _air_shot(1, Vector2.DOWN, 200.0)).y < -200.0, "第二級往下打先停住掉落")
	PartShop.upgrade(&"spread_recoil")
	check((await _air_shot(2, Vector2.RIGHT)).x < -250.0, "第三級落地前可以推兩次")
	check(is_zero_approx((await _air_shot(2, Vector2.DOWN, 200.0)).y), "第二次只停住掉落，不再往上抬")
	var sprung := await _highest(false)
	PartShop.fit(&"spread", &"stock", &"")
	var heavy := await _highest(true)
	var plain := await _highest(false)
	print("PARTS jump plain=%.0f heavy=%.0f spring=%.0f" % [plain, heavy, sprung])
	check(sprung <= heavy + 1.0, "反衝托跳得不比原本的重彈高（平常 %.0f、重彈 %.0f、反衝托 %.0f）" % [plain, heavy, sprung])
	PartShop.fit(&"spread", &"stock", &"spread_recoil")
	PartShop.upgrade(&"spread_recoil")
	var behind := _spawn("grunt", 40)
	player.teleport_to(Vector2(400.0, FLOOR))
	behind.position.x = 376.0
	await physics_frames(3)
	player.aim_dir = Vector2.RIGHT
	player._fire_cooldown_left = 0.0
	player.loadout.set_ammo(slot, 6, 24)
	check(player._try_fire() and behind.velocity.x < -50.0, "第四級把背後的人推開（%.0f）" % behind.velocity.x)
	behind.queue_free()

	PartShop.buy(&"spread_sawn")
	PartShop.fit(&"spread", &"stock", &"spread_sawn")
	player.loadout.select(0)
	player._fire_cooldown_left = 1.0
	player._shot_due.clear()
	player.loadout.select(slot)
	check(is_zero_approx(player._fire_cooldown_left), "換到鋸掉的托，不用等上一把")
	player._try_fire()
	player.loadout.select(0)
	player._fire_cooldown_left = 0.1
	player.loadout.select(slot)
	check(player._shot_due[&"spread"] > Engine.get_physics_frames(), "自己上一發的間隔照算")
	for owned: bool in [false, true]:
		if owned:
			PartShop.upgrade(&"spread_sawn")
		player.loadout.set_ammo(slot, 1, 24)
		player.loadout.start_reload()
		player.state = Player.State.NORMAL
		player._dash_cooldown_left = 0.0
		player._try_dash(1.0)
		check(player.loadout.is_reloading() == owned, "滑步%s換彈" % ("不中斷" if owned else "會中斷"))
		await physics_frames(30)

	PartShop.buy(&"spread_long_tube")
	for level: int in [1, 2]:
		if level == 2:
			PartShop.upgrade(&"spread_long_tube")
		player.loadout.set_ammo(slot, 0, 24)
		player.loadout.start_reload()
		player.loadout._reload_left = player.loadout._reload_total * 0.4
		var ready := player.loadout.consume_ammo()
		check(ready == (level == 2) and player.loadout.reserve_in(slot) + player.loadout.mag_in(slot) == (23 if ready else 24), "長彈倉第 %d 級裝到一半%s開槍，子彈沒有變多" % [level, "能" if ready else "不能"])
	check(player.loadout.active_weapon().magazine_size == 8, "長彈倉裝八發")
	await _test_break_reload(slot)

	PartShop.buy(&"spread_choke")
	PartShop.upgrade(&"spread_choke")
	check(player.loadout.active_weapon().projectile.wear == 2 and player.loadout.active_weapon().spread_degrees < 20.0, "收束口第二級部位壞得快一倍")
	check(player.charged.move_scale() == 1.0 and Progression.parts.fitted(&"spread", &"action") == &"spread_slug", "槍本來就有重彈機")
	PartShop.upgrade(&"spread_slug")
	check(player.charged.move().move_scale == 1.0 and PartShop.refund(&"spread_slug") and player.charged.move().move_scale < 1.0, "重彈機升級、退回")
	Progression.reset_run()
	player.loadout.retune()


## 裝到一半按開槍：槍先抬平再打，點一下就放開也打得出去，等不超過 0.1 秒；每一發手都推一次。
func _test_break_reload(slot: int) -> void:
	var player := _level.player
	var gun := player._visual._weapon_mechanism
	await physics_frames(60)
	player.loadout.set_ammo(slot, 0, 24)
	player._fire_cooldown_left = 0.0
	AimInput._last_stick_dir = Vector2.RIGHT
	player.loadout.start_reload()
	var pushes := 0
	var was := 0.0
	while player.loadout.shells_pushed() < 4.5:
		await physics_frames(1)
		if gun._shell < was:
			pushes += 1
		was = gun._shell
	check(pushes == 4 and gun.shell_hand().length() > 4.0, "裝四發，手推了四次（%d）" % pushes)
	var lowered := player._visual.rig.weapon_root().global_rotation
	PadInput.press(&"shoot")
	await physics_frames(2)
	PadInput.release(&"shoot")
	check(player.loadout.mag_in(slot) == 4 and not player.is_reloading(), "按下去先停手，還沒開火")
	var waited := 2
	while player.loadout.mag_in(slot) == 4 and waited < 30:
		await physics_frames(1)
		waited += 1
	var level := player._visual.rig.weapon_root().global_rotation
	check(player.loadout.mag_in(slot) == 3 and waited <= 7, "放開按鍵也打得出去，等了 %d 格" % waited)
	check(absf(angle_difference(level, player.aim_dir.angle())) < 0.35 and absf(angle_difference(level, lowered)) > 0.4, "開火時槍已經抬平（%.2f，原本 %.2f）" % [level, lowered])
	await physics_frames(60)


## 原地跳起來、在最有利的時候往下開槍，能到多高（像素）；heavy 用重彈。
func _highest(heavy: bool) -> float:
	var player := _level.player
	var best := 0.0
	for shoot_at: float in [-380.0, -200.0, 0.0]:  # 剛起跳、一半、最高點
		player.velocity = Vector2.ZERO
		player.teleport_to(Vector2(400.0, FLOOR))
		await physics_frames(12)
		PadInput.press(&"jump")  # 按住跳：最高點會多停一下
		await physics_frames(2)
		var shots := 0
		for i in 90:
			await physics_frames(1)
			best = maxf(best, FLOOR - player.global_position.y)
			if shots < 2 and player.velocity.y >= (shoot_at if shots == 0 else 0.0):
				shots += 1
				var held := player.loadout.active_weapon()
				if not heavy:
					player._kick_back(held, held, Vector2.DOWN)
				elif shots == 1:
					player._kick_back(held.charged.shot, held, Vector2.DOWN)
		PadInput.release(&"jump")
	return best


## 站在半空往 direction 打 shots 槍，回傳最後一槍之後的速度。
func _air_shot(shots: int, direction: Vector2, falling := 0.0) -> Vector2:
	var player := _level.player
	player.velocity = Vector2.ZERO
	player.teleport_to(Vector2(400.0, FLOOR))
	await physics_frames(12)
	player.teleport_to(Vector2(400.0, FLOOR - 150.0))
	await physics_frames(2)
	for i in shots:
		player.velocity = Vector2(0.0, falling)
		player.aim_dir = direction
		player._fire_cooldown_left = 0.0
		player.loadout.set_ammo(player.loadout.active_slot, 6, 24)
		player._try_fire()
	return player.velocity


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
