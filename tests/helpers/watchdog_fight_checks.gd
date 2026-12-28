class_name WatchdogFightChecks
extends RefCounted
## 看門狗在正式倉庫裡的三段與哨子（NE-606）：鍊子繞梁、只聽得到聲音、底座撞兩次、門壓住、死後保留、哨子的另一個結局。

const WAREHOUSE := "res://data/levels/ch1_warehouse.tres"


static func run(suite: EnemySuiteBase) -> void:
	await _asleep(suite)
	var saved := await _stages(suite)
	await _comes_back(suite, saved)
	await _whistle(suite)
	await _learns(suite)
	await _beam_is_no_perch(suite)


## saved：牠上次的進度，由關卡自己還原（重生、讀檔、換區都走這條路）。
static func _open(suite: EnemySuiteBase, saved := {}) -> Watchdog:
	if saved.is_empty():
		suite.level = await suite.start_level(load(WAREHOUSE) as LevelData)
	else:
		GameState.area_state(&"ch1_warehouse")["world"] = {RunSnapshot.BOSS_KEY + "watchdog": saved}
		suite.level = await suite.spawn_level(load(WAREHOUSE) as LevelData)
	suite.level.player.health.setup(999, 0.0)
	await suite.physics_frames(3)
	var dog: Watchdog = null
	for node in suite.level._entities.get_children():
		if node is Watchdog:
			dog = node
		elif node is Enemy:
			node.queue_free()  # 只驗看門狗：別的守衛開槍會把人打退
	return dog


static func _stand(suite: EnemySuiteBase, x: float, crouching := false) -> void:
	var player := suite.level.player
	player.set_physics_process(false)
	player.global_position = Vector2(x, 784.0)
	player.velocity = Vector2.ZERO
	player.is_crouching = crouching


## 蹲著靠近不會醒；耳朵豎著的時候還在動就醒。
static func _asleep(suite: EnemySuiteBase) -> void:
	var dog := await _open(suite)
	suite.check(dog != null and dog.chain != null and dog.dock != null and dog.shutter != null and dog.whistle != null, "the warehouse has the chain, dock, shutter and whistle")
	if dog == null or dog.chain == null:
		await suite.end_level(suite.level)
		return
	_stand(suite, dog.global_position.x - 80.0, true)
	await suite.physics_frames(60 * 6)
	suite.check(dog.fsm.is_in(&"dormant"), "crouching still next to it does not wake it (%s, speed %.1f, heard %s, seen %.2f, stir %.2f)" % [dog.fsm.current, suite.level.player.velocity.x, dog.ears.at, dog._seen_for, dog._stir])
	dog._stir = Watchdog.STIR_TIME - Watchdog.STIR_GRACE - 0.1
	suite.level.player.velocity.x = 40.0
	await suite.physics_frames(2)
	suite.check(not dog.fsm.is_in(&"dormant") or dog.entrance != null and dog.entrance.playing, "moving while its ears are up wakes it")
	await suite.end_level(suite.level)


static func _stages(suite: EnemySuiteBase) -> Dictionary:
	var dog := await _open(suite)
	dog.set_physics_process(false)
	dog._awake = true
	dog.fsm.transition(&"idle")
	var chain := dog.chain
	# 一、鍊子：從上面過、從底下回來算一圈，每繞一段就更短；反著走會鬆開。
	var beam := Vector2(chain.beam_x(), chain.beam_top())
	var over := func(from: int) -> void: _swing(chain, beam, from, -70.0)
	var under := func(from: int) -> void: _swing(chain, beam, from, 60.0)
	var full := chain.reach(0)
	over.call(1)
	suite.check(chain.half_turns == 1, "leaping over the beam winds half a turn (%d)" % chain.half_turns)
	over.call(-1)
	suite.check(chain.half_turns == 0, "leaping back the same way lets it go again (%d)" % chain.half_turns)
	for i in 3:
		over.call(1)
		under.call(-1)
	suite.check(chain.is_caught() and chain.reach() < full, "three full turns hoist its head at the beam (%d)" % chain.half_turns)
	# 二、頸圈扯掉：看不到，只認聲音。
	var before := dog.health.current
	dog.break_part(Watchdog.COLLAR)
	suite.check(dog.phase == Watchdog.BLIND and dog._is_blind() and dog.health.current == before, "tearing the collar off leaves it blind; the body bar is not what ends a stage")
	dog.ears.forget()
	EventBus.footfall.emit(Vector2(900.0, 784.0), 0.4)
	suite.check(not dog.ears.has_clue(), "a crouched step is silent")
	EventBus.footfall.emit(Vector2(900.0, 784.0), 1.0)
	suite.check(dog.ears.has_clue() and dog.ears.at.x == 900.0, "a running step is heard")
	suite.check(dog.telegraph_seconds(&"seek") - Watchdog.EAR_LEAD >= 0.4, "it listens at least 0.4 s after the ear turns before it charges (%.2f s)" % dog.telegraph_seconds(&"seek"))
	# 三、底座撞兩次。
	dog._ram_dock()
	suite.check(dog.dock.state == WatchdogDock.State.LOOSE and dog.phase == Watchdog.BLIND, "the first ram loosens the dock")
	dog._pending_shift = false
	dog._ram_dock()
	suite.check(dog.dock.state == WatchdogDock.State.TORN and dog.phase == Watchdog.LOOSE, "the second ram tears it out and the chase begins")
	var saved: Dictionary = dog.capture_state()
	# 四、門：沒砸到就躺著，壓到才露出電源；電源壞了才倒下、升起隔牆。
	var toggled: Array[StringName] = []
	var on_toggle := func(channel: StringName, _active: bool) -> void: toggled.append(channel)
	EventBus.mechanism_toggled.connect(on_toggle)
	dog.global_position.x = dog.shutter.global_position.x + 300.0
	dog._on_shutter_fell()
	suite.check(not dog.fsm.is_in(&"pinned"), "a shutter dropped too early misses it")
	dog.global_position.x = dog.shutter.global_position.x + 20.0
	dog._on_shutter_fell()
	dog._refresh_parts()
	suite.check(dog.fsm.is_in(&"pinned") and dog.is_part_open(Watchdog.POWER), "the shutter pins it and its power source shows")
	dog.set_physics_process(true)
	await _shoot_power(suite, dog)
	dog.break_part(Watchdog.POWER)
	await suite.physics_frames(2)
	suite.check(dog.is_dying(), "breaking the power source ends the fight")
	for i in 60 * 5:
		if toggled.has(&"watchdog_gate"):
			break
		await suite.physics_frames(1)
	suite.check(toggled.has(&"watchdog_gate"), "the partition opens")
	EventBus.mechanism_toggled.disconnect(on_toggle)
	await suite.end_level(suite.level)
	return saved


## 電源露出來時，站在綠貨櫃上，或從牠頭上跳過去的時候，都打得到。
static func _shoot_power(suite: EnemySuiteBase, dog: Watchdog) -> void:
	await suite.physics_frames(30)
	var power := dog._parts_by_id[Watchdog.POWER]
	var gun := load("res://data/weapons/pistol.tres") as WeaponData
	for from: Vector2 in [Vector2(84.0, -48.0), Vector2(-50.0, -90.0)]:
		var muzzle := Vector2(dog.shutter.global_position.x, 784.0) + from + Vector2(0.0, -38.0)
		var before := power.health.current
		WeaponSystem.fire(gun, muzzle, (power.center() - muzzle).normalized(), Combat.Team.PLAYER)
		await suite.physics_frames(20)
		suite.check(power.health.current < before, "a shot at the power source from %s hits it (power %s, dog %s facing %d, %d of %d left)" % [muzzle, power.center(), dog.global_position, dog.facing, power.health.current, before])


## 牠從 from 那一邊越過橫梁（height 是相對梁頂的高度，負的從上面）。
static func _swing(chain: WatchdogChain, beam: Vector2, from: int, height: float) -> void:
	for i in 21:
		var u := float(i) / 20.0
		var feet := Vector2(beam.x + from * lerpf(90.0, -90.0, u), 784.0)
		if height < 0.0:
			feet.y = lerpf(784.0, beam.y + height, sin(PI * u))
		chain.track(feet, feet + Vector2(0.0, -45.0))


static func _comes_back(suite: EnemySuiteBase, saved: Dictionary) -> void:
	var dog := await _open(suite)
	saved = saved.duplicate(true)
	(saved["broken"] as Array).append("gun_arm")
	dog.restore_state(saved)
	var turret := dog.creature.joint_of(Watchdog.TURRET)
	suite.check(dog.phase == Watchdog.LOOSE and dog.fsm.is_in(&"dormant"), "after a death it sleeps again at the stage it had reached")
	suite.check(dog.is_part_broken(&"gun_arm") and turret != null and (turret.get_child(0) as Sprite2D).texture == LitTextures.load_texture("res://art/creatures/watchdog/turret_torn.png") and dog.dock.state == WatchdogDock.State.TORN, "the broken gun and the torn dock are there from the first frame")
	suite.check(dog.chain.half_turns == 0, "the turns are not kept")
	await suite.physics_frames(80)
	suite.check(suite.level.camera.is_looking_away_from(suite.level.player.global_position), "the first look goes to the dog, so prompts beside her are out of the shot")
	dog.restore_state("broken save")
	suite.check(dog.phase == Watchdog.LOOSE, "a damaged save entry is reported and ignored")
	await suite.end_level(suite.level)


static func _whistle(suite: EnemySuiteBase) -> void:
	var dog := await _open(suite)
	var toggled: Array[StringName] = []
	var on_toggle := func(channel: StringName, _active: bool) -> void: toggled.append(channel)
	EventBus.mechanism_toggled.connect(on_toggle)
	dog.whistle._on_taken()
	suite.check(StoryItems.owns(WatchdogWhistle.ITEM), "the whistle stays with her")
	suite.check(not dog.whistle._cut.enabled, "the power box cannot be used while it is asleep or fighting")
	dog.sit()
	await suite.physics_frames(2)
	suite.check(dog.is_sitting() and dog.whistle._cut.enabled, "the whistle makes it sit and the power box can be used")
	dog.shut_down()
	await suite.physics_frames(2)
	suite.check(dog.is_spared() and not dog.is_dying() and toggled.has(&"watchdog_gate") and dog.completed_channel() == &"watchdog_gate", "switching the power off opens the partition and leaves it alive")
	var saved: Dictionary = dog.capture_state()
	EventBus.mechanism_toggled.disconnect(on_toggle)
	await suite.end_level(suite.level)
	dog = await _open(suite)
	dog.restore_state(saved)
	_stand(suite, dog.global_position.x - 60.0)
	await suite.physics_frames(60)
	suite.check(dog.is_spared() and dog.fsm.is_in(&"asleep"), "it stays asleep when she comes back")
	await suite.end_level(suite.level)
	dog = await _open(suite, saved)
	suite.check(dog.is_spared() and dog.fsm.is_in(&"asleep"), "the level itself puts it back to sleep after a death or a load")
	await suite.end_level(suite.level)


## 站在橫梁上連開三槍，牠就把橫梁撞開：她掉下來、一時站不上去，盪完又站得上去。開一槍不會。第一、二段都一樣。
static func _beam_is_no_perch(suite: EnemySuiteBase) -> void:
	for blind: bool in [false, true]:
		var dog := await _open(suite)
		var player := suite.level.player
		player.global_position = Vector2(dog.chain.beam_x(), dog.chain.beam_top() - 1.0)
		player.velocity = Vector2.ZERO
		dog._awake = true
		if blind:
			dog.chain.half_turns = WatchdogChain.CAUGHT
			dog.break_part(Watchdog.COLLAR)
			dog._pending_shift = false
		dog.fsm.transition(&"idle")
		await suite.physics_frames(4)
		var label := "blind" if blind else "chained"
		dog._on_player_shot(player.global_position)
		suite.check(not dog._wants_beam() and dog._on_beam(player), "%s: one shot from the beam is let go" % label)
		for i in 2:
			dog._beam_heard = 1.0
			dog._on_player_shot(player.global_position)
		suite.check(dog._wants_beam(), "%s: the third shot in a row is not" % label)
		dog.fsm.transition(&"idle")
		if blind:
			dog.ears.hear(dog.dock.center(), 1.0)  # 正在聽別的聲音也一樣
		var swung := -1
		var down := false
		for i in 60 * 5:
			await suite.physics_frames(1)
			if swung < 0 and dog.chain.is_swinging():
				swung = i
			down = down or player.global_position.y > dog.chain.beam_top() + 50.0
			if down:
				break
		suite.check(swung >= 40, "%s: it warns before it rams the beam (%d frames)" % [label, swung])
		suite.check(down, "%s: she drops off the beam (y %.0f, top %.0f)" % [label, player.global_position.y, dog.chain.beam_top()])
		dog.set_physics_process(false)
		for i in 60 * 6:
			if not dog.chain.is_swinging():
				break
			await suite.physics_frames(1)
		suite.check(not dog.chain.is_swinging() and dog.chain._deck.collision_layer == Layers.PLATFORM, "%s: the beam settles and can be stood on again" % label)
		await suite.end_level(suite.level)


## 撞歪過底座就認得它：聲音在底座上時煞住，聲音在後面才撞；看過門怎麼動，就先伏低再竄過去。打頭目時電話亭不能撥。
static func _learns(suite: EnemySuiteBase) -> void:
	var dog := await _open(suite)
	_stand(suite, 400.0)
	dog._awake = true
	dog._show_boss_bar("看門狗")
	suite.check(HudRules.boss_fight and HudRules.hud_combat(), "the booth, talks and notices wait while the boss bar is up")
	for node in suite.level.get_tree().get_nodes_in_group(NpcActor.GROUP):
		var npc := node as NpcActor
		if npc != null:
			npc._combat_prompt_shown = true
			npc._player_in_range = true
			npc._prompt_player = suite.level.player
			suite.check(not npc._prompt_reach(), "%s does not explain why it cannot talk during a boss fight" % npc.data.id)
	dog.chain.half_turns = WatchdogChain.CAUGHT
	dog.break_part(Watchdog.COLLAR)
	dog.dock.restore(WatchdogDock.State.LOOSE)
	for beyond: float in [0.0, 70.0]:
		dog.global_position = Vector2(dog.dock.center().x - 170.0, 784.0)
		dog._pending_shift = false
		dog._retreat_left = 0.0
		dog._sniff_left = 0.0
		dog.fsm.transition(&"idle")
		dog.ears.forget()
		dog.ears.hear(dog.dock.center() + Vector2(beyond, 0.0), 1.0)
		var sniffed := false
		for i in 150:
			await suite.physics_frames(1)
			sniffed = sniffed or dog._sniff_left > 0.0
			if sniffed or dog.dock.state == WatchdogDock.State.TORN:
				break
		if beyond == 0.0:
			suite.check(sniffed and dog.dock.state == WatchdogDock.State.LOOSE, "it knows the dock now: a sound on it makes the dog stop and sniff")
		else:
			suite.check(dog.dock.state == WatchdogDock.State.TORN, "a sound from behind the dock still makes it run into it")
	dog._pending_shift = false
	var door := dog.shutter.global_position.x
	var bolts := dog.shutter
	bolts.slip(true)
	var reach := dog._anchor.x - dog.pattern.leash_length
	suite.check(door + bolts.half_width() < reach and reach - door < 200.0, "the hanging door is right beside the ground it fights on, just out of reach of the leash (door %.0f, leash %.0f)" % [door, reach])
	var hit := DamageInfo.new()
	hit.amount = 1
	bolts._hooks[0].health.take_damage(hit)
	suite.check(not bolts.is_cut(0), "its hooks hold until the dock is torn out")
	bolts.sag(true)
	dog.global_position = Vector2(door + 170.0, 784.0)  # 綠貨櫃的另一邊
	dog.fsm.transition(&"idle")
	await suite.physics_frames(20)
	bolts._hooks[0].health.take_damage(hit)
	suite.check(bolts.is_cut(0), "one shot breaks a hook now")
	suite.check(dog._wary, "it has seen the shutter give way")
	_stand(suite, door - 90.0)
	var crouched := false
	for i in 360:
		await suite.physics_frames(1)
		crouched = crouched or dog.current_move() == &"dart" and dog.fsm.is_in(&"windup")
		if dog.global_position.x < door - 60.0:
			break
	suite.check(crouched and dog.global_position.x < door, "it stops low in front of the shutter, then darts through (x %.0f, door %.0f)" % [dog.global_position.x, door])
	EventBus.boss_bar_closed.emit()
	suite.check(not HudRules.boss_fight, "everything comes back once the fight is over")
	await suite.end_level(suite.level)
