class_name SlipCounter
extends CounterScreen
## 第二章在櫃台上看單子（NE-614）：折了三年的單子一鬆手就捲回去，拿桌上的茶杯、印章、鈴壓住紙角；字整個露出來才開口，決定完在帳本上寫一行。
## 沒有失敗：放錯再拿起來就好。文字與位置在 data/owned_things/ch2_slip.json。

const SLIP_AT := Vector2(334, 226)
const SLIP_TILT := 0.022
const GRAB_NEAR := 44.0
## 壓在角上時往紙裡面收多少，看得出是壓著紙。
const SEAT := 9.0
const READ_SECONDS := 0.9
const WRITE_SECONDS := 1.8
const TAKE_SECONDS := 0.55
## 「清」和「勇」在紙上的範圍（紙的座標）。東西壓到這裡就看不到字。
const MARK := Rect2(-67, 24, 140, 93)
const MARK_CORE := Rect2(-50, 34, 104, 74)
const CHOICE := &"ch2_t_slip_choice"
const LOOK := &"ch2_t_slip_look"
const CHOICES: Dictionary[StringName, StringName] = {
	&"ch2_t_slip_return": &"return", &"ch2_t_slip_egret": &"sell", &"ch2_t_slip_keep": &"keep"}

var slip: CurlingSlip
var weights: Array[CounterWeight] = []
var holding: CounterWeight
## 手掌正按在紙上（按住確認鍵）：放開紙又會捲起來。
var _palm := false
var _grip := Vector2.ZERO
var _read := 0.0
var _idle := 0.0

signal _flattened


static func scene_ids() -> PackedStringArray:
	return PackedStringArray([LOOK, CHOICE] + CHOICES.keys())


func _build_counter() -> void:
	_build_shop()
	slip = CurlingSlip.new()
	slip.position = SLIP_AT
	slip.rotation = SLIP_TILT
	slip.back = _art(ART + "slip_back.png")
	slip.front = _print_sheet()
	slip.sprang.connect(func(_corner: int) -> void: Sfx.play(&"foley_paper", -9.0))
	_strip.add_child(slip)
	_add_lamp(slip.position + CurlingSlip.CORNERS[0] + Vector2(-2, -1))
	for entry: Dictionary in _spec["weights"]:
		var weight := CounterWeight.new()
		weight.setup(_art(entry["art"]), float(entry["width"]), float(entry["base"]), StringName(str(entry.get("sound", ""))))
		weight.position = Vector2(entry["at"][0], entry["at"][1])
		_strip.add_child(weight)
		weights.append(weight)


## 紙的正面印一次就好：底紙、印的格線與手寫的字、那個大字。
func _print_sheet() -> Texture2D:
	var print := SubViewport.new()
	print.transparent_bg = true
	print.render_target_update_mode = SubViewport.UPDATE_ONCE
	print.size = Vector2i(CurlingSlip.SIZE * 4.0)
	var sheet := _Sheet.new()
	sheet.paper = _art(ART + "slip_front.png")
	sheet.mark = _art(ART + "paid_%s.png" % Story.language)
	sheet.title = RecorderLoop.local(_spec["slip"]["title"])
	for row: Dictionary in _spec["slip"]["rows"]:
		sheet.rows.append([RecorderLoop.local(row["label"]), RecorderLoop.local(row["value"])])
	sheet.size = CurlingSlip.SIZE * 4.0
	print.add_child(sheet)
	add_child(print)
	return print.get_texture()


func _run() -> void:
	_hold_player(true)
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Sfx.play(&"foley_paper", -8.0)
	await _bend(1.0)
	pressing = true
	_hand.come(true)
	_refresh_legend()
	await _flattened
	pressing = false
	_legend.template = ""
	await _hand.come(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _raise(TALK_RAISE)
	await Story.play_and_wait(LOOK, false)
	await _decide(CHOICE, CHOICES)
	await _raise(0.0)
	await _take_slip()
	await _write_down()
	await _browse()
	await _bend(0.0)
	_leave()


## 三個決定都是她帶走：手按著紙，從壓著的東西底下抽出來。
func _take_slip() -> void:
	_hand.pose = CounterHand.Pose.PRESS
	_hand.goal = slip.position + Vector2(6, 60)
	await _hand.come(true)
	Sfx.play(&"foley_paper", -8.0)
	var away := Vector2(16, VIEW.y - slip.position.y + CurlingSlip.SIZE.y)
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_property(slip, "position", away, TAKE_SECONDS).as_relative()
	tween.tween_property(_hand, "goal", away, TAKE_SECONDS).as_relative()
	await tween.finished
	slip.hide()
	_hand.stay_out()


func _write_down() -> void:
	var ledger: Dictionary = _spec["ledger"]
	_book.heading = RecorderLoop.local(ledger["today"])
	_book.payer = RecorderLoop.local(ledger["payer"])
	_book.lines = _morning_lines()
	_book.old = _book.lines.size()
	_book.lines.append(RecorderLoop.local(ledger[String(_choice)]))
	_book.queue_redraw()
	await slide_to(Cell.LEDGER)
	_hand.pose = CounterHand.Pose.WRITE
	_hand.goal = _pen_at()
	await _hand.come(true)
	Sfx.play(&"foley_paper", -14.0)
	var tween := create_tween()
	tween.tween_method(func(part: float) -> void:
		_book.written = part
		_hand.goal = _pen_at() + Vector2(sin(part * 70.0), sin(part * 97.0) - 1.0) * 1.6, 0.0, 1.0, WRITE_SECONDS)
	await tween.finished
	await _hand.come(false)


## 筆尖寫到哪裡（畫面座標）。
func _pen_at() -> Vector2:
	return _strip.position + _book.position + _book.tip


## 早上顧櫃台記過的那幾行，排在單子那一行上面。
func _morning_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	var morning := load(_spec["ledger"]["morning"]) as MinigameData
	if morning == null:
		return lines
	for entry in morning.rounds:
		var outcome: Dictionary = (entry["outcomes"] as Dictionary).get(str(GameState.get_flag(StringName(str(entry["flag"])), "")), {})
		if outcome.has("ledger"):
			lines.append(RecorderLoop.local(outcome["ledger"]))
	return lines


func _process(delta: float) -> void:
	var at: Array[Vector2] = [CurlingSlip.CORNERS[0]]   # 檯燈的底座一直壓著左上角
	for weight in weights:
		if weight != holding:
			at.append(slip.to_local_flat(weight.position))
	if _palm:
		at.append(slip.to_local_flat(reach))
	if _choice == &"":   # 決定以後紙就在她手底下，不再捲
		slip.weigh(at)
	slip.step(minf(delta, 0.1))
	if not pressing or _blocked():
		_palm = false
		return
	_move_hand(delta)
	_palm = holding == null and _held_down() and (_palm or nearest() == null) and Rect2(-CurlingSlip.SIZE * 0.5, CurlingSlip.SIZE).grow(8.0).has_point(slip.to_local_flat(reach))
	if _confirmed():
		if holding == null:
			_pick_up(nearest())
		else:
			put_down()
	_clicked = false
	for weight in weights:
		weight.near = weight == nearest() and holding == null
	_place_hand(delta)
	_watch(delta)


## 抓著東西時手在它上面；空著的時候指尖就是 reach，按下去整隻手掌貼著紙。
func _place_hand(delta: float) -> void:
	_hand.pose = CounterHand.Pose.GRIP if holding != null else CounterHand.Pose.PRESS if _palm else CounterHand.Pose.OPEN
	var over := holding.position + Vector2(0.0, holding.box.position.y * 0.5) if holding != null else reach
	_hand.goal = _hand.goal.lerp(over, 1.0 - exp(-(30.0 if holding != null else 18.0) * delta))


func _move_hand(delta: float) -> void:
	super._move_hand(delta)
	if holding != null:
		var goal := (reach + _grip).clamp(REACH.position, REACH.end)
		holding.position = holding.position.lerp(goal, 1.0 - exp(-22.0 * delta))


func nearest() -> CounterWeight:
	var best: CounterWeight = null
	var close := GRAB_NEAR
	for weight in weights:
		var gap := weight.gap_to(reach)
		if gap < close:
			close = gap
			best = weight
	return best


func _pick_up(weight: CounterWeight) -> void:
	if weight == null:
		return
	holding = weight
	_grip = weight.position - reach
	weight.lift(true)
	_strip.move_child(weight, -1)
	_idle = 0.0
	Sfx.play(&"felt_slide", -16.0)
	_refresh_legend()


func put_down() -> void:
	var weight := holding
	holding = null
	weight.lift(false)
	# 靠近紙角就順手擺正，不用對到剛剛好。
	for i in 4:
		var corner := slip.position + CurlingSlip.CORNERS[i].rotated(slip.rotation)
		if weight.position.distance_to(corner) <= CurlingSlip.CORNER_REACH:
			weight.position = weight.position.lerp(corner - CurlingSlip.CORNERS[i].sign() * SEAT, 0.6)
			Sfx.play(&"foley_paper", -12.0)
			break
	weight.sound()
	_refresh_legend()


## 四個角都平了、字上面沒有東西，停一下才算看清楚。
func _watch(delta: float) -> void:
	_idle += delta
	_read = _read + delta if readable() and holding == null and not _palm else 0.0
	var hint := _idle > HINT_AFTER and holding == null and not readable()
	if hint and _hint.text == "":
		_hint.text = RecorderLoop.text(_spec, "hint")
	_hint.modulate.a = move_toward(_hint.modulate.a, 1.0 if hint else 0.0, delta * 3.0)
	if _read >= READ_SECONDS:
		_hint.modulate.a = 0.0
		_flattened.emit()


func readable() -> bool:
	if not slip.is_flat():
		return false
	for weight in weights:
		if Rect2(slip.to_local_flat(weight.position) + weight.box.position, weight.box.size).intersects(MARK_CORE):
			return false
	return true


func _refresh_legend() -> void:
	_legend.template = RecorderLoop.text(_spec, "put" if holding != null else "pick") if pressing else ""


class _Sheet:
	extends Control
	var paper: Texture2D
	var mark: Texture2D
	var title := ""
	var rows: Array[Array] = []
	## 印好的橫格，寫字的那三格下緣在紙高的哪裡。
	const ROW_FOOT: Array[float] = [0.481, 0.549, 0.617]

	func _draw() -> void:
		if paper != null:
			draw_texture_rect(paper, Rect2(Vector2.ZERO, size), false)
		var font := Typography.font(LedgerBook.HAND_FONT_ROLE)
		var printed := Color(0.24, 0.27, 0.33, 0.72)
		draw_string(font, Vector2(64, 236), title, HORIZONTAL_ALIGNMENT_CENTER, size.x - 128, 72, printed)
		for i in rows.size():   # 對著紙上印好的格子：左欄是項目，右欄用手寫
			var foot := size.y * ROW_FOOT[i] - 15.0
			draw_string(font, Vector2(72, foot), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, 158, 32, printed)
			var px := 44
			while px > 24 and font.get_string_size(rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > size.x - 312.0:
				px -= 2
			LedgerBook.handwrite(self, font, rows[i][1], Vector2(254, foot), px, Color(LedgerBook.INK, 0.88), i * 41)
		if mark != null:
			draw_texture_rect(mark, Rect2((MARK.position + CurlingSlip.SIZE * 0.5) * 4.0, MARK.size * 4.0), false)
