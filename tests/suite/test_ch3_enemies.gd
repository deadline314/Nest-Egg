class_name Chapter3EnemiesSuite
extends EnemySuiteBase
## 第三章（晴岸）的敵人：抽水巡檢器、絕緣巡檢器（NE-272）與頭目守門人 JANUS（NE-271）。
## 預兆時間、看得懂的應對（跳過亮線、蹲過水平脈衝、站上吊軌上方就安全）、圖鑑卡片、三種難度都能擊敗，
## 以及第三章關卡的擺放（只在預留的戰鬥區、每場最多三個、安全區沒有敵人）。

const PUMP_PATH := "res://data/enemies/pump_inspector.tres"
const INSULATION_PATH := "res://data/enemies/insulation_inspector.tres"
const ALL: Array[String] = [PUMP_PATH, INSULATION_PATH]
const CH3_LEVELS: Array[String] = ["ch3_pawnshop", "ch3_plaza", "ch3_pump", "ch3_mezzanine", "ch3_clinic", "ch3_gate_hall", "ch3_glass_edge", "ch3_showroom", "ch3_office_hall"]
## 每張地圖的普通敵人數（頭目另算）；沒列的地圖是安全區，一個都不能有。
const EXPECTED_COUNTS := {"ch3_pump": 3, "ch3_mezzanine": 2}
## 吊軌在地面上方多高（像素）：測試場地沒有天花板，直接懸空生成。
const RAIL_ABOVE := 80.0


func run() -> void:
	_test_data()
	_test_pump_turns_as_one()
	await _test_pump_telegraph_and_path()
	await _test_pump_ignores_player_above()
	await _test_pump_patrol_stays_home()
	await _test_pump_ram_unlocks_card()
	await _test_insulation_crouch_and_stand()
	await _test_insulation_safe_above_rail()
	_test_ch3_placement()
	await check_defeatable_on_every_difficulty(ALL)
	preload("res://tests/helpers/janus_config_checks.gd").run(self)
	_test_janus_data()
	await _test_janus_wakes_after_intro()
	await _test_janus_person_protected()
	await GatekeeperFightChecks.run(self)


func _test_data() -> void:
	check_enemy_data(ALL, [&"pump_inspector_ram", &"pump_inspector_contact", &"insulation_pulse", &"insulation_inspector_contact"])
	var pump := load(PUMP_PATH) as EnemyData
	var insulation := load(INSULATION_PATH) as EnemyData
	check(is_equal_approx(pump.telegraph_time, 0.7), "the pump inspector lights the floor for about 0.7 s (%.2f)" % pump.telegraph_time)
	check(is_equal_approx(insulation.telegraph_time, 0.8), "the insulation inspector charges for about 0.8 s (%.2f)" % insulation.telegraph_time)
	check(pump.attack_category != insulation.attack_category, "one inspector is melee and the other ranged")
	check(not insulation.uses_gravity and insulation.knockback_scale == 0.0, "the insulation inspector hangs from its rail and is not knocked off it")
	for path in ALL:
		var data := load(path) as EnemyData
		check(ResourceLoader.exists(EnemyVfx.PATH % String(data.id)), "%s has its own effects file" % data.id)
		check(not data.is_boss and not data.persists_damage, "%s is an ordinary enemy" % data.id)
		check(data.creature_skin == String(data.id), "%s uses its own creature part source" % data.id)


## 抽水巡檢器轉身：車身、底盤、輪子每一格都朝同一邊、一樣寬。
func _test_pump_turns_as_one() -> void:
	var pump := PartCreature.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(pump)
	pump.setup("pump_inspector")
	pump.animate(1.0 / 60.0, &"patrol", Vector2.ZERO, 1)
	var apart := 0
	for i in 40:
		pump.animate(1.0 / 60.0, &"patrol", Vector2.ZERO, -1)
		var body := pump.joint_of("body").global_transform.x.x
		if absf(body - pump.joint_of("track").global_transform.x.x) > 0.02:
			apart += 1
	check(apart == 0, "the pump inspector's body and chassis turn around together (%d frames apart)" % apart)
	pump.free()


## 抽水巡檢器：同一層、在攻擊距離內就預兆（地上亮線），路線停在牆前；衝撞不超過亮線的終點。
func _test_pump_telegraph_and_path() -> void:
	await open_level(26.0)
	var pump := spawn(PUMP_PATH, 20.0) as PumpInspector
	await physics_frames(2)
	check(pump.creature != null and pump.creature.part_names() == PackedStringArray(["body", "track", "wheel"]),
		"the pump loads all its dedicated parts (%s)" % (pump.creature.part_names() if pump.creature != null else PackedStringArray()))
	check(await wait_state(pump, &"windup", 120), "the pump inspector starts its telegraph when the player is close on the same floor")
	var end_x: float = pump.get("_ram_end_x")
	var wall_x := 30.0 * 16.0
	check(end_x + pump.data.body_size.x * 0.5 <= wall_x + 0.5, "the lit path stops before the cover wall (end %.1f, wall %.1f)" % [end_x, wall_x])
	check(absf(end_x - pump.global_position.x) <= pump.data.ability_radius + 0.5, "the lit path is a short ram (%.1f px)" % absf(end_x - pump.global_position.x))
	var windup_frames := 0
	while pump.fsm.is_in(&"windup") and windup_frames < 120:
		windup_frames += 1
		await physics_frames(1)
	var seconds := windup_frames / float(Engine.physics_ticks_per_second)
	check(seconds >= 0.6, "the floor lights up long enough to react (%.2f s)" % seconds)
	var furthest := pump.global_position.x
	for i in 90:
		if not (pump.fsm.is_in(&"ram") or pump.fsm.is_in(&"recover")):
			break  # 喘息結束後牠會重新巡邏、下一次預兆另畫一條線
		furthest = maxf(furthest, pump.global_position.x)
		await physics_frames(1)
	check(furthest <= end_x + 2.0, "the ram never goes past the lit path (%.1f vs %.1f)" % [furthest, end_x])
	await end_level(level)


## 沒看到玩家時只在出生點附近巡邏，不會晃出戰鬥區。
func _test_pump_patrol_stays_home() -> void:
	await open_level(3.0)
	place_player(3.0, 12 * 16.0)
	var pump := spawn(PUMP_PATH, 42.0) as PumpInspector
	var furthest := 0.0
	for i in 360:
		await physics_frames(1)
		furthest = maxf(furthest, absf(pump.global_position.x - 42.0 * 16.0))
	check(furthest <= PumpInspector.PATROL_RANGE + 8.0, "the pump inspector patrols near its post (%.0f px)" % furthest)
	await end_level(level)


## 玩家站在上方平台：不同一層，不出招（上橋與照護步道就是這樣繞過牠）。
func _test_pump_ignores_player_above() -> void:
	await open_level(53.0)
	place_player(53.0, 16 * 16.0)
	var pump := spawn(PUMP_PATH, 47.0) as PumpInspector
	var started := false
	for i in 120:
		await physics_frames(1)
		started = started or pump.fsm.is_in(&"windup") or pump.fsm.is_in(&"ram")
	check(not started, "the pump inspector never rams a player standing on the platform above")
	await end_level(level)


func _test_pump_ram_unlocks_card() -> void:
	await open_level(14.0)
	level.player.health.setup(1, 0.0)
	spawn(PUMP_PATH, 8.0)
	await expect_codex_unlock(&"pump_inspector_ram", "the pump inspector ram", 300)
	await end_level(level)


## 絕緣巡檢器：探頭降到玩家胸口、水平打出脈衝；蹲下就從頭上過去，站著會被打到。
func _test_insulation_crouch_and_stand() -> void:
	await open_level(44.0)
	var inspector := spawn(INSULATION_PATH, 40.0, FLOOR_Y - RAIL_ABOVE) as InsulationInspector
	await physics_frames(2)
	check(await wait_state(inspector, &"charge", 180), "the insulation inspector charges when the player stands below its rail")
	while inspector.fsm.is_in(&"charge") and not inspector.is_locked():
		await physics_frames(1)
	var probe := inspector.creature.joint_of("probe") if inspector.creature != null else null
	check(probe != null and probe.global_position.distance_to(inspector._probe_point()) < 0.05,
		"the lowered probe artwork follows the live hit and pulse origin")
	var height := inspector.probe_height_above_floor()
	check(height > Player.CROUCH_HEIGHT + 2.0 and height < Player.BODY_SIZE.y - 2.0,
			"the locked pulse is above a crouching player and inside a standing one (%.1f px above the floor)" % height)
	PadInput.press(&"move_down")
	var before := level.player.health.current
	for i in 60:
		await physics_frames(1)
	PadInput.release(&"move_down")
	check(level.player.health.current == before, "crouching under the pulse avoids it")
	level.player.health.setup(1, 0.0)
	await expect_codex_unlock(&"insulation_pulse", "the insulation pulse", 400)
	await end_level(level)


## 玩家在吊軌上方（照護步道、上橋）：不充電。
func _test_insulation_safe_above_rail() -> void:
	await open_level(53.0)
	place_player(53.0, 16 * 16.0)
	var inspector := spawn(INSULATION_PATH, 53.0, FLOOR_Y - 40.0) as InsulationInspector
	var charged := false
	for i in 150:
		await physics_frames(1)
		charged = charged or inspector.fsm.is_in(&"charge")
	check(not charged, "a player above the rail is out of the inspector's reach")
	await end_level(level)


## 第三章擺放：泵室與夾層的遭遇只在預留的戰鬥區，每場最多三個、近戰與遠距最多各一；其他地圖（安全區）沒有普通敵人。
func _test_ch3_placement() -> void:
	var design: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/ch3_design.json"))
	for ident in CH3_LEVELS:
		var layout := LevelBuilder.parse(load("res://data/levels/%s.tres" % ident) as LevelData)
		var zones: Array = (design["areas"] as Dictionary).get(ident.trim_prefix("ch3_"), {}).get("encounters", [])
		var count := 0
		for spawn: Dictionary in layout.spawns:
			var enemy := spawn["resource"] as EnemyData
			if enemy == null or enemy.is_boss or enemy.id == &"janus":
				continue  # 頭目另外檢查
			count += 1
			check(enemy.id == &"pump_inspector" or enemy.id == &"insulation_inspector", "%s only uses this chapter's inspectors (%s)" % [ident, enemy.id])
			var cell: Vector2i = spawn["cell"]
			var inside := false
			for zone: Dictionary in zones:
				inside = inside or (cell.x >= int(zone["x0"]) and cell.x <= int(zone["x1"]))
			check(inside, "%s: %s at column %d stands inside a reserved combat zone" % [ident, enemy.id, cell.x])
			check(PlacementChecks.first_encounter_clear(layout, cell), "%s: %s at column %d has room on its left" % [ident, enemy.id, cell.x])
		check(count == int(EXPECTED_COUNTS.get(ident, 0)), "%s places %d ordinary enemies (expected %d)" % [ident, count, int(EXPECTED_COUNTS.get(ident, 0))])
		for zone: Dictionary in zones:
			var members: Array = zone.get("members", [])
			check(members.size() <= 3 and members.count("抽水巡檢器") <= 1 and members.count("絕緣巡檢器") <= 1,
					"%s / %s keeps at most three on screen, one melee and one ranged (%s)" % [ident, zone["name"], members])


# ---------------------------------------------------------------------------
# 守門人 JANUS（NE-271）
# ---------------------------------------------------------------------------

const JANUS_PATH := "res://data/enemies/janus.tres"
const JANUS_TILE := 40.0
const JANUS_FLAGS: Array[StringName] = [&"ch3_janus_intro_seen", &"ch3_janus_disabled", &"ch3_janus_shield_misses",
		&"ch3_janus_comm_broken", &"ch3_janus_device_stability", &"ch3_janus_lost_once"]


func _clear_janus_flags() -> void:
	for flag in JANUS_FLAGS:
		GameState.world_flags.erase(String(flag))


func _spawn_janus(player_tile: float, awake := true) -> JanusBoss:
	await open_level(player_tile)
	_clear_janus_flags()
	if awake:
		GameState.set_flag(&"ch3_janus_intro_seen", true, false)
	var janus := spawn(JANUS_PATH, JANUS_TILE) as JanusBoss
	await physics_frames(2)
	return janus


func _janus_hit(janus: JanusBoss, part: StringName, from_x: float, projectile := true, amount := 1) -> Hurtbox.Result:
	var box: Hurtbox = janus._parts_by_id.get(part, janus.hurtbox) if part != &"" else janus.hurtbox
	var info := DamageInfo.create(amount, Combat.Team.PLAYER, &"test")
	info.ignore_invulnerability = true
	info.is_projectile = projectile
	info.origin = Vector2(from_x, janus.global_position.y - 24.0)
	info.knockback = Vector2(signf(janus.global_position.x - from_x) * 100.0, 0)
	return box.receive(info)


func _test_janus_data() -> void:
	var pattern := BossPattern.parse(JSON.parse_string(FileAccess.get_file_as_string("res://data/bosses/janus.json")), "janus.json", true)
	check(pattern.errors.is_empty(), "the gatekeeper's boss data reads cleanly: %s" % [pattern.errors])
	check(pattern.bar_name == "門禁工作架", "the boss bar is the machine, not the man's life")
	check(pattern.gate_channel == &"ch3_janus_down", "shutting him down opens the ch3_janus_down channel")
	for phase in 3:
		check(pattern.phases[phase]["ends_on"] == [&"bolts", &"comm", &""][phase], "stage %d ends on its own event" % (phase + 1))
	check(float(pattern.moves[&"shove"]["telegraph"]) >= 0.6, "the shove can be seen coming")
	for id: StringName in [&"scan", &"scan_again"]:
		check(float(pattern.moves[id]["telegraph"]) >= 0.7, "%s is telegraphed" % id)
	var low := float(pattern.moves[&"scan_again"]["params"]["height"])
	var high := float(pattern.moves[&"scan_again"]["params"]["return_height"])
	check(low < 12.0, "the low scan line can be jumped (%.0f px above the floor)" % low)
	check(high > Player.CROUCH_HEIGHT + 3.0 and high < Player.BODY_SIZE.y - 3.0, "the high scan line passes over a crouching player and hits a standing one (%.0f px)" % high)
	var data := load(JANUS_PATH) as EnemyData
	check(data.validate().is_empty() and data.rig_skin == "janus", "the gatekeeper uses his own character art")
	check(not data.is_boss and data.credit_value <= 1, "the gatekeeper does not end the level and is not a source of money")
	for card: StringName in [&"janus_shield_bash", &"janus_scan", &"janus_scan_rewind"]:
		check(DefeatCodex.has_card(card), "the gatekeeper's %s has a defeat card" % card)
	check(ResourceLoader.exists(EnemyVfx.PATH % "janus"), "the gatekeeper has his own effects file")


func _test_janus_wakes_after_intro() -> void:
	var janus := await _spawn_janus(JANUS_TILE - 8.0, false)
	check(janus.gantry != null and janus.rig != null, "the gantry and the man are separate artwork")
	await physics_frames(20)
	check(janus.fsm.is_in(&"dormant"), "before the C10 intro the gatekeeper does not fight")
	var names: Array[String] = []
	var on_start := func(boss_name: String, _max: int) -> void: names.append(boss_name)
	EventBus.boss_started.connect(on_start)
	GameState.set_flag(&"ch3_janus_intro_seen", true, false)
	await physics_frames(10)
	EventBus.boss_started.disconnect(on_start)
	check(janus.is_awake() and names.has("門禁工作架"), "after the intro he wakes and the bar reads 門禁裝置穩定度 (%s)" % [names])
	check(not Story.was_seen(&"ch3_c11_defeat_hint"), "no defeat hint before the player has lost to him")
	level.player.health.take_damage(lethal_to_player())
	await physics_frames(5)
	check(GameState.has_flag(&"ch3_janus_lost_once"), "losing to him is remembered")
	await end_level(level)
	var again := await _spawn_janus(JANUS_TILE - 8.0, false)
	GameState.set_flag(&"ch3_janus_lost_once", true, false)
	GameState.set_flag(&"ch3_janus_intro_seen", true, false)
	await physics_frames(10)
	check(again.is_awake() and Story.was_seen(&"ch3_c11_defeat_hint"), "after the first defeat, meeting him again plays the defeat hint")
	_clear_janus_flags()
	await end_level(level)


func lethal_to_player() -> DamageInfo:
	var info := DamageInfo.create(999, Combat.Team.ENEMY, &"janus_shield_bash")
	info.ignore_invulnerability = true
	info.bypass_guard = true
	return info


## 人物是保護區：打到身體（子彈、近戰）都被擋下、穩定度不變；完整的盾架也擋子彈。
func _test_janus_person_protected() -> void:
	var janus := await _spawn_janus(JANUS_TILE - 6.0)
	var before := janus.health.current
	var front := janus.global_position.x + janus.facing * 60.0
	check(_janus_hit(janus, &"", front, true, 5) == Hurtbox.Result.BLOCKED, "a bullet on the man is blocked")
	check(_janus_hit(janus, &"", front, false, 5) == Hurtbox.Result.BLOCKED, "a melee hit on the man is blocked")
	check(janus.health.current == before, "nothing hurt the man or the device (%d/%d)" % [janus.health.current, before])
	await end_level(level)
