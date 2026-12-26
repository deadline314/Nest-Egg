class_name ThornCareSuite
extends ThornSuite
## 打完以後看護來接棘的母親（NE-566、NE-567）：斷了線就扶她進屋；棘自己按掉復原就只留著門；缺資料時頭目戰照常。

const LIMIT := 60 * 60

var _said: Array[StringName] = []


func run() -> void:
	Story.scene_started.connect(_on_said)
	await _test_cut()
	await _test_refused()
	_test_missing_data()
	Story.scene_started.disconnect(_on_said)


func _on_said(id: StringName, _mode: StringName) -> void:
	_said.append(id)


func _start() -> ThornCare:
	await _open()
	_said.clear()
	_level.player.health.setup(5000, 0.1)
	_place(25.0)
	check(await wait_state(_boss, &"idle", 240), "Thorn wakes when the player comes near")
	return _boss.chair.care


func _test_cut() -> void:
	var care := await _start()
	check(care != null and is_instance_valid(care.mother) and care.mother._actor.pose == &"sit" and care.carer != null and not care.carer.visible, "she sits in the chair and nobody else is there during the fight")
	check(care._lip != null and care._lip.z_index > care.mother._actor.z_index and care._lip.modulate.a == 1.0, "the front edge of the ring is drawn in front of her shoes")
	check(care._open_door == null, "the door behind her is shut and dark before he comes")
	_boss.cut_box.opened.emit()
	await physics_frames(60)
	check(GameState.get_flag(ThornBoss.END_FLAG) == "cut_before" and not care.is_playing(), "the caregiver waits until the ladder is open")
	_place(60.0)
	GameState.set_flag(ThornCare.RESOLVED)
	var gaps: Array[float] = []
	var holds: Array[float] = []  # 他的手在身前多遠；垂下來時在 0 附近
	for i in LIMIT:
		await physics_frames(1)
		if GameState.has_flag(ThornCare.SEEN):
			break
		if care._supporting and care.mother.is_strolling():
			gaps.append(care.mother.global_position.x - care.carer.global_position.x)
			holds.append(care.carer.palm(&"front").x - care.carer.global_position.x)
			var error := absf(care.mother.global_position.y - care._floor_at(care.mother.global_position.x))
			if error > 1.0:
				check(false, "her feet are on the floor on the way (%.1f off at %.0f)" % [error, care.mother.global_position.x])
				break
	check(GameState.has_flag(ThornCare.SEEN), "she is taken inside within a minute")
	check(_said.filter(func(id: StringName) -> bool: return String(id).contains("_care_")) == [ThornCare.ASK, ThornCare.WORRY, ThornCare.ANSWER], "the three lines come in order (%s)" % [_said])
	var together := gaps.slice(gaps.size() / 3)  # 前三分之一是她轉身、他跟上來
	check(not together.is_empty() and together.min() > 5.0 and together.max() < 13.0, "he stays at her side on the way in (%s to %s)" % [together.min(), together.max()])
	var held := holds.slice(holds.size() / 3)
	check(not held.is_empty() and held.min() > 4.0, "his hand stays on her all the way, down the steps too (%s)" % [held.min()])
	await physics_frames(2)
	check(not is_instance_valid(care.mother) and not is_instance_valid(care.carer) and care._sunk >= 1.0, "both are inside and the glass is down")
	check(care._open_door == null or care._open_door.is_queued_for_deletion(), "he shuts the door behind them")
	await end_level(_level)
	await _open()
	GameState.set_flag(ThornCare.SEEN)
	var later := ThornCare.new()
	_level.add_child(later)
	check(later.setup(_boss.chair._chair, _level, _boss.pattern.hooks, &"cut_before") and later.mother == null and later.carer == null, "she is not back in the chair when the roof is loaded again")
	await end_level(_level)


func _test_refused() -> void:
	var care := await _start()
	_boss.fsm.transition(&"released")  # 不讓他打人
	care.ended(&"refused")
	_place(60.0)
	GameState.set_flag(ThornCare.RESOLVED)
	for i in LIMIT:
		await physics_frames(1)
		if GameState.has_flag(ThornCare.SEEN):
			break
	await physics_frames(2)
	check(_said.has(ThornCare.LEAVE_BE) and not _said.has(ThornCare.ASK), "when Thorn ended it himself the caregiver only leaves the door open (%s)" % [_said])
	check(is_instance_valid(care.mother) and care.mother._actor.pose == &"sit" and care._sunk == 0.0 and not is_instance_valid(care.carer), "she stays in her chair and he goes back to the door")
	check(is_instance_valid(care._open_door), "the door is left open for her")
	await end_level(_level)


func _test_missing_data() -> void:
	var care := ThornCare.new()
	check(not care.setup(null, null, {}, &""), "without a chair or positions nothing is placed and nothing breaks")
	care.free()
