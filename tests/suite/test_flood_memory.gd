class_name FloodMemorySuite
extends TestSuite
## 洪水那一夜（ST-83）：沒看過到不了對質、看完能到、中途離開接得回來、舊存檔不擋、看過一次以後可以跳過，和那一段怎麼玩。

const SCENE := &"ch5_t_flood_memory"
const CHIP := &"ch5_dispatch_flood_chip"
const OLD_K := &"ch5_dispatch_archive_old_k"
const OFFER := &"ch5_t_ask_backup_trade"
const CONFIRMED := &"ch5_anchor_identity_confirmed"
const HALF := &"ch5_flood_street_half"
const STREET_DONE := &"ch5_flood_street_done"
const SEEN := &"ch5_flood_memory_seen"
const KNOWN := &"ch5_flood_known"
const EXPLAINED := &"ch5_backup_trade_explained"
const WATCHED := "user://test_watched_scenes.cfg"
const FAST := 60.0
const TICK := 0.05


func run() -> void:
	var usual := WatchedScenes.path
	var skipping := Story.auto_skip
	Story.auto_skip = false
	_forget()
	_test_gates()
	await _test_leave_and_come_back()
	await _test_skip_on_replay()
	_test_old_saves()
	await _test_surge()
	_forget()
	WatchedScenes.path = usual
	Story.auto_skip = skipping
	GameState.start_new_run(GameState.difficulties[1])


func _forget() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(WATCHED))
	WatchedScenes.path = ""
	WatchedScenes.has(SCENE)
	WatchedScenes.path = WATCHED


func _fresh(flags: Array[StringName]) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for flag in flags:
		GameState.set_flag(flag)
	Story.outcomes.refresh_derived()


func _test_gates() -> void:
	_fresh([])
	check(Story.resolve_dispatch(CHIP) == &"ch5_t_flood_chair_first", "the chip reader sends Rin to the chair first")
	_fresh([CONFIRMED])
	check(Story.resolve_dispatch(CHIP) == SCENE, "with the chair read, the reader plays the night of the flood")
	check(Story.resolve_dispatch(OLD_K) != OFFER, "Old K cannot be confronted before the memory is seen")
	var old_k := load("res://data/npcs/ch5_archive_old_k.tres") as NpcData
	check(old_k.spawn_requires_flag == KNOWN and not GameState.has_flag(KNOWN), "he only comes down once Rin has seen it")
	var quest := Story.quest_catalog().get("ch5_anchor_agreement", {}) as Dictionary if Story.has_method(&"quest_catalog") else {}
	if not quest.is_empty():
		check(quest["steps"][0]["flag"] == String(KNOWN), "the goal names the reader before Old K")


## 走完前半段離開，再回來從後半段接；看完才算數。
func _test_leave_and_come_back() -> void:
	_fresh([CONFIRMED])
	check(Story.cancels_on_skip(SCENE), "the first time, Esc leaves instead of skipping")
	check(await _open(), "the memory begins")
	for i in 900:
		if GameState.has_flag(HALF):
			break
		await frames(1)
	check(GameState.has_flag(HALF), "reaching the middle of the street is remembered")
	Story._player.skip()
	await _wait_until_closed()
	check(not GameState.has_flag(SEEN) and GameState.has_flag(HALF) and not WatchedScenes.has(SCENE), "leaving keeps the place and counts as not seen")
	check(Story.resolve_dispatch(CHIP) == SCENE, "the reader still offers it")
	await _open()
	var began := INF
	for i in 1500:
		if not Story.is_cinematic_active():
			break
		var walker := Story._player.actor_named(&"old_k") if is_instance_valid(Story._player) else null
		if began == INF and walker != null and Story._player._stage != null and Story._player._stage.stage_id == &"ch5_flood_street":
			began = walker.position.x
		if is_instance_valid(Story._player):
			Story._player._advance_requested = true   # 玩家一直按繼續
		await frames(1)
	check(began < 1200.0, "it picks up in the second half of the street (x %.0f)" % began)
	check(GameState.has_flag(STREET_DONE) and GameState.has_flag(SEEN) and GameState.has_flag(KNOWN), "watching to the end counts (%s)" % (Story._player._current_where if is_instance_valid(Story._player) else "closed"))
	check(Story.resolve_dispatch(OLD_K) == OFFER, "now Rin can ask Old K")
	check(Story.resolve_dispatch(CHIP) == &"ch5_t_flood_revisit", "the reader does not make her watch it again")
	check(WatchedScenes.has(SCENE), "it is remembered across runs")


## 重玩章節：同一場可以整段跳過，跳過就算看過。
func _test_skip_on_replay() -> void:
	_fresh([CONFIRMED])
	check(not Story.cancels_on_skip(SCENE), "in a later run Esc skips it")
	await _open()
	await frames(3)
	if is_instance_valid(Story._player):
		Story._player.skip()
	await _wait_until_closed()
	check(GameState.has_flag(SEEN) and Story.resolve_dispatch(OLD_K) == OFFER, "skipping still opens the way to Old K")


func _test_old_saves() -> void:
	_fresh([CONFIRMED, EXPLAINED])
	check(GameState.has_flag(KNOWN) and not GameState.has_flag(SEEN), "a save past the confrontation is not sent back")
	check(Story.resolve_dispatch(OLD_K) == &"ch5_t_backup_clause_hint", "Old K carries on where that save was")
	_fresh([CONFIRMED])
	var saved := RunSnapshot.capture("res://data/levels/ch5_basement_archive.tres", {"health": 4, "position": [100, 160], "world": {}, "loadout": {}})
	for flag in [HALF, STREET_DONE, SEEN, KNOWN]:
		saved["story"]["flags"].erase(String(flag))
	RunSnapshot.apply(RunSnapshot.prepare(saved.duplicate(true))["data"], false)
	check(Story.resolve_dispatch(CHIP) == SCENE, "a save between the chair and Old K can still play it")


func _open() -> bool:
	if not Story.play(SCENE, false):
		return false
	for i in 60:
		if is_instance_valid(Story._player):
			Story._player.speed = FAST
			return true
		await frames(1)
	return false


func _wait_until_closed() -> void:
	for i in 600:
		if not Story.is_cinematic_active():
			return
		await frames(1)
	check(false, "the memory closed in time")


## 浪：抓著繩子站得住，沒抓就被推回去；時間走完從這一段開頭再來。
func _test_surge() -> void:
	_fresh([CONFIRMED])
	await _open()
	var carry: CutscenePlayable = null
	for i in 600:
		carry = Story._player._playable if is_instance_valid(Story._player) else null
		if carry != null:
			break
		await frames(1)
	check(carry != null, "the street opens")
	if carry == null:
		return
	Story._player.speed = 1.0
	carry.set_process(false)
	PadInput.press(&"move_left")
	_advance_until(carry, func() -> bool: return carry.wave_near())
	check(carry.wave_near(), "a surge comes while he walks")
	_advance_until(carry, func() -> bool: return carry.pushes == 1)
	var hit: float = carry._actor.position.x
	_advance_until(carry, func() -> bool: return carry.phase == carry.Phase.WALK)
	check(carry.pushes == 1 and carry._actor.position.x > hit + 40.0, "without the rope he is pushed back (%d pushes, %.0f to %.0f)" % [carry.pushes, hit, carry._actor.position.x])
	_advance_until(carry, func() -> bool: return not carry.wave_near())
	carry._wave = 0   # 再來一次同一個浪
	_advance_until(carry, func() -> bool: return carry.wave_near())
	PadInput.press(&"interact")
	carry.advance(TICK)
	var hand := Vector2.ZERO
	for i in 240:   # 骨架照真實時間動，忙的機器上 30 格還沒伸到
		await frames(1)
		hand = carry._actor.rig.bone(&"hand_front").global_position - carry._actor.global_position
		if hand.x * carry._heading > 6.0 * carry._unit:
			break
	check(hand.x * carry._heading > 6.0 * carry._unit, "his near hand reaches ahead for the rope (%s)" % hand)
	_advance_until(carry, func() -> bool: return not carry.wave_near())
	PadInput.release(&"interact")
	check(carry.pushes == 1, "holding the rope keeps him in place (%d pushes)" % carry.pushes)
	PadInput.release(&"move_left")
	carry.set_process(true)
	await _stays_on_his_back(carry)
	carry.set_process(false)
	_advance_until(carry, func() -> bool: return carry.phase == carry.Phase.WALK)
	carry.left = 0.01
	carry.advance(TICK)
	check(carry.phase == carry.Phase.RESET, "running out of time starts the stretch over")
	PadInput.release(&"move_left")
	Story._player.speed = FAST
	Story._player.skip()
	await _wait_until_closed()


func _advance_until(carry: CutscenePlayable, done: Callable) -> void:
	for i in 1200:
		if done.call():
			return
		carry.advance(TICK)


## 走著、轉身、往上托的時候，他兩隻手的掌心都貼在她大腿下面，她的胸口都貼著他的背（ST-84）。
func _stays_on_his_back(carry: CutscenePlayable) -> void:
	var chest: Bone2D = carry._actor.rig.bone(&"chest")
	var widest := 0.0
	var resting: Vector2 = carry._carried._seat.position
	var drift := 0.0
	for action: StringName in [&"move_left", &"move_right", &"move_left"]:
		PadInput.press(action)
		for i in 40:
			if i == 20:
				carry._slip = carry.SHRUG_AT
			await frames(1)
			for hand: String in (["front", "back"] if carry._brace == 0.0 else ["back"]):   # 抓著繩子的手不算
				widest = maxf(widest, carry._carried.palm_gap(hand))
			drift = maxf(drift, resting.distance_to(carry._carried._seat.position))
		PadInput.release(action)
	check(carry._carried._seat.get_parent() == chest, "she hangs on his chest bone")
	check(widest < 0.6, "both palms stay under her thigh (widest gap %.2f)" % widest)
	check(drift < 3.0, "she never slides off his back (%.2f)" % drift)
