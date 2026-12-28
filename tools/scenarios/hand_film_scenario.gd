class_name HandFilmScenario
extends ScenarioBase
## 凜的手特寫（NE-614）：張開、捏起一張紙、放下、拿筆寫一個名字、翻一頁；鏡頭跟著手，手佔畫面一半。
## --shots 每 0.1 秒拍一張。

const ZOOM := 1.75


func run() -> void:
	Story.auto_skip = false
	var desk := _Desk.new()
	desk.configure(JSON.parse_string(FileAccess.get_file_as_string("res://data/owned_things/ch6_song_request.json")), null)
	add_child(desk)
	var shot := 0
	while is_instance_valid(desk) and not desk.done:
		if "--shots" in OS.get_cmdline_user_args():
			await capture("hand_%03d" % shot)
			shot += 1
			await wait(0.1)
		else:
			await get_tree().process_frame
	await finish()


class _Desk:
	extends SongBookCounter
	const NAME := "阿勇"
	const NAME_AT := Vector2(-34, 6)
	const NAME_PX := 30
	## 整張檯面往上移，手才完整入鏡。
	const RAISED := 50.0
	const NOTE_AT := Vector2(540, 190)
	var done := false
	var _note: LooseSheet
	var _ink: PenInk
	## 名字畫在紙的上面一層。
	var _name := Node2D.new()
	var _wrote := 0.0
	var _nib := Vector2.ZERO
	var _look := Vector2(520, 230)

	func _build_counter() -> void:
		super()
		_note = LooseSheet.new()
		_note.picture = _art(ART + "request_slip.webp")
		_note.position = NOTE_AT
		_note.rotation = -0.05
		_strip.add_child(_note)
		_note.add_child(_name)
		_name.draw.connect(_draw_name)
		_strip.position.y = -RAISED

	func _draw_name() -> void:
		if _ink == null or _wrote <= 0.0:
			return
		_nib = LedgerBook.write_to(_name, Typography.font(LedgerBook.HAND_FONT_ROLE), NAME, NAME.length() * _wrote, NAME_AT, NAME_PX, Color(LedgerBook.INK, 0.92), 5, _ink)
		if _wrote < 1.0:
			_hand.reach_to(_strip.position + _note.transform * _nib)

	func _process(delta: float) -> void:
		_over.position = _strip.position
		_over.queue_redraw()
		pages.advance(delta, FALL.x)
		_slip.visible = false
		_note.light = Color(0.95, 0.9, 0.8)
		if _note.held:
			_hand.goal = _strip.position + _note.corner()
		var room := VIEW * 0.5 / ZOOM
		_look = _look.lerp((_hand.goal + Vector2(12, 26)).clamp(room, VIEW - room), 1.0 - exp(-3.2 * delta))
		transform = Transform2D(0.0, Vector2.ONE * ZOOM, 0.0, VIEW * 0.5 - _look * ZOOM)

	func _rest() -> Vector2:
		return _strip.position + super()

	func _to(property: NodePath, value: Variant, seconds: float) -> void:
		await create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).tween_property(_hand, property, value, seconds).finished

	func _run() -> void:
		_hand.lay_pen(_strip, Vector2(494, 296), 0.3)
		await _bend(1.0)
		# 張開、握一下、再張開
		_hand.pose = CounterHand.Pose.OPEN
		_hand.goal = _strip.position + Vector2(545, 200)
		_hand.height = 0.5
		await _hand.come(true)
		await _wait(0.5)
		_hand.pose = CounterHand.Pose.GRIP
		await _wait(0.55)
		_hand.pose = CounterHand.Pose.OPEN
		await _wait(0.6)
		# 捏起一張紙
		_hand.pose = CounterHand.Pose.FLIP
		_hand.spread = 0.8
		await _to(^"goal", _strip.position + _note.corner() + Vector2(6, 12), 0.5)
		_hand.height = 0.12
		await _to(^"goal", _strip.position + _note.corner(), 0.25)
		_note.reparent(_over, false)
		await _to(^"spread", 0.0, 0.32)
		await _wait(0.12)
		_note.held = true
		Sfx.play(&"slip_take")
		var up := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		up.tween_property(_note, "up", 1.0, 0.8)
		up.tween_property(_note, "position", NOTE_AT + Vector2(-24, -34), 0.6).set_delay(0.35)
		up.tween_property(_note, "rotation", -0.12, 0.6).set_delay(0.35)
		up.tween_property(_hand, "height", 0.6, 0.8)
		await up.finished
		await _wait(0.5)
		# 放下：先放平，手指才張開
		var down := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		down.tween_property(_note, "position", NOTE_AT, 0.6)
		down.tween_property(_note, "rotation", -0.05, 0.6)
		down.tween_property(_note, "up", 0.0, 0.7).set_delay(0.15)
		down.tween_property(_hand, "height", 0.08, 0.7)
		await down.finished
		_note.held = false
		await _wait(0.12)
		await _to(^"spread", 0.75, 0.25)
		await _to(^"goal", _hand.goal + Vector2(10, 22), 0.25)
		_note.reparent(_strip, false)
		await _hand.come(false)
		# 拿筆寫名字
		_ink = PenInk.new()
		_note.add_child(_ink)
		await _ink.learn(NAME)
		var from := _ink.nib(NAME[0], 0.0)
		await _hand.take_pen(_strip.position + _note.transform * (NAME_AT + Vector2(from.x, from.y) * NAME_PX))
		while _wrote < 1.0:
			_wrote = minf(1.0, _wrote + get_process_delta_time() / 4.2)
			_name.queue_redraw()
			await get_tree().process_frame
		await _to(^"goal", _hand.goal + Vector2(8, -14), 0.28)
		await _hand.leave_pen()
		# 翻一頁
		_hand.pose = CounterHand.Pose.FLIP
		_hand.goal = _rest() + UNDER
		_hand.spread = 0.9
		await _hand.come(true)
		await _slide_under()
		await _wait(0.12)
		Sfx.play(&"book_page_lift")
		var turn := 0.0
		while turn < 1.0:
			turn = minf(1.0, turn + get_process_delta_time() / 0.95)
			pages.held = 0.55 * smoothstep(0.0, 1.0, turn)
			_hand.goal = _strip.position + BOOK_AT + pages.grip_at(pages.held)
			_hand.height = 0.08 + 0.3 * pages.held
			await get_tree().process_frame
		pages.let_go()
		Sfx.play(&"book_page_turn")
		_hand.spread = 0.7
		await _to(^"goal", _hand.goal + Vector2(10, 16), 0.3)
		await _hand.come(false)
		await _wait(0.4)
		done = true

	func _wait(seconds: float) -> void:
		await get_tree().create_timer(seconds).timeout
