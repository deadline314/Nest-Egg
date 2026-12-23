class_name Chapter1EnemiesSuite
extends EnemySuiteBase
## 第一章（傘）的敵人（ST-7）：清掃兵、收帳人（槍手、打手）與迷你頭目看門狗。
## 資料與圖鑑卡片、音效與特效檔、三種難度都能擊敗；看門狗不鎖場、血量保留、打倒後升起隔牆而不結束章節。

const SWEEPER_PATH := "res://data/enemies/sweeper.tres"
const GUNNER_PATH := "res://data/enemies/collector_gunner.tres"
const BRUTE_PATH := "res://data/enemies/collector_brute.tres"
const WATCHDOG_PATH := "res://data/enemies/watchdog.tres"
const INSPECTOR_PATH := "res://data/enemies/ch1_inspector.tres"
const ALL: Array[String] = [SWEEPER_PATH, GUNNER_PATH, BRUTE_PATH, WATCHDOG_PATH, INSPECTOR_PATH]


func run() -> void:
	_test_data()
	await _test_watchdog_flow()
	await _test_inspector_restores_visual_armor()
	await _test_inspector_grab()
	_test_watchdog_pattern_data()
	_test_boss_display_language()
	await _test_boss_combat_notices()
	_test_framework_extensions()
	await _test_watchdog_habits()
	await _test_watchdog_leash_yank()
	await _test_watchdog_keeps_run_up()
	await _test_watchdog_phases()
	await _test_watchdog_missiles_dodgeable()
	await _test_watchdog_melee_windows()
	await _test_watchdog_rhythm()
	await _test_watchdog_airborne_shift()
	await _test_watchdog_chain_snap()
	await _test_watchdog_rampage_crash()
	await _test_watchdog_crate()
	_test_watchdog_paws_grounded()
	await _test_watchdog_phase_gate()
	await _test_hit_box_offset()
	_test_white_armor_light_cap()
	await _test_spoken_boss_hint()
	_test_watchdog_motion()
	await check_defeatable_on_every_difficulty(ALL)


func _test_data() -> void:
	check_enemy_data(ALL, [&"sweeper_shot", &"sweeper_contact", &"collector_shot", &"collector_gunner_contact", &"collector_brute_contact", &"watchdog_contact", &"ch1_inspector_contact", &"ch1_inspector_grab"])
	for path in ALL:
		var data := load(path) as EnemyData
		check(CharacterSounds.name_for(data.id, &"death") != &"", "%s has a death sound through its profile" % data.id)
		check(ResourceLoader.exists(EnemyVfx.PATH % String(data.id)), "%s has its own effects file" % data.id)
		check(not data.is_boss, "%s is not a level-ending boss" % data.id)
	check(CharacterSounds.validate().is_empty(), "the character sound table is valid after adding the chapter 1 roster: %s" % [CharacterSounds.validate()])
	var watchdog := load(WATCHDOG_PATH) as EnemyData
	check(watchdog.persists_damage, "the watchdog keeps its wounds")
	check(watchdog.max_health < load("res://data/enemies/warden.tres").max_health, "the watchdog is weaker than the warden")
	for path in [SWEEPER_PATH, GUNNER_PATH, BRUTE_PATH]:
		check(not (load(path) as EnemyData).persists_damage, "an ordinary enemy does not keep its wounds: %s" % path)
	var sweeper := load(SWEEPER_PATH) as EnemyData
	var collector := load(GUNNER_PATH) as EnemyData
	check(collector.max_health > sweeper.max_health and collector.attack_cooldown >= sweeper.attack_cooldown, "the collector gunner is tougher and slower than a sweeper")


## 看門狗：睡到玩家靠近、不發出 boss_defeated、打倒後打開 watchdog_gate、受傷的血量可還原。
func _test_watchdog_flow() -> void:
	await open_level(8.0)
	level.player.health.setup(999, 0.0)
	var toggled: Array[StringName] = []
	var defeated: Array[bool] = []
	var on_toggle := func(channel: StringName, active: bool) -> void:
		if active:
			toggled.append(channel)
	var on_defeated := func() -> void: defeated.append(true)
	EventBus.mechanism_toggled.connect(on_toggle)
	EventBus.boss_defeated.connect(on_defeated)
	var dog := spawn(WATCHDOG_PATH, 70.0) as Enemy
	check(dog.fsm.is_in(&"dormant"), "the watchdog sleeps until the player comes close")
	dog.restore_lost_health(10)
	check(dog.health.current == dog.health.max_health - 10, "saved damage is restored (%d)" % dog.health.current)
	check(dog.lost_health() == 10, "lost health is reported for saving")
	dog.restore_lost_health(9999)
	check(dog.health.current == 1, "restored damage never kills it on arrival (%d)" % dog.health.current)
	place_player(58.0)
	for i in 120:
		await physics_frames(1)
		if not dog.fsm.is_in(&"dormant"):
			break
	check(not dog.fsm.is_in(&"dormant"), "it wakes when the player comes close")
	dog.hurtbox.receive(lethal())
	for i in 60 * 4:
		await physics_frames(1)
		if toggled.has(&"watchdog_gate"):
			break
	await physics_frames(60)
	check(is_instance_valid(dog) and dog.is_dying() and dog.modulate.a > 0.9, "its wreck stays on the floor after the last blast")
	for i in 60 * 4:
		await physics_frames(1)
		if not is_instance_valid(dog):
			break
	check(not is_instance_valid(dog), "the wreck is gone a few seconds later")
	await physics_frames(2)
	check(toggled.has(&"watchdog_gate"), "defeating it raises the bulkhead %s" % [toggled])
	check(not toggled.has(&"custodian_gate"), "it does not touch the chapter 2 gate")
	check(defeated.is_empty(), "defeating the watchdog does not end the level")
	EventBus.mechanism_toggled.disconnect(on_toggle)
	EventBus.boss_defeated.disconnect(on_defeated)
	await end_level(level)


## 督察的揪領子（NE-561）：只在玩家貼著他時出；預兆夠長；抓到就拖過來推開（格擋擋不住），
## 預兆中退出範圍就抓空、收招硬直；預兆中打頭會打斷。
func _test_inspector_grab() -> void:
	await open_level(48.0)
	var inspector := spawn(INSPECTOR_PATH, 50.0) as Enemy
	var player := level.player
	player.health.setup(20, 0.0)
	var params := (load(INSPECTOR_PATH) as EnemyData).behavior_params
	check(float(params.get("grab_telegraph", 0.0)) >= 0.5, "the collar grab is telegraphed for at least half a second")
	check(DefeatCodex.has_card(StringName(str(params.get("grab_source", "")))), "the collar grab has its own defeat card")
	check((inspector.call(&"_grab_info", player) as DamageInfo).bypass_guard, "blocking does not stop a grab")
	# 一、站著不動：被抓、拖過去、推開。
	player.global_position = Vector2(inspector.global_position.x - 30.0, inspector.global_position.y)
	var before := player.health.current
	check(await wait_state(inspector, &"grab_windup", 180), "standing next to him draws the collar grab")
	check(await wait_state(inspector, &"shove", 120), "standing still gets him a grip and a shove")
	await physics_frames(2)
	check(player.health.current == before - int(params["grab_damage"]), "the shove costs %d health (%d -> %d)" % [int(params["grab_damage"]), before, player.health.current])
	await wait_state(inspector, &"patrol", 240)
	# 二、預兆中往後退出範圍：抓空，收招硬直。
	inspector.set(&"_grab_cooldown", 0.0)
	await physics_frames(30)
	player.global_position = Vector2(inspector.global_position.x + inspector.facing * 30.0, inspector.global_position.y)
	check(await wait_state(inspector, &"grab_windup", 240), "he winds up the grab again when the player is close")
	player.global_position.x = inspector.global_position.x + inspector.facing * 120.0
	before = player.health.current
	check(await wait_state(inspector, &"recover", 120), "backing out of reach makes him grab air and stagger in recovery")
	check(player.health.current == before, "the whiffed grab does no damage")
	await wait_state(inspector, &"patrol", 240)
	# 三、預兆中打頭：縮手，取消。
	inspector.set(&"_grab_cooldown", 0.0)
	player.global_position = Vector2(inspector.global_position.x + inspector.facing * 30.0, inspector.global_position.y)
	check(await wait_state(inspector, &"grab_windup", 240), "a third windup for the head-shot check")
	var head: Hurtbox
	for child in inspector.hurtbox.get_children():
		if child is Hurtbox and (child as Hurtbox).part_id == &"head":
			head = child
	var info := DamageInfo.create(1, Combat.Team.PLAYER, &"test")
	info.is_projectile = true
	info.ignore_invulnerability = true
	check(head != null and head.receive(info) == Hurtbox.Result.DAMAGED, "the head can be shot during the windup")
	await physics_frames(1)
	check(inspector.fsm.is_in(&"recover"), "a head shot during the windup cancels the grab")
	await end_level(level)


func _test_inspector_restores_visual_armor() -> void:
	await open_level(8.0)
	var inspector := spawn(INSPECTOR_PATH, 50.0) as Enemy
	var armor := inspector.rig.armor_count()
	var debris := RigDebris._active
	var lost := int(inspector.health.max_health * 0.5)
	inspector.restore_lost_health(lost)
	check(armor == 4 and inspector.health.current == 14 and inspector.rig._armor_visible == 2,
			"restoring the wounded Inspector also restores its two remaining armor groups")
	inspector.restore_lost_health(lost)
	check(inspector.rig._armor_visible == 2 and RigDebris._active == debris,
			"restoring the same armor does not replay armor debris")
	await end_level(level)


# ---------------------------------------------------------------------------
# 看門狗的打法（NE-253）：資料、攻擊習慣、鍊子與背部電源、階段、死後保留、預兆可躲
# ---------------------------------------------------------------------------

const DOG_TILE := 52.0
const PISTOL_SHOT := "res://data/projectiles/pistol_shot.tres"


func _test_boss_combat_notices() -> void:
	await open_level(9.0)
	var original := Story.language
	var notices: Array[String] = []
	var record := func(text: String) -> void: notices.append(text)
	var dog := spawn(WATCHDOG_PATH, DOG_TILE) as PatternBoss
	var warden := spawn("res://data/enemies/warden.tres", DOG_TILE + 3.0)
	var reclaimer := spawn("res://data/enemies/reclaimer.tres", DOG_TILE + 6.0)
	var hit := DamageInfo.create(1, Combat.Team.PLAYER, &"boss_copy")
	for language: String in ["zh", "ja", "en"]:
		Story.set_language(language)
		notices.clear()
		EventBus.toast_requested.connect(record)
		dog._armor_hinted = false
		dog._on_blocked(hit)
		dog._on_blocked(hit)
		warden._phase_shift_enter()
		reclaimer._phase_shift_enter()
		EventBus.toast_requested.disconnect(record)
		var expected := {"zh": "發橙光的地方", "ja": "橙色に光る所", "en": "glowing orange parts"}
		check(notices.size() == 3 and notices[0].contains(expected[language]),
				"%s emits a usable armor hint exactly once" % language)
		check(notices.size() == 3 and notices[1].begins_with(warden.data.display_name_for(language))
				and notices[2].begins_with(reclaimer.data.display_name_for(language)),
				"%s phase notices use the same names as the boss bars" % language)
	Story.set_language(original)
	await end_level(level)


func _test_boss_display_language() -> void:
	var expected := {
		"watchdog": ["Watchdog", "番犬"], "yong": ["Rash", "勇"], "janus": ["Gatekeeper", "門番"],
		"warden": ["Warden", "監督官 WARDEN"], "reclaimer": ["Reclaimer", "回収員 RECLAIMER"],
		"custodian": ["Custodian", "看守長"],
	}
	for id: String in expected:
		var enemy := load("res://data/enemies/%s.tres" % id) as EnemyData
		check(enemy.display_name_for("en") == expected[id][0] and enemy.display_name_for("ja") == expected[id][1],
				"%s has the expected English and Japanese health bar names" % id)
		check(enemy.display_name_for("zh") == enemy.display_name and enemy.display_name_for("unsupported") == enemy.display_name,
				"%s preserves the authored name and unsupported-language fallback" % id)
	var janus := BossPattern.load_for(&"janus")
	check(janus.bar_name_for("ja", "門番") == "門禁装置の安定度" and janus.bar_name_for("en", "Gatekeeper") == "Gate frame stability",
			"Janus names the machine instead of the person")
	var watchdog := BossPattern.load_for(&"watchdog")
	check(watchdog.bar_name_for("en", "Watchdog") == "Watchdog", "the unlabelled pattern uses its translated enemy name")
	check(watchdog.unlock_message_for("en") == "The partition lifted." and watchdog.unlock_message_for("ja") == "仕切りが上がった。",
			"the original watchdog notice follows the active locale")
	check(janus.unlock_message_for("en").contains("The gate opened.") and janus.unlock_message_for("ja").contains("門が開いた"),
			"Janus's completed repair pin uses the gate notice in both locales")
	check(BossPattern.phase_message_for(watchdog.phases[1], "en").contains("shoulder missiles")
			and BossPattern.phase_message_for(watchdog.phases[2], "ja").contains("鎖が切れた"),
			"the two watchdog transitions explain their new attacks in the active language")
	check(BossPattern.phase_message_for(janus.phases[1], "en").contains("rewinds")
			and BossPattern.phase_message_for(janus.phases[1], "ja").contains("巻き戻"),
			"the gatekeeper's second stage names its new rewind scan in the active language")
	var yong := BossPattern.load_for(&"yong")
	check(BossPattern.phase_message_for(yong.phase_list("subdue")[0], "en").contains("orange latch")
			and BossPattern.phase_message_for(yong.phase_list("disarmed")[0], "ja").contains("蓄電カートリッジ"),
			"both of Yong's subdue stages describe the actual interaction")
	check(BossPattern.phase_message_for(watchdog.phases[0], "en").is_empty()
			and BossPattern.phase_message_for(watchdog.phases[1], "zh") == watchdog.phases[1]["enter_toast"],
			"quiet phases stay quiet and Traditional Chinese keeps the authored warning")
	var damaged := BossPattern.parse({"bar_name": "原名", "bar_name_ja": 3, "bar_name_en": "Fallback"}, "boss-language-fixture", true)
	check(damaged.bar_name_for("ja", "") == "Fallback" and damaged.errors[0].contains("bar_name_ja"),
			"invalid optional translations report their field and keep a readable fallback")


func _test_watchdog_pattern_data() -> void:
	var pattern := BossPattern.load_for(&"watchdog")
	check(pattern.errors.is_empty(), "the watchdog pattern loads cleanly: %s" % [pattern.errors])
	check(pattern.phases.size() >= 3, "the watchdog has three phases")
	var kinds := {}
	for id: StringName in pattern.moves:
		kinds[pattern.moves[id]["kind"]] = true
	check(kinds.size() >= 4, "the watchdog mixes at least four kinds of attack: %s" % [kinds.keys()])
	for i in pattern.phases.size():
		var phase_kinds := {}
		for id: StringName in pattern.phases[i]["moves"]:
			phase_kinds[pattern.moves[id]["kind"]] = true
		check(phase_kinds.size() >= 3, "phase %d offers three different kinds of attack" % [i + 1])
	check(pattern.leash_length > 0.0 and pattern.gate_channel == &"watchdog_gate", "the watchdog is chained and opens its gate")
	# 動作是看門狗自己的：引用的每個姿勢都是四足零件外觀（art/creatures/watchdog.json）裡的狀態。
	var states: Dictionary = RigLibrary.load_json(PartCreature.PATH % "watchdog").get("states", {})
	var poses: Array = pattern.state_poses.values()
	for id: StringName in pattern.moves:
		for key in ["pose_windup", "pose_act"]:
			if pattern.moves[id][key] != &"":
				poses.append(pattern.moves[id][key])
	for pose: StringName in poses:
		check(states.has(String(pose)), "watchdog pose %s is one of its own creature states" % pose)
	# 損毀的資料：記錄位置並退回安全預設，不崩潰。
	var broken := BossPattern.parse({"moves": {"x": {"kind": "teleport"}}, "phases": [{"moves": ["missing"]}], "parts": {"a": {"open": "sometimes"}}}, "test://broken", true)
	check(broken.errors.size() >= 3 and broken.errors[0].contains("test://broken"), "broken boss data reports where it failed: %s" % [broken.errors])
	check(broken.moves.has(BossPattern.FALLBACK_MOVE) and not (broken.phases[0]["moves"] as Array).is_empty(), "broken boss data falls back to a safe burst")
	# 子類別實作的招式種類要在資料宣告；和內建種類同名的宣告會被拒絕。
	var custom := BossPattern.parse({"custom_kinds": ["bash", "burst"], "bar_name": "裝置", "moves": {"a": {"kind": "bash"}, "b": {"kind": "sweep"}}}, "test://custom", true)
	check(custom.moves.has(&"a") and not custom.moves.has(&"b"), "a declared custom kind is accepted, an undeclared one is skipped")
	check(custom.custom_kinds.size() == 1 and custom.custom_kinds[0] == &"bash" and custom.bar_name == "裝置", "custom kinds cannot shadow built-ins; the bar name is read: %s" % [custom.errors])


## 頭目框架的擴充（NE-265 起）：新招式種類、階段組、增援、標記、標籤與血量下限；錯的資料記錄位置並退回安全預設，看門狗的資料不受影響。
func _test_framework_extensions() -> void:
	var dog := BossPattern.load_for(&"watchdog")
	check(dog.phase_sets.size() == 1 and dog.mark_config.is_empty() and (dog.phases[0]["summon"] as Dictionary).is_empty(),
			"the watchdog has no phase sets, mark or summons (the new fields are additive)")
	var data := {"moves": {"s": {"kind": "slam"}, "f": {"kind": "fan"}, "r": {"kind": "rush"}},
			"phases": [{"until": 0.5, "moves": ["s", "f"], "event": "pause", "damage_bonus": 1, "recover_scale": 1.5,
				"summon": {"every": 4, "max_alive": 2, "total": 3, "spawn_tiles": [5, 9]}}, {"moves": ["r"]}],
			"phase_sets": {"later": [{"moves": ["s"], "speed": 0.8}]},
			"habits": {"marked": ["s"], "pad": ["r"], "marked_stacks": 4},
			"mark": {"max": 5, "pads": [{"tile": 3}]},
			"parts": {"lock": {"open": "tag:subdue", "closed": "hidden"}}}
	var pattern := BossPattern.parse(data, "test://extended", true)
	check(pattern.errors.is_empty(), "the extended boss format reads without errors: %s" % [pattern.errors])
	check(str(pattern.phases[0]["event"]) == "pause" and int(pattern.phases[0]["damage_bonus"]) == 1 and int((pattern.phases[0]["summon"] as Dictionary)["total"]) == 3,
			"phase events, damage bonus and summons are read")
	check(pattern.phase_list("later")[0]["speed"] == 0.8 and pattern.phase_for(0.9, "later") == 0, "a named phase set is read and used")
	check(pattern.part_open(&"lock", 0, false, &"", PackedStringArray(["subdue"])) and not pattern.part_open(&"lock", 0, false, &""),
			"tag:<name> opens a part only while the boss holds that tag")
	check(pattern.marked_stacks == 4 and (pattern.habits["pad"] as Array).has(&"r"), "the marked and pad habit bands are read")
	var broken := BossPattern.parse({"moves": {"s": {"kind": "slam"}}, "phases": [{"moves": ["s"], "summon": {"every": 3}}],
			"phase_sets": {"default": []}, "mark": 5, "parts": {"p": {"open": "tag:"}}}, "test://broken", true)
	check((broken.phases[0]["summon"] as Dictionary).is_empty() and broken.mark_config.is_empty() and broken.errors.size() >= 3,
			"broken summon, phase set, mark and tag data fall back safely and are reported: %s" % [broken.errors])
	check(broken.phase_list("missing") == broken.phases, "an unknown phase set falls back to the default phases")
	var health := HealthComponent.new()
	health.setup(20, 0.0)
	health.floor_health = 5
	check(health.take_damage(DamageInfo.create(30, Combat.Team.PLAYER, &"test")) and health.current == 5 and not health.is_dead,
			"a health floor stops damage at the threshold without dying (the hit still registers)")
	health.floor_health = 0
	health.take_damage(DamageInfo.create(30, Combat.Team.PLAYER, &"test"))
	check(health.is_dead, "without a floor the same hit is lethal")
	health.free()


func _spawn_dog() -> PatternBoss:
	var dog := spawn(WATCHDOG_PATH, DOG_TILE) as PatternBoss
	await physics_frames(2)
	dog.call(&"_wake")
	return dog


## 攻擊習慣：太近就吠、地盤裡撲咬、地盤外開槍（第二階段改叫飛彈）；每種難度的預兆都至少 0.5 秒。
func _test_watchdog_habits() -> void:
	await open_level(DOG_TILE - 20.0)
	var dog := await _spawn_dog()
	dog.set_physics_process(false)
	var cases := [[DOG_TILE + 2.0, 0, &"bark"], [DOG_TILE + 7.0, 0, &"lunge"], [DOG_TILE + 18.0, 0, &"burst"], [DOG_TILE + 18.0, 1, &"missiles"]]
	for entry: Array in cases:
		dog.call(&"_apply_phase", int(entry[1]), false)
		place_player(float(entry[0]))
		await physics_frames(1)
		dog.set("_last_move", &"")
		dog.set("_yanked_recently", false)
		var choice := dog.choose_move()
		check(choice == entry[2], "player at tile %.0f in phase %d -> the watchdog uses %s (got %s)" % [entry[0], int(entry[1]) + 1, entry[2], choice])
	for index in GameState.difficulties.size():
		GameState.difficulty = GameState.difficulties[index]
		for phase in dog.pattern.phases.size():
			dog.call(&"_apply_phase", phase, false)
			for id: StringName in dog.pattern.moves:
				check(dog.telegraph_seconds(id) >= 0.5, "%s telegraph on %s phase %d is readable (%.2f s)" % [id, GameState.difficulty.id, phase + 1, dog.telegraph_seconds(id)])
	GameState.difficulty = GameState.difficulties[1]
	await end_level(level)


## 玩家站在黃黑線邊等牠撲咬、背後就是貨櫃：牠要從鍊子盡頭退回來留助跑距離，而且不把那面牆當成擋路（NE-241）。
func _test_watchdog_keeps_run_up() -> void:
	await open_level(DOG_TILE - 20.0)
	var dog := await _spawn_dog()
	await wait_state(dog, &"idle", 120)
	level.player.set_physics_process(false)
	level.player.health.setup(9999, 0.0)
	var line := dog.anchor().x - dog.pattern.leash_length
	place_player((line + 6.0) / 16.0)
	var wall := StaticBody2D.new()
	wall.collision_layer = Layers.WORLD
	var box := CollisionShape2D.new()
	box.shape = RectangleShape2D.new()
	(box.shape as RectangleShape2D).size = Vector2(32.0, 96.0)
	wall.add_child(box)
	wall.position = Vector2(line - 32.0, dog.global_position.y - 48.0)
	level.add_child(wall)
	dog.global_position.x = dog._leash_limit(-1)
	await physics_frames(2)
	check(not dog._move_usable(&"lunge"), "at the chain's end there is no room left to lunge")
	for i in 420:
		dog.fsm.time_in_state = 0.0  # 只看待機時站哪裡，不讓牠出招
		await physics_frames(1)
	check(dog._leash_room(-1) > 24.0 and dog._move_usable(&"lunge"),
			"while it waits the watchdog backs off the chain's end and can lunge again (room %.0f)" % dog._leash_room(-1))
	await end_level(level)


## 鍊子：玩家站在鍊子盡頭外，撲咬停在盡頭、被扯回並硬直；背部電源只在硬直時打開，打中算 2.5 倍弱點；之後先換招。
func _test_watchdog_leash_yank() -> void:
	await open_level(DOG_TILE - 20.0)
	var dog := await _spawn_dog()
	await wait_state(dog, &"idle", 120)
	# 玩家站在黃黑線內側一點：撲咬的終點（玩家再往前一點）越過鍊子盡頭。
	var reach := dog.anchor().x + dog.pattern.leash_length
	dog.global_position.x = reach - 110.0
	place_player((reach - 8.0) / 16.0)
	level.player.set_physics_process(false)
	var hurt: Array = []
	var on_hurt := func(info: DamageInfo) -> void: hurt.append(info.source_id)
	level.player.health.damaged.connect(on_hurt)
	var back: Hurtbox = null
	for part in dog.hurtbox.parts:
		if part.part_id == &"back_power":
			back = part
	check(back != null and not back.enabled, "the back power source is closed while the watchdog stands")
	dog.set("_move_id", &"lunge")
	dog.fsm.transition(&"windup")
	var yanked := await wait_state(dog, &"yanked", 150)
	check(yanked, "a lunge that hits the end of the chain yanks the watchdog back")
	check(dog.global_position.x <= reach + 4.0, "the lunge stops at the chain's end (%.0f <= %.0f)" % [dog.global_position.x, reach])
	check(hurt.is_empty() or not hurt.has(&"watchdog_contact") or level.player.global_position.x <= reach + 8.0, "the lunge never passes the chain's end: %s" % [hurt])
	await physics_frames(2)
	check(back.enabled, "the back power source opens while it is yanked")
	var aim := back.center()
	var hits: Array = []
	var record := func(info: DamageInfo) -> void: hits.append([info.part, info.amount, info.weak_hit])
	dog.health.damaged.connect(record)
	# 玩家站在牠前方的地上：子彈從低處斜向上、從頭底下穿過，射向發橙光的背部電源（槍臂硬直時垂下，不擋）。
	var front := float(dog.facing)
	# 被扯回時牠還在往後滑：子彈飛行的這幾格先停住牠，量的是命中位置，不是追不追得上。
	var origin := aim + Vector2(front * 70.0, 24.0)
	dog.set_physics_process(false)
	var deflected: Array = []
	var on_deflect := func(info: DamageInfo) -> void: deflected.append(info.part)
	for box: Hurtbox in [dog.hurtbox] + dog.hurtbox.parts:
		box.hit_blocked.connect(on_deflect)
	ProjectilePool.spawn(load(PISTOL_SHOT) as ProjectileSpec, origin, (aim - origin).normalized(), Combat.Team.PLAYER)
	# 等子彈真的打到（頓幀期間遊戲時間變慢，負載高時頓幀會吃掉好幾個物理影格）。
	for i in 90:
		if not hits.is_empty() or not deflected.is_empty():
			break
		await physics_frames(1)
	await physics_frames(4)
	for box: Hurtbox in [dog.hurtbox] + dog.hurtbox.parts:
		box.hit_blocked.disconnect(on_deflect)
	dog.set_physics_process(true)
	dog.health.damaged.disconnect(record)
	var base := roundi((load(PISTOL_SHOT) as ProjectileSpec).damage)
	check(hits.size() == 1 and hits[0][0] == &"back_power" and hits[0][2] and hits[0][1] == roundi(base * 2.0), "the exposed back takes a 2x weak hit: %s (deflected by %s, back %s open %s)" % [hits, deflected, aim, back.enabled])
	var recovered := await wait_state(dog, &"idle", 150)
	await physics_frames(2)
	check(recovered and not back.enabled, "the back closes again once it recovers")
	var gap_before := absf(dog.global_position.x - dog.anchor().x)
	await physics_frames(30)
	check(dog.fsm.is_in(&"idle") and absf(dog.global_position.x - dog.anchor().x) < gap_before - 4.0, "after a yank it backs off toward its kennel before attacking again")
	check(dog.fsm.time_in_state > 0.4, "backing off counts toward the wait, so it does not stand around for three seconds (%.2f s)" % dog.fsm.time_in_state)
	place_player((reach - 8.0) / 16.0)
	dog.set("_last_move", &"")
	var after := dog.choose_move()
	check(dog.pattern.habits["after_yank"].has(after), "after being yanked it switches to another attack first (%s)" % after)
	level.player.health.damaged.disconnect(on_hurt)
	level.player.set_physics_process(true)
	await end_level(level)


## 階段：60% 槍臂壞（不再點射、槍臂判定消失）、30% 鍊斷（不再受鍊子限制，連撲撲完會失衡）。
## 死後回來（持久世界還原損血）時直接套用到對應階段，不重播演出。
func _test_watchdog_phases() -> void:
	await open_level(DOG_TILE - 20.0)
	var dog := await _spawn_dog()
	await wait_state(dog, &"idle", 120)
	var gun: Hurtbox = null
	for part in dog.hurtbox.parts:
		if part.part_id == &"gun_arm":
			gun = part
	check(gun != null and gun.enabled and dog.is_leashed(), "phase one: gun arm is a target and the chain holds")
	var bar := level.hud.boss_bar
	check(bar.phase_marks.size() == 2 and is_equal_approx(bar.phase_marks[0], 0.6) and is_equal_approx(bar.phase_marks[1], 0.3), "the real watchdog HUD shows the combat data’s 60 and 30 percent thresholds")
	dog.hurtbox.receive(hit(int(dog.health.max_health * 0.45), true))
	await physics_frames(2)
	check(dog.phase == 1 and dog.fsm.is_in(&"phase_shift"), "losing 45%% health breaks the gun arm with a pause (phase %d, %s)" % [dog.phase + 1, dog.fsm.current])
	check(bar._crossed.has(0) and not bar._crossed.has(1), "only the first HUD threshold has crossed at 55 percent")
	check(not gun.enabled and not (dog.current_phase()["moves"] as Array).has(&"burst"), "the broken gun arm stops the burst")
	await physics_frames(2)
	var turret := dog.creature.joint_of("turret") if dog.creature != null else null
	check(turret != null and not turret.visible, "the broken turret is gone from its back, not just switched off")
	check(dog.current_phase()["armored"] and dog.is_leashed(), "phase two keeps the armour and the chain")
	await wait_state(dog, &"idle", 240)  # 門檻卡血（NE-484）：轉換演完才繼續扣
	dog.hurtbox.receive(hit(int(dog.health.max_health * 0.3), true))
	await physics_frames(2)
	check(dog.phase == 2 and not dog.is_leashed() and dog.current_phase()["armored"], "below 30% the chain snaps; the armour still deflects body shots")
	check(bar._crossed.has(1) and is_equal_approx(bar.ratio(), float(dog.health.current) / dog.health.max_health), "the second tick and HUD health update with the snapped chain")
	await wait_state(dog, &"idle", 120)
	# 第三階段：連撲撲完會失衡，背部電源打開。
	place_player(dog.global_position.x / 16.0 + 6.0)
	dog.set("_move_id", &"lunge_twice")
	dog.fsm.transition(&"windup")
	var staggered := await wait_state(dog, &"yanked", 180)
	await physics_frames(1)
	check(staggered and dog.is_part_open(&"back_power"), "the unchained double lunge over-extends and opens the back")
	dog.queue_free()
	place_player(DOG_TILE - 30.0)
	await physics_frames(2)
	var revived := spawn(WATCHDOG_PATH, DOG_TILE) as PatternBoss
	await physics_frames(2)
	revived.restore_lost_health(int(revived.health.max_health * 0.75))
	await physics_frames(1)
	check(revived.phase == 2 and revived.fsm.is_in(&"dormant") and not revived.is_leashed(), "coming back after a death keeps the snapped chain without replaying the shift (phase %d, %s)" % [revived.phase + 1, revived.fsm.current])
	await end_level(level)


## 標記轟炸：落點在預兆開始時決定、不追蹤；離開紅圈就不會受傷，留在圈裡會被炸到。
func _test_watchdog_missiles_dodgeable() -> void:
	for stay: bool in [false, true]:
		await open_level(DOG_TILE - 20.0)
		var dog := await _spawn_dog()
		await wait_state(dog, &"idle", 120)
		dog.call(&"_apply_phase", 1, false)
		place_player(DOG_TILE + 16.0)
		level.player.set_physics_process(false)
		var hurt: Array = []
		var on_hurt := func(info: DamageInfo) -> void: hurt.append(info.source_id)
		level.player.health.damaged.connect(on_hurt)
		dog.set("_move_id", &"missiles")
		dog.fsm.transition(&"windup")
		await physics_frames(3)
		if not stay:
			place_player(DOG_TILE + 24.0)
		await wait_state(dog, &"recover", 120)
		await physics_frames(6)
		level.player.health.damaged.disconnect(on_hurt)
		if stay:
			check(hurt.has(&"watchdog_missile"), "staying in the red circle gets hit: %s" % [hurt])
		else:
			check(hurt.is_empty(), "leaving the red circles avoids every missile: %s" % [hurt])
		level.player.set_physics_process(true)
		await end_level(level)


## 近戰（頭目反制）：平常身體裝甲擋下近戰；被扯回背部打開時，繞到牠背後近戰，打得到背部電源（弱點、兩倍）。
## 牠是四足機械犬，背部電源在後半身的背上：近戰要繞到背後；子彈從正面低處斜射、從頭底下穿過也打得到。
## 用手把右搖桿瞄準（無頭環境讀不到滑鼠）。
func _test_watchdog_melee_windows() -> void:
	await open_level(DOG_TILE - 20.0)
	var dog := await _spawn_dog()
	await wait_state(dog, &"idle", 120)
	dog.set_physics_process(false)
	var player := level.player
	AimInput.set_virtual_gamepad(player, true)
	var hits: Array = []
	var blocked: Array = []
	var record := func(info: DamageInfo) -> void: hits.append([info.part, info.amount, info.weak_hit])
	var on_block := func(_info: DamageInfo) -> void: blocked.append(true)
	dog.health.damaged.connect(record)
	# 判定框貼合外觀之後（NE-484）頭也在範圍裡：打到裝甲的頭或身體都算被擋下。
	for box: Hurtbox in [dog.hurtbox] + dog.hurtbox.parts:
		box.hit_blocked.connect(on_block)
	var melee_damage := int(MeleeData.default_set().attack(str(MeleeData.default_set().combo()[0]))["damage"])
	for side: float in [-1.0, 1.0]:
		var toward := &"aim_right" if side < 0.0 else &"aim_left"
		Input.action_press(toward)
		hits.clear()
		blocked.clear()
		# 在牠面前要站在頭的接觸範圍外（NE-484 判定框貼合外觀：頭前方 24 像素已經會被撞到），背後照舊 24 像素。
		player.global_position = dog.global_position + Vector2(side * (50.0 if int(side) == dog.facing else 24.0), 0.0)
		player.velocity = Vector2.ZERO
		await physics_frames(25)
		player._try_melee()
		await physics_frames(30)
		check(hits.is_empty() and not blocked.is_empty(), "melee on the armoured watchdog is blocked, not damage (side %d): %s" % [int(side), hits])
		dog.call(&"_yanked_enter")
		# 繞到背後（牠面向的另一側）。
		var behind := -float(dog.facing)
		Input.action_release(toward)
		toward = &"aim_left" if behind > 0.0 else &"aim_right"
		Input.action_press(toward)
		player.global_position = dog.global_position + Vector2(behind * 24.0, 0.0)
		player.velocity = Vector2.ZERO
		await physics_frames(25)
		hits.clear()
		player._try_melee()
		await physics_frames(30)
		check(hits.size() == 1 and hits[0][0] == &"back_power" and hits[0][2] and hits[0][1] == maxi(1, roundi(melee_damage * 2.0)),
				"with the back open, a melee from behind strikes the back power as a weak hit (round %d): %s" % [int(side), hits])
		dog.call(&"_yanked_exit")
		dog.health.setup(dog.data.max_health, 0.0)
		Input.action_release(toward)
		await physics_frames(40)
	AimInput.set_virtual_gamepad(player, false)
	dog.health.damaged.disconnect(record)
	for box: Hurtbox in [dog.hurtbox] + dog.hurtbox.parts:
		box.hit_blocked.disconnect(on_block)
	await end_level(level)


# ---------------------------------------------------------------------------
# NE-483：每階段換節奏、轉換不被略過、衝撞撞牆會暈、環境機關讓牠倒地、腳掌貼地
# ---------------------------------------------------------------------------

const CRATE_PATH := "res://data/props/suspended_crate.tres"
const ARENA_TILE := 44.0


## 每階段的節奏不同：第二階段出招之間喘得比較久、會「飛彈接撲咬」；第三階段逼得緊；轉換的停頓比一般長、階段各自的姿勢。
func _test_watchdog_rhythm() -> void:
	await open_level(ARENA_TILE - 20.0)
	var dog := spawn(WATCHDOG_PATH, ARENA_TILE) as PatternBoss
	await physics_frames(2)
	var waits: Array[float] = []
	for index in dog.pattern.phases.size():
		dog.call(&"_apply_phase", index, false)
		waits.append(dog.idle_cooldown())
	check(waits[1] > waits[0] * 1.1 and waits[2] < waits[0] * 0.75, "each phase changes the gap between attacks: %s" % [waits])
	var siege: Dictionary = dog.pattern.moves.get(&"siege", {})
	check(dog.pattern.phases[1]["moves"].has(&"siege") and str(siege.get("params", {}).get("next", "")) == "lunge", "phase two chains missiles into a lunge")
	check(dog.pattern.phases[2]["moves"].has(&"rampage") and bool(dog.pattern.moves[&"rampage"]["params"].get("until_wall", false)), "phase three charges until it hits something")
	for index in [1, 2]:
		var config: Dictionary = dog.pattern.phases[index]
		check(float(config["shift_time"]) >= 1.5 and config["shift_pose"] != &"", "phase %d has a readable pause (%.1f s) and its own pose" % [index + 1, config["shift_time"]])
	await end_level(level)


## 跳壓在空中跨過門檻：不在半空中定住、也不略過，落地那一格演出轉換，停滿這一階段的秒數。
func _test_watchdog_airborne_shift() -> void:
	await open_level(ARENA_TILE - 8.0)
	var dog := await _spawn_at(ARENA_TILE)
	await wait_state(dog, &"idle", 120)
	dog.set("_move_id", &"pounce")
	dog.fsm.transition(&"windup")
	await wait_state(dog, &"act", 120)
	for i in 20:
		if not dog.is_on_floor():
			break
		await physics_frames(1)
	check(not dog.is_on_floor(), "the pounce is airborne")
	dog.hurtbox.receive(hit(int(dog.health.max_health * 0.45), true))
	await physics_frames(1)
	check(dog.phase == 1 and dog.has_pending_shift() and not dog.fsm.is_in(&"phase_shift"), "crossing the threshold mid-air waits for the landing (%s)" % dog.fsm.current)
	var shifted := await wait_state(dog, &"phase_shift", 180)
	check(shifted and dog.is_on_floor() and not dog.has_pending_shift(), "the shift plays as soon as it lands")
	var frames := 0
	while dog.fsm.is_in(&"phase_shift") and frames < 240:
		frames += 1
		await physics_frames(1)
	check(absf(frames / 60.0 - dog.shift_seconds()) < 0.1, "the landed shift lasts its full pause (%.2f s of %.2f)" % [frames / 60.0, dog.shift_seconds()])
	await end_level(level)


## 鍊子斷的轉換：先拉直，CHAIN_SNAP_AT 秒時才繃斷；之後地盤消失。
func _test_watchdog_chain_snap() -> void:
	await open_level(ARENA_TILE - 8.0)
	var dog := await _spawn_at(ARENA_TILE)
	await wait_state(dog, &"idle", 120)
	dog.call(&"_apply_phase", 1, false)
	dog.health.current = int(dog.health.max_health * 0.4)
	dog.hurtbox.receive(hit(int(dog.health.max_health * 0.15), true))
	await physics_frames(2)
	check(dog.phase == 2 and dog.fsm.is_in(&"phase_shift") and not bool(dog.get("_chain_snapped")), "the chain strains before it breaks")
	await physics_frames(int(PatternBoss.CHAIN_SNAP_AT * 60.0) + 4)
	check(bool(dog.get("_chain_snapped")) and not dog.is_leashed(), "the chain snaps partway through the pause")
	await end_level(level)


## 第三階段的衝撞：一路衝到撞上牆，撞上就暈（背部電源打開），比一般撲咬硬直久。
func _test_watchdog_rampage_crash() -> void:
	await open_level(36.0)
	var dog := await _spawn_at(ARENA_TILE)
	dog.health.current = int(dog.health.max_health * 0.25)
	dog.call(&"_apply_phase", 2, false)
	await wait_state(dog, &"idle", 120)
	dog.set("_move_id", &"rampage")
	dog.fsm.transition(&"windup")
	await physics_frames(1)
	check(bool(dog.get("_lunge_crashes")), "the rampage path ends at the wall and is marked as a crash")
	var stunned := await wait_state(dog, &"yanked", 200)
	await physics_frames(2)
	check(stunned and dog.get("_stagger_pose") == &"crash" and dog.is_part_open(&"back_power"), "crashing into the wall dazes it with the back open")
	var wall_face := 32.0 * 16.0
	var chest := float(dog.pattern.moves[&"rampage"]["params"].get("front", 25.0))
	check(absf(dog.global_position.x - chest - wall_face) <= 4.0, "it ran all the way to the wall, chest against it (x %.0f, wall %.0f)" % [dog.global_position.x, wall_face])
	var frames := 0
	while dog.fsm.is_in(&"yanked") and frames < 300:
		frames += 1
		await physics_frames(1)
	check(frames / 60.0 > 1.6, "the crash stun is longer than a plain lunge stagger (%.2f s)" % (frames / 60.0))
	await end_level(level)


## 吊掛貨箱：砸到牠就倒地（環境硬直、背部打開）；落地的貨箱擋在中間時牠不再撲過去。
func _test_watchdog_crate() -> void:
	await open_level(ARENA_TILE - 9.0)
	var dog := await _spawn_at(ARENA_TILE)
	await wait_state(dog, &"idle", 120)
	dog.set_physics_process(false)
	var crate := _crate_at(ARENA_TILE)
	await physics_frames(2)
	var before := dog.health.current
	crate.release()
	var landed := false
	for i in 90:
		if not crate.is_hanging() and crate.drop_height() <= 0.0:
			landed = true
			break
		await physics_frames(1)
	dog.set_physics_process(true)
	await physics_frames(4)
	check(landed and dog.health.current < before, "the dropped crate hits the watchdog through its armour (%d -> %d)" % [before, dog.health.current])
	check(dog.fsm.is_in(&"yanked") and dog.get("_stagger_pose") == &"environment" and dog.is_part_open(&"back_power"), "the crate knocks it down with the back open (%s)" % dog.fsm.current)
	var frames := 0
	while dog.fsm.is_in(&"yanked") and frames < 300:
		frames += 1
		await physics_frames(1)
	check(absf(frames / 60.0 - dog.pattern.environment_stagger) < 0.15, "the knock-down lasts the environment stagger (%.2f s)" % (frames / 60.0))
	await end_level(level)
	# 落地的貨箱擋在中間：一般撲咬不撲向它（不會一直撞貨箱），改用別的招。
	await open_level(ARENA_TILE - 5.5)  # 在吠叫範圍（72 像素）外
	var guard := await _spawn_at(ARENA_TILE)
	guard.set_physics_process(false)
	guard.set("_last_move", &"")
	check(guard.choose_move() == &"lunge", "with a clear path the watchdog lunges")
	var cover := _crate_at(ARENA_TILE - 2.5)
	cover.restore_state(true)
	await physics_frames(3)
	var picks: Array[StringName] = []
	for i in 12:
		guard.set("_last_move", &"")
		picks.append(guard.choose_move())
	check(not picks.has(&"lunge"), "a landed crate in the way stops the plain lunge: %s" % [picks])
	await end_level(level)


## 每個站著的姿勢四個腳掌都貼地（±1.5 像素，地面是腳底那條線）；跳起的 leap 不算。
func _test_watchdog_paws_grounded() -> void:
	const PoseReport := preload("res://tools/creature_pose_report.gd")
	var definition := RigLibrary.load_json(PartCreature.PATH % "watchdog")
	for state: String in (definition.get("states", {}) as Dictionary):
		if state == "leap":
			continue
		var result: Dictionary = PoseReport.measure((Engine.get_main_loop() as SceneTree).root, "watchdog", StringName(state))
		check(not result.is_empty(), "watchdog pose %s builds" % state)
		if result.is_empty():
			continue
		var worst := 0.0
		for name: String in result["paws"]:
			var range: Vector2 = result["paws"][name]
			worst = maxf(worst, maxf(absf(range.x), absf(range.y)))
		check(worst <= 1.5, "watchdog pose %s keeps every paw on the floor (worst %.1f px)" % [state, worst])


func _spawn_at(tile: float) -> PatternBoss:
	var dog := spawn(WATCHDOG_PATH, tile) as PatternBoss
	await physics_frames(2)
	dog.call(&"_wake")
	return dog


func _crate_at(tile: float) -> SuspendedLoad:
	var crate := SuspendedLoad.new()
	crate.configure(load(CRATE_PATH) as SuspendedLoadData, Vector2i(int(tile), 19), 16, 160.0)
	crate.position = Vector2(tile * 16.0, FLOOR_Y)
	level._entities.add_child(crate)
	return crate


# ---------------------------------------------------------------------------
# NE-484：門檻卡血、判定框貼合外觀、白色裝甲的光上限
# ---------------------------------------------------------------------------

## 一擊大於到門檻的距離：停在門檻、演完轉換才繼續扣；轉換中打不動；不會一次跨兩階段。
func _test_watchdog_phase_gate() -> void:
	await open_level(ARENA_TILE - 8.0)
	var dog := await _spawn_at(ARENA_TILE)
	await wait_state(dog, &"idle", 120)
	var gate := int(dog.health.max_health * 0.6)
	dog.hurtbox.receive(hit(int(dog.health.max_health * 0.9), true))
	await physics_frames(1)
	check(dog.health.current == gate and dog.phase == 1 and dog.fsm.is_in(&"phase_shift"), "a 90%% hit stops at the 60%% gate and plays the first shift (hp %d, phase %d, %s)" % [dog.health.current, dog.phase + 1, dog.fsm.current])
	dog.hurtbox.receive(hit(10, true))
	await physics_frames(1)
	check(dog.health.current == gate, "damage during the shift is held back (hp %d)" % dog.health.current)
	await wait_state(dog, &"idle", 240)
	dog.hurtbox.receive(hit(int(dog.health.max_health * 0.9), true))
	await physics_frames(1)
	check(dog.health.current == int(dog.health.max_health * 0.3) and dog.phase == 2 and dog.fsm.is_in(&"phase_shift"), "the next big hit stops at the 30%% gate and plays the second shift (hp %d)" % dog.health.current)
	await wait_state(dog, &"idle", 240)
	dog.hurtbox.receive(lethal())
	await physics_frames(1)
	check(dog.is_dying(), "the last phase can be finished")
	await end_level(level)


## 判定框：沒寫 hit_size／hit_offset 的敵人和以前一樣；看門狗的判定框跟著面向翻、前後都在外觀 8 像素內。
func _test_hit_box_offset() -> void:
	await open_level(10.0)
	var gunner := spawn(GUNNER_PATH, 30.0)
	await physics_frames(2)
	var size := gunner.data.body_size
	check(gunner.hit_box_size() == size and gunner.hurtbox.shape_offset() == Vector2(0, -size.y * 0.5), "an enemy without hit data keeps its old hurt box")
	var dog := spawn(WATCHDOG_PATH, 50.0) as PatternBoss
	await physics_frames(2)
	var ahead := dog.hurtbox.shape_offset().x * dog.facing  # 換成「面向前方為正」
	var front := ahead + dog.hit_box_size().x * 0.5
	var back := ahead - dog.hit_box_size().x * 0.5
	check(absf(59.1 - front) <= 8.0 and absf(-32.2 - back) <= 8.0, "the watchdog hurt box hugs its art (front %.1f vs snout 59.1, back %.1f vs rear paw -32.2)" % [front, back])
	dog.facing = -dog.facing
	await physics_frames(2)
	check(is_equal_approx(dog.hurtbox.shape_offset().x, dog.data.hit_offset.x * dog.facing), "the offset hurt box flips with facing")
	await end_level(level)


## 米白裝甲的看門狗：單盞光上限乘資料的 light_cap_scale（和主角一樣低），其他生物不變。
func _test_white_armor_light_cap() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var dog := PartCreature.new()
	root.add_child(dog)
	dog.setup("watchdog")
	dog.set_lighting(1.2, 0.8)
	var other := PartCreature.new()
	root.add_child(other)
	other.setup("drone")
	other.set_lighting(1.2, 0.8)
	check(is_equal_approx(float(dog.get("_lighting_cap")), 0.8 * 0.625) and is_equal_approx(float(other.get("_lighting_cap")), 0.8),
			"the white-armoured watchdog uses the lower per-light cap, other creatures keep theirs (%.3f, %.3f)" % [dog.get("_lighting_cap"), other.get("_lighting_cap")])
	dog.free()
	other.free()


## 頭目提示由角色開口（NE-485）：階段指定故事場景時播那段場景、不跳提示條；場景不存在時退回提示條。
func _test_spoken_boss_hint() -> void:
	await open_level(ARENA_TILE - 8.0)
	var dog := await _spawn_at(ARENA_TILE)
	await wait_state(dog, &"idle", 120)
	const SCENE := "test_watchdog_spoken_hint"
	Story._scenes[SCENE] = {"mode": "bubbles", "bark": true, "lines": [{"speaker": "lamp", "text": "鍊子要斷了。"}]}
	var phase: Dictionary = dog.pattern.phases[1]
	var original: StringName = phase.get("enter_scene", &"")
	var toasts: Array[String] = []
	var started: Array[StringName] = []
	var on_toast := func(text: String) -> void: toasts.append(text)
	var on_scene := func(id: StringName, _mode: StringName) -> void: started.append(id)
	EventBus.toast_requested.connect(on_toast)
	Story.scene_started.connect(on_scene)
	phase["enter_scene"] = StringName(SCENE)
	dog.hurtbox.receive(hit(int(dog.health.max_health * 0.45), true))
	await physics_frames(2)
	check(started.has(StringName(SCENE)) and not toasts.has(BossPattern.phase_message_for(phase, Story.language)), "a phase hint with a scene is spoken instead of toasted (%s, %s)" % [started, toasts])
	await wait_state(dog, &"idle", 240)
	phase = dog.pattern.phases[2]
	var original_last: StringName = phase.get("enter_scene", &"")
	phase["enter_scene"] = &"missing_watchdog_scene"
	toasts.clear()
	dog.hurtbox.receive(hit(int(dog.health.max_health * 0.45), true))
	await physics_frames(2)
	check(toasts.has(BossPattern.phase_message_for(phase, Story.language)), "a missing hint scene falls back to the toast (%s)" % [toasts])
	phase["enter_scene"] = original_last
	dog.pattern.phases[1]["enter_scene"] = original
	EventBus.toast_requested.disconnect(on_toast)
	Story.scene_started.disconnect(on_scene)
	Story._scenes.erase(SCENE)
	Story._seen.erase(StringName(SCENE))
	await end_level(level)


# ---------------------------------------------------------------------------
# NE-532：看門狗的四足動作（步態、踩地不滑、無單格跳動、緩入緩出、彈簧衰減、效能）
# ---------------------------------------------------------------------------

const MOTION_STEP := 1.0 / 60.0


func _motion_dog() -> PartCreature:
	var dog := PartCreature.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(dog)
	check(dog.setup("watchdog") and dog.motion() != null, "the watchdog builds its quadruped motion layer")
	return dog


## 腳掌底（世界座標）：用腳掌關節加上站姿時腳掌底到關節的距離近似。
func _paw_points(dog: PartCreature) -> Dictionary:
	var points := {}
	for name: String in ["front_paw", "far_front_paw", "rear_paw", "far_rear_paw"]:
		var joint := dog.joint_of(name)
		points[name] = joint.get_global_transform() * Vector2(0, 6.6)  # 生物掛在根視窗下，全域座標就是世界
	return points


func _test_watchdog_motion() -> void:
	# 1. 走、小跑、奔跑：踩地的腳在世界座標不滑（支撐期每格 ≤ 1 像素）；走路是側對步序（四腳落地相差約四分之一圈）。
	for case: Array in [["walk", 30.0], ["trot", 160.0], ["gallop", 330.0]]:
		var dog := _motion_dog()
		var speed: float = case[1]
		var prev := {}
		var worst := 0.0
		var touchdowns := {}
		var airborne := {}
		for frame in 360:
			dog.position.x += speed * MOTION_STEP
			dog.animate(MOTION_STEP, &"run" if speed > 200.0 else &"idle", Vector2(speed, 0), 1)
			var points := _paw_points(dog)
			for name: String in points:
				var p: Vector2 = points[name]
				# 踩地期以動作層的步態相位為準（腳底剛離地的前幾格高度還在地面附近，不能用高度判斷）。
				var grounded := dog.motion().is_planted(name)
				if frame > 120 and prev.has(name) and grounded and not airborne.get(name, true):
					worst = maxf(worst, absf(p.x - (prev[name] as Vector2).x))
					check(absf(p.y) <= 1.5, "%s: a planted paw stays on the ground (%s %.2f)" % [case[0], name, p.y]) if absf(p.y) > 1.5 else null
				if frame > 120 and grounded and airborne.get(name, false):
					touchdowns[name] = touchdowns.get(name, []) + [frame]
				airborne[name] = not grounded
				prev[name] = p
		var planted_frames := 0
		for name: String in prev:
			planted_frames += 1
		check(planted_frames == 4 and worst <= 1.0, "%s: planted paws do not slide (worst %.2f px per frame, %d paws tracked)" % [case[0], worst, planted_frames])
		if case[0] == "walk":
			var order: Array = []
			for name: String in touchdowns:
				if not (touchdowns[name] as Array).is_empty():
					order.append([(touchdowns[name] as Array)[0], name])
			order.sort()
			var names: Array = order.map(func(e: Array) -> String: return e[1])
			var gaps: Array = []
			for i in range(1, order.size()):
				gaps.append(int(order[i][0]) - int(order[i - 1][0]))
			var rotated := names.duplicate()
			while not rotated.is_empty() and rotated[0] != "rear_paw":
				rotated.push_back(rotated.pop_front())
			check(rotated == ["rear_paw", "front_paw", "far_rear_paw", "far_front_paw"] and gaps.size() == 3 and gaps.min() >= 8,
					"walk is a lateral sequence: hind, fore, other hind, other fore, evenly spaced (%s, gaps %s)" % [names, gaps])
		dog.free()
	# 2. 一整串動作（待機→撲咬預兆→奔跑→被扯回→待機→吠叫→收招→撞暈→砸倒→死亡）：每個關節每格的變化不超過門檻（沒有單格跳動）。
	var dog := _motion_dog()
	var chain: Array = [["idle", 1.0, 0.0], ["leap_windup", 0.7, 0.0], ["run", 0.4, 330.0], ["yanked", 1.4, 0.0], ["idle", 0.8, 0.0], ["fan_windup", 0.8, 0.0],
			["bark", 0.5, 0.0], ["crash", 1.8, 0.0], ["knocked", 2.4, 0.0], ["idle", 0.6, 0.0], ["dying", 1.0, 0.0]]
	var last := {}
	var jumps: Array[String] = []
	for step: Array in chain:
		var frames := int(float(step[1]) / MOTION_STEP)
		for i in frames:
			dog.position.x += float(step[2]) * MOTION_STEP
			dog.animate(MOTION_STEP, StringName(step[0]), Vector2(float(step[2]), 0), 1)
			for name in dog.part_names():
				var joint := dog.joint_of(name)
				var now := Vector3(joint.rotation, joint.position.x, joint.position.y)
				if last.has(name):
					var was: Vector3 = last[name]
					# 奔跑時腿本來就轉得快（一圈 0.3 秒），門檻放到 0.6；其餘動作 0.3（抓 IK 膝蓋翻面、姿勢瞬移）。
					var limit := 0.6 if step[0] == "run" else 0.3
					if absf(angle_difference(was.x, now.x)) > limit or Vector2(now.y - was.y, now.z - was.z).length() > 3.0:
						jumps.append("%s@%s+%d" % [name, step[0], i])
				last[name] = now
	check(jumps.is_empty(), "no joint jumps more than 0.3 rad (0.6 while galloping) or 3 px in one frame across the whole action chain: %s" % [jumps.slice(0, 6)])
	dog.free()
	# 3. 關鍵影格是緩入緩出：關鍵點上速度趨近 0（等速線性的話關鍵點前後速度一樣大）。
	var keys := PackedVector2Array([Vector2(0, 0), Vector2(1, 10), Vector2(2, 20)])  # 單調遞增：等速線性在關鍵點上速度不會變慢
	var at_key := absf(PartCreature.sample_keys(keys, 1.0 + 0.01) - PartCreature.sample_keys(keys, 1.0 - 0.01)) / 0.02
	var mid := absf(PartCreature.sample_keys(keys, 0.51) - PartCreature.sample_keys(keys, 0.49)) / 0.02
	check(at_key < mid * 0.1, "key frames ease in and out instead of moving at constant speed (at key %.2f, mid %.2f)" % [at_key, mid])
	# 4. 彈簧（尾、砲塔、頭）：急停之後 2 秒內靜止。
	dog = _motion_dog()
	for i in 90:
		dog.position.x += 330.0 * MOTION_STEP
		dog.animate(MOTION_STEP, &"run", Vector2(330, 0), 1)
	for i in 120:
		dog.animate(MOTION_STEP, &"idle", Vector2.ZERO, 1)
	var settled := 0.0
	for angle in dog.motion().spring_angles():
		settled = maxf(settled, absf(angle))
	check(settled < 0.01, "secondary springs come to rest within two seconds of stopping (%.4f rad left)" % settled)
	dog.free()
	# 5. 效能：一隻看門狗每格動畫耗時（含動作層）與只有零件動畫的對照。
	var timed := _motion_dog()
	var plain := PartCreature.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(plain)
	plain.setup("pump_inspector")
	var cost := {}
	for pair: Array in [["watchdog", timed], ["pump_inspector", plain]]:
		var creature: PartCreature = pair[1]
		var start := Time.get_ticks_usec()
		for i in 600:
			creature.position.x += 30.0 * MOTION_STEP
			creature.animate(MOTION_STEP, &"idle", Vector2(30, 0), 1)
		cost[pair[0]] = float(Time.get_ticks_usec() - start) / 600.0
	print("NE-532 animate cost per frame (us): %s" % [cost])
	check(float(cost["watchdog"]) < 400.0, "the watchdog's per-frame animation stays cheap (%.0f us)" % cost["watchdog"])
	timed.free()
	plain.free()
	_test_watchdog_neck_jaw_tail()


## NE-486：頸、下顎、三節尾巴。
func _test_watchdog_neck_jaw_tail() -> void:
	# 吠叫張嘴（下顎轉開 ≥ 0.3 弧度）；跳壓伸頸再在落地收回。
	var dog := _motion_dog()
	var peaks := {"jaw": 0.0, "neck_out": 0.0}
	for step: Array in [["idle", 0.5], ["bark", 0.3], ["leap", 0.4], ["landing", 0.4]]:
		for i in int(float(step[1]) / MOTION_STEP):
			dog.animate(MOTION_STEP, StringName(step[0]), Vector2.ZERO, 1)
			if step[0] == "bark":
				peaks["jaw"] = maxf(float(peaks["jaw"]), dog.joint_of("jaw").rotation)
			if step[0] == "leap":
				peaks["neck_out"] = maxf(float(peaks["neck_out"]), dog.joint_of("neck").position.x - float(dog._parts[dog._by_name["neck"]]["rest_pos"].x))
	var neck_back := absf(dog.joint_of("neck").position.x - float(dog._parts[dog._by_name["neck"]]["rest_pos"].x))
	check(float(peaks["jaw"]) >= 0.3, "the watchdog opens its jaw when it barks (%.2f rad)" % peaks["jaw"])
	check(float(peaks["neck_out"]) >= 2.0 and neck_back < 0.5, "the neck reaches out in the pounce and pulls back on landing (out %.2f, back %.2f px)" % [peaks["neck_out"], neck_back])
	dog.free()
	# 走路時頭比肩穩：頭的上下起伏小於肩。
	dog = _motion_dog()
	var head_y := Vector2(INF, -INF)
	var shoulder_y := Vector2(INF, -INF)
	for frame in 300:
		dog.position.x += 30.0 * MOTION_STEP
		dog.animate(MOTION_STEP, &"idle", Vector2(30, 0), 1)
		if frame >= 120:
			var h := dog.joint_of("head").global_position.y
			var s := dog.joint_of("front_upper").global_position.y
			head_y = Vector2(minf(head_y.x, h), maxf(head_y.y, h))
			shoulder_y = Vector2(minf(shoulder_y.x, s), maxf(shoulder_y.y, s))
	check(head_y.y - head_y.x < (shoulder_y.y - shoulder_y.x) * 0.7, "the head bobs less than the shoulder while walking (head %.2f, shoulder %.2f px)" % [head_y.y - head_y.x, shoulder_y.y - shoulder_y.x])
	dog.free()
	# 尾板是第三節：急停時從中段彎（網格頂點離開原位）。
	dog = _motion_dog()
	var mesh: Polygon2D = null
	for child in dog.joint_of("tail_tip").get_children():
		if child is Polygon2D:
			mesh = child
	check(mesh != null, "the tail paddle is a bendable mesh (third tail segment)")
	if mesh != null:
		var rest := mesh.polygon
		var bent := 0.0
		for i in 90:
			dog.position.x += 330.0 * MOTION_STEP
			dog.animate(MOTION_STEP, &"run", Vector2(330, 0), 1)
		for i in 30:
			dog.animate(MOTION_STEP, &"idle", Vector2.ZERO, 1)
			bent = maxf(bent, (mesh.polygon[mesh.polygon.size() - 1] - rest[rest.size() - 1]).length())
		check(bent > 0.3, "the tail paddle bends from its middle when the dog stops hard (%.2f px)" % bent)
	dog.free()
	# 轉身：頭先翻過去、身體還沒翻；翻面那一格彈簧歸零（尾巴不被速度變號甩一下）。
	dog = _motion_dog()
	for i in 60:
		dog.position.x += 160.0 * MOTION_STEP
		dog.animate(MOTION_STEP, &"idle", Vector2(160, 0), 1)
	dog.animate(MOTION_STEP, &"idle", Vector2(160, 0), -1)
	var springs := dog.motion().spring_angles()
	var calm := 0.0
	for angle in springs:
		calm = maxf(calm, absf(angle))
	dog.animate(MOTION_STEP, &"idle", Vector2(160, 0), -1)  # 第二格：頭（兩倍速）已翻、身體還在窄化
	var head_x := dog.joint_of("head").get_global_transform().x.x
	check(dog.scale.x > 0.0 and head_x < 0.0, "the head turns before the body (body %.2f, head %.2f)" % [dog.scale.x, head_x])
	check(calm < 0.05, "springs reset on the flip instead of whipping from the speed sign change (%.3f rad)" % calm)
	for i in 30:
		dog.animate(MOTION_STEP, &"idle", Vector2(160, 0), -1)
	check(dog.scale.x < 0.0 and dog.joint_of("head").get_global_transform().x.x < 0.0, "after the turn the head and body face the same way")
	dog.free()
