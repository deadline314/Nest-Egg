class_name ThornTwoLivesSuite
extends ThornSuite
## 棘的兩條命（NE-560 第 6 步）：倒下、讀母親、爬起來、出手前的等待、自己按掉復原。

var _ended: Array = []
var _cells: Array = []
var _said: Array = []


func run() -> void:
	EventBus.boss_cells_changed.connect(_on_cells)
	Story.scene_started.connect(_on_said)
	await _open()
	_boss.resolved.connect(func(outcome: StringName, reads: int) -> void: _ended.append([outcome, reads]))
	await _test_first_fall()
	await _test_wait()
	await _test_answers()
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


func _on_cells(left: int, total: int, _label: String) -> void:
	_cells.append([left, total])


func _hit(amount: int) -> void:
	_boss.hurtbox.receive(DamageInfo.create(amount, Combat.Team.PLAYER, &"test_shot"))


## 召雷到一半被打倒：不會死，雷收掉，鑰匙掉下來，椅子滅一盞燈，他爬起來剩六成體力。
func _test_first_fall() -> void:
	_boss.data.attack_cooldown = 0.2
	_boss._storm_wait = 0.0
	_place(30.0)
	for i in 900:
		await physics_frames(1)
		if _boss._in_storm() and _boss.fsm.is_in(&"act"):
			break
	_place(46.0)  # 離他遠一點，不會一掉就踩到鑰匙
	_hit(500)
	check(_boss.fsm.is_in(&"down") and not _boss.is_dying(), "the first time his health runs out he falls but does not die")
	await physics_frames(40)  # 重擊的停頓過了，鑰匙也落地了
	check(not _boss.storm.is_calling() and _boss.dropped_keys() != Vector2.INF, "the rings are gone and the keys lie on the roof")
	var health := _boss.health.current
	_hit(5)
	for part in _boss.hurtbox.parts:
		check(not part.enabled, "%s cannot be hit while he is down" % part.part_id)
	check(_boss.health.current == health and _boss.chair.lit == 3 and _cells.is_empty(), "nothing hurts him on the ground and the chair has not read her yet")
	await physics_frames(int(_boss._read_at.x * 60.0) + 10)
	check(_boss.reads == 1 and _boss.chair.lit == 2 and _cells == [[3, 3], [2, 3]], "the chair reads his mother once: one lamp and one cell go out")
	check(_said.has(String(ThornBoss.RISING)), "the heroine says once what the chair did")
	check(await wait_state(_boss, &"idle", 600), "he gets up by himself")
	check(_boss.health.current == roundi(_boss.health.max_health * 0.6) and _boss.phase_set == "second" and is_equal_approx(_boss._walk, 40.0), "he goes on with six tenths of his health and walks slower")


## 出手前先停下來轉向椅子；這時打他就不出手；沒打他就照常出手。不再叫人。
func _test_wait() -> void:
	_boss._storm_wait = 1000.0
	_place(33.0)
	check(await wait_state(_boss, &"listen", 900), "before a move he stops to listen")
	check(_boss.facing == 1 and not _boss._is_armored(), "he faces the chair and has no armour")
	for i in 2:
		_boss.hurtbox.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_shot", Vector2(45.0, 0.0)))
		await physics_frames(10)
	check(_boss.fsm.is_in(&"idle"), "two pistol shots in the wait cancel the move")
	check(await wait_state(_boss, &"listen", 900), "he tries again")
	var waited := 0
	while _boss.fsm.is_in(&"listen") and waited < 120:
		waited += 1
		await physics_frames(1)
	check(_boss.fsm.is_in(&"windup") and absi(waited - 48) <= 2, "left alone he waits 0.8 seconds and then attacks (%d)" % waited)
	_boss.health.current = 4
	_hit(1)
	await physics_frames(30)
	check(not _boss._call_due, "he does not call anybody in the second life")


## 他等的時候她回話：三句，照順序，隔一陣子才有下一句；她開口的那次他聽得比較久。椅子在畫面外時，話從畫面邊緣傳來。
func _test_answers() -> void:
	check(_boss._answered == 1 and _said.has(ThornBoss.ANSWERS[0]) and not _said.has(ThornBoss.ANSWERS[1]), "his mother answers the first wait and stays quiet for the next one")
	for i in [1, 2]:
		await wait_state(_boss, &"idle", 600)
		_boss._answer_rest = 0.0
		_place(33.0)
		check(await wait_state(_boss, &"listen", 900), "he stops again")
		check(_boss._answered == i + 1 and _said.back() == ThornBoss.ANSWERS[i] and is_equal_approx(_boss._listen_for, 1.4), "answer %d comes and he listens longer (%s)" % [i + 1, _said])
		var voice := _boss.chair.voice
		var view := voice.get_viewport().get_canvas_transform().affine_inverse() * voice.get_viewport_rect()
		check(view.has_point(voice.global_position) and _level._bubble_anchor(String(ThornChair.SPEAKER)) == voice and int(voice.get_meta(MapBubbles.VOICE_SIDE)) == 1, "her words come from the side of the screen she is on (%s in %s)" % [voice.global_position, view])
	await wait_state(_boss, &"idle", 600)
	_boss._answer_rest = 0.0
	check(await wait_state(_boss, &"listen", 900) and _boss._answered == 3 and is_equal_approx(_boss._listen_for, 0.8), "after three answers he waits and hears nothing")


## 第二次倒下：單膝跪著自己按掉，只回報一次，椅子的燈不再減少，走到椅座邊坐下。
func _test_refuse() -> void:
	_boss.data.attack_cooldown = 1000.0
	_ended.clear()
	_place(30.0)
	_hit(500)
	check(_boss.fsm.is_in(&"refuse") and not _boss.is_dying() and not _boss.is_fighting(), "the second time he kneels and the fight is over")
	await physics_frames(int(_boss._refuse_press * 60.0) + 10)
	check(_ended == [[&"refused", 1]] and _boss.chair.lit == 2, "he switches the revival off himself and she is not read again (%s)" % [_ended])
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
	check(sources.size() == 5 and sources.all(DefeatCodex.has_card), "every way he can kill has its own card (%s)" % [sources])


## 找不到椅子：記下來，讀取照樣算，只是沒有燈。
func _test_no_chair() -> void:
	var lost := ThornChair.new()
	_boss.add_child(lost)
	check(not lost.setup(_boss.data.id, {"chair_prop": "test_missing_prop"}), "a missing chair is reported")
	lost.read_once()
	check(lost.lit == 2, "and the reading still counts without it")
	lost.queue_free()
