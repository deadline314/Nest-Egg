class_name ThornTwoLivesSuite
extends ThornSuite
## 只打身體時的棘（NE-605）：倒下、椅子讀母親、爬起來、同一段接著打；第三次自己按掉復原。

var _ended: Array = []
var _cells: Array = []
var _said: Array = []


func run() -> void:
	EventBus.boss_cells_changed.connect(_on_cells)
	Story.scene_started.connect(_on_said)
	await _open()
	_boss.resolved.connect(func(outcome: StringName, reads: int) -> void: _ended.append([outcome, reads]))
	await _test_first_fall()
	await _test_second_fall()
	await _test_refuse()
	await end_level(_level)
	await _open()
	_boss.resolved.connect(func(outcome: StringName, reads: int) -> void: _ended.append([outcome, reads]))
	await _test_cut_while_down()
	_test_no_chair()
	_test_defeat_cards()
	await end_level(_level)
	EventBus.boss_cells_changed.disconnect(_on_cells)
	Story.scene_started.disconnect(_on_said)


func _on_said(id: StringName, _mode: StringName) -> void:
	_said.append(String(id))


func _on_cells(left: float, total: int, _label: String) -> void:
	_cells.append([left, total])


func _hit(amount: int) -> void:
	_boss.hurtbox.receive(DamageInfo.create(amount, Combat.Team.PLAYER, &"test_shot"))


## 召雷到一半被打倒：不會死，雷收掉，鑰匙還在他身上，椅子滅一盞燈，他爬起來，這一段沒有前進。
func _test_first_fall() -> void:
	_boss.data.attack_cooldown = 0.2
	_boss._storm_wait = 0.0
	_place(30.0)
	for i in 900:
		await physics_frames(1)
		if _boss._in_storm() and _boss.fsm.is_in(&"act"):
			break
	_place(46.0)
	_hit(40)
	await physics_frames(3)
	var worn := _boss.health.ratio()
	check(worn < 1.0 and is_equal_approx(_cells.back()[0], snappedf(2.0 + worn, 0.02)) and is_equal_approx(_boss.fight_left(), 1.0), "shooting his body wears down the first lamp and nothing else (%s, %.2f)" % [_cells.back(), _boss.fight_left()])
	_hit(500)
	check(_boss.fsm.is_in(&"down") and not _boss.is_dying(), "the first time his health runs out he falls but does not die")
	await _down_for(0.6)  # 重擊的停頓過了，人也落地了
	check(not _boss.storm.is_calling() and _boss._has_keys() and _boss.global_position.y > FLOOR - 8.0, "the storm is over, he lies on the roof and still has his keys")
	var health := _boss.health.current
	_hit(5)
	for part in _boss.hurtbox.parts:
		check(not part.enabled, "%s cannot be hit while he is down" % part.part_id)
	check(_boss.health.current == health and _boss.chair.lit == 3, "nothing hurts him on the ground and the chair has not read her yet")
	await _down_for(_boss._read_at.x + 0.15)
	check(_boss.reads == 1 and _boss.chair.lit == 2 and is_equal_approx(_cells.back()[0], 2.0), "the chair reads his mother once: one lamp and one cell go out")
	check(await wait_state(_boss, &"idle", 600), "he gets up by himself")
	check(await _hears(1), "his mother no longer knows who he is when he looks at her")
	check(_boss.health.current == _boss.health.max_health and _boss.phase == 0 and not _boss.is_part_broken(&"mast"), "he goes on where he was, with all his health")


## 等他倒下滿幾秒（遊戲裡的時間）：重擊的停頓照真的時間算，機器快慢不同，用格數等會等不到落地。
func _down_for(seconds: float) -> void:
	for i in 1200:
		if not _boss.fsm.is_in(&"down") or (_boss.fsm.time_in_state >= seconds and _boss.is_on_floor()):
			return
		await physics_frames(1)


## 她那一句話說出來了沒有（第幾句看讀過幾次）。
func _hears(line: int) -> bool:
	for i in 120:
		if _said.has(ThornBoss.ANSWERS[line]):
			return true
		await physics_frames(1)
	return false


func _test_second_fall() -> void:
	_boss.data.attack_cooldown = 1000.0
	_boss._storm_wait = 1000.0
	_hit(500)
	check(_boss.fsm.is_in(&"down"), "the second time he falls as well")
	check(await wait_state(_boss, &"idle", 700) and _boss.reads == 2 and _boss.chair.lit == 1, "and one lamp is left")
	check(_said.has(ThornBoss.ANSWERS[2]), "she takes him for somebody else (%s)" % [_said])


## 第三次倒下：最後一盞燈也滅了，單膝跪著自己按掉，只回報一次，走到椅座邊坐下。
func _test_refuse() -> void:
	_boss.data.attack_cooldown = 1000.0
	_ended.clear()
	_place(30.0)
	_hit(500)
	check(_boss.fsm.is_in(&"refuse") and not _boss.is_dying() and not _boss.is_fighting(), "the third time he kneels and the fight is over")
	# 倒下時有慢動作，影格數對不上秒數：等到他按下去，最多四倍的時間。
	var skipping := Story.auto_skip
	Story.auto_skip = false
	for i in int(_boss._refuse_press * 240.0):
		if not _ended.is_empty():
			break
		await physics_frames(1)
	check(_said.back() == String(ThornBoss.REFUSING) and Story.is_cinematic_active() and _boss._is_seated(), "the film of him and his mother starts and he already sits by the chair behind it")
	check(String(GameState.get_flag(ThornBoss.END_FLAG, "")) == "refused", "the ending is known before the film, so leaving halfway does not start the fight again")
	Story.skip_cinematic()
	for i in 60:
		if not Story.is_cinematic_active():
			break
		await frames(1)
	check(not Story.is_cinematic_active() and not GameplayLock.is_locked() and Story._completed.has(ThornBoss.REFUSING), "skipping the film gives the roof back and the notebook can show it again")
	Story.auto_skip = skipping
	check(_ended == [[&"refused", 3]] and _boss.chair.lit == 0, "the last lamp goes out and he switches the revival off himself (%s)" % [_ended])
	for i in 2400:
		await physics_frames(1)
		if _boss._is_seated():
			break
	await physics_frames(60)
	check(_boss._is_seated() and _boss.facing == -1 and not _level.hud.boss_bar._cells.is_visible_in_tree(), "he walks to the chair base and sits down (%s)" % _boss.global_position)
	var health := _boss.health.current
	_hit(5)
	check(_boss.health.current == health and _ended.size() == 1 and _level.player.health.current > 0, "nothing more happens after that")


## 他趴著的時候斷線：等他站起來才結束，算倒下過一次。
func _test_cut_while_down() -> void:
	_ended.clear()
	_boss.data.attack_cooldown = 1000.0
	_hit(500)
	check(_boss.fsm.is_in(&"down"), "he falls again in a new try")
	await physics_frames(20)
	_boss.cut_box.opened.emit()
	check(_ended.is_empty(), "cutting the link while he is down waits")
	check(await wait_state(_boss, &"released", 600) and _ended == [[&"cut_after", 1]], "he gets up and it ends as cut after one fall (%s)" % [_ended])
	check(_said.back() == String(ThornBoss.CUT_ANSWER), "his mother has the last word (%s)" % [_said])


## 他的每一種傷害都有自己的敗北卡。
func _test_defeat_cards() -> void:
	var sources: Array[StringName] = [ThornWater.SOURCE]
	for id: StringName in _boss.pattern.moves:
		var source := str((_boss.pattern.moves[id]["params"] as Dictionary).get("source", ""))
		if source != "":
			sources.append(StringName(source))
	check(sources.size() == 6 and sources.all(DefeatCodex.has_card), "every way he can kill has its own card (%s)" % [sources])


## 找不到椅子：記下來，讀取照樣算，只是沒有燈。
func _test_no_chair() -> void:
	var lost := ThornChair.new()
	_boss.add_child(lost)
	check(not lost.setup(_boss.data.id, {"chair_prop": "test_missing_prop"}), "a missing chair is reported")
	lost.read_once()
	check(lost.lit == 2, "and the reading still counts without it")
	lost.queue_free()
