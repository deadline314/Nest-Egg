class_name SlipCounter
extends CounterScreen
## 第二章在櫃台上看單子（NE-614）：折了三年的單子一鬆手就捲回去，拿桌上的茶杯、印章、鈴壓住紙角；字整個露出來才開口，決定完在帳本上寫一行。
## 沒有失敗：放錯再拿起來就好。文字與位置在 data/owned_things/ch2_slip.json。

## 手的動作走到哪裡：空著、伸過去夾、拿著、放下、鬆開。
enum Step { FREE, GRAB, CARRY, LOWER, LET_GO }

const SLIP_AT := Vector2(327, 201)
const SLIP_TILT := 0.022
const GRAB_NEAR := 40.0
## 壓在角上時往紙裡面收多少（紙的座標），看得出是壓著紙。
const SEAT := 7.0
## 手指張著伸到東西旁邊、合起來、放下、按著、鬆開各多久。
const REACH_SECONDS := 0.15
const CLOSE_SECONDS := 0.09
const LOWER_SECONDS := 0.16
const PRESS_SECONDS := 0.12
const LET_GO_SECONDS := 0.16
## 合起來時比東西再緊一點；伸過去時比東西再張開一點。
const SQUEEZE := 0.05
const ROOM := 0.35
## 手還在動（每秒幾像素）就放開：紙會把輕的東西推開。
const HASTY := 170.0
const SHOVE := Vector2(20, 11)
const READ_SECONDS := 0.9
## 寫一個字多久；手掌貼著紙，寫兩個字才往右移一次。
const LETTER_SECONDS := 0.21
const LETTER_WIDE := 11.0
const LETTERS_PER_REST := 2
## 筆尖到手掌靠著紙的那一點多遠。
const HEEL := 78.0
## 一個字怎麼走筆（字格 0～1，左下是原點）：每兩點一筆，中間提起來。
## 要明寫 PackedVector2Array：寫成 const 讓引擎自動轉的話，讀到的第一個數字偶爾是垃圾值，手會飛走一格。
static var _strokes: Array[PackedVector2Array] = [
	PackedVector2Array([Vector2(.1, -.7), Vector2(.85, -.78), Vector2(.48, -.95), Vector2(.42, -.05), Vector2(.2, -.3), Vector2(.9, -.1)]),
	PackedVector2Array([Vector2(.25, -.95), Vector2(.15, -.1), Vector2(.3, -.8), Vector2(.85, -.05), Vector2(.35, -.45), Vector2(.75, -.45)]),
	PackedVector2Array([Vector2(.5, -1.0), Vector2(.1, -.55), Vector2(.15, -.5), Vector2(.9, -.55), Vector2(.55, -.5), Vector2(.5, .02)])]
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
var _step := Step.FREE
var _step_time := 0.0
## 手移動得多快（畫面像素／秒）。
var _pace := 0.0
var _was := Vector2.ZERO
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _corner := -1
var _hasty := false
var _sheet: _Sheet
var _print: SubViewport
var _heel := 0.0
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
	slip.tilt = SLIP_TILT
	slip.back = _art(ART + "slip_back.png")
	_print_sheet()
	_develop()
	slip.sprang.connect(func(_corner: int) -> void: Sfx.play(&"foley_paper", -9.0))
	_strip.add_child(slip)
	_add_lamp(corner_at(0) + Vector2(-3, 1))
	for entry: Dictionary in _spec["weights"]:
		var weight := CounterWeight.new()
		weight.setup(_art(entry["art"]), entry)
		weight.position = Vector2(entry["at"][0], entry["at"][1])
		_strip.add_child(weight)
		weights.append(weight)


## 紙角在桌面上的哪裡。
func corner_at(corner: int, inward := 0.0) -> Vector2:
	var at := CurlingSlip.CORNERS[corner]
	return slip.position + slip.on_table(at - at.sign() * inward)


## 紙的正面印一次就好：底紙、印的格線與手寫的字、那個大字。
func _print_sheet() -> void:
	_print = SubViewport.new()
	_print.transparent_bg = true
	_print.render_target_update_mode = SubViewport.UPDATE_ONCE
	_print.size = Vector2i(CurlingSlip.SIZE * 4.0)
	_sheet = _Sheet.new()
	_sheet.paper = _art(ART + "slip_front.png")
	_sheet.mark = _art(ART + "paid_%s.png" % Story.language)
	_sheet.title = RecorderLoop.local(_spec["slip"]["title"])
	for row: Dictionary in _spec["slip"]["rows"]:
		_sheet.rows.append([RecorderLoop.local(row["label"]), RecorderLoop.local(row["value"])])
	_sheet.size = CurlingSlip.SIZE * 4.0
	_print.add_child(_sheet)
	add_child(_print)


## 印好以後做成縮小也不會有鋸齒的圖。
func _develop() -> void:
	_print.render_target_update_mode = SubViewport.UPDATE_ONCE
	slip.front = _print.get_texture() if slip.front == null else slip.front
	await RenderingServer.frame_post_draw
	var image := _print.get_texture().get_image()
	if image != null and not image.is_empty():
		image.generate_mipmaps()
		slip.front = ImageTexture.create_from_image(image)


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
	for weight in weights:
		weight.rattle()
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
	var letters := _book.lines[-1].length()
	_hand.pose = CounterHand.Pose.WRITE
	_hand.height = 0.06
	_hand.goal = _pen_at()
	_heel = _hand.goal.x + LETTER_WIDE
	await _hand.come(true)
	Sfx.play(&"foley_paper", -14.0)
	var tween := create_tween()
	tween.tween_method(_scribe.bind(letters), 0.0, 1.0, LETTER_SECONDS * letters * (0.5 if letters > 24 else 1.0))
	await tween.finished
	_book.written = 1.0
	# 最後一筆提起來，停一下再收手。
	var up := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	up.tween_property(_hand, "goal", Vector2(7, -15), 0.28).as_relative()
	up.tween_property(_hand, "height", 0.6, 0.28)
	up.tween_property(_hand, "flex", 0.5, 0.28)
	await up.finished
	await get_tree().create_timer(0.18).timeout
	await _hand.come(false)


## 筆尖照著筆畫走：上下靠手指伸縮，左右靠手掌貼著紙轉；寫兩個字手掌才往右移。
func _scribe(part: float, letters: int) -> void:
	_book.written = part
	var at := minf(part * letters, letters - 0.001)
	var letter := floori(at)
	var strokes := _strokes[letter * 7 % _strokes.size()]
	var along := (at - letter) * (strokes.size() - 1)
	var point := floori(along)
	var stroke := strokes[point].lerp(strokes[point + 1], smoothstep(0.0, 1.0, along - point))
	var lifted := sin((along - point) * PI) if point % 2 == 1 else 0.0
	var nib := _pen_at() + Vector2((stroke.x - 1.0) * LETTER_WIDE, stroke.y * LETTER_WIDE * 0.85 - lifted * 1.6)
	var rest := _pen_at().x + (LETTERS_PER_REST * 0.5 - letter % LETTERS_PER_REST - 1.0) * LETTER_WIDE
	_heel = lerpf(_heel, rest, 1.0 - exp(-15.0 * get_process_delta_time()))
	_hand.goal = nib
	_hand.twist = clampf((nib.x - _heel) / HEEL, -0.3, 0.3)
	_hand.flex = -stroke.y * 2.0 - 1.0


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
		weight.scale = Vector2.ONE * (1.0 - (weight.position.y - SLIP_AT.y) / CurlingSlip.VANISH.y)
		if weight != holding or _step == Step.LOWER:   # 往下放的時候就把紙角一起帶下去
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
	_palm = _step == Step.FREE and _held_down() and (_palm or nearest() == null) and Rect2(-CurlingSlip.SIZE * 0.5, CurlingSlip.SIZE).grow(8.0).has_point(slip.to_local_flat(reach))
	if _confirmed():
		if _step == Step.FREE:
			_pick_up(nearest())
		elif _step == Step.CARRY:
			put_down()
	_clicked = false
	_go_on(delta)
	for weight in weights:
		weight.near = weight == nearest() and _step == Step.FREE
	_place_hand(delta)
	_watch(delta)


## 夾起來和放下去的每一段。
func _go_on(delta: float) -> void:
	_step_time += delta
	match _step:
		Step.GRAB:
			if _step_time > REACH_SECONDS + CLOSE_SECONDS:
				_grip = holding.position - reach
				holding.lift(true)
				Sfx.play(&"felt_slide", -16.0)
				_turn_to(Step.CARRY)
				_refresh_legend()
		Step.LOWER:
			holding.position = _from.lerp(_to, smoothstep(0.0, 1.0, _step_time / LOWER_SECONDS))
			if _step_time > LOWER_SECONDS:
				_land()
		Step.LET_GO:
			if _step_time > (0.0 if _hasty else PRESS_SECONDS) + LET_GO_SECONDS:
				_hand.follows = null
				_turn_to(Step.FREE)
				_refresh_legend()


func _turn_to(step: Step) -> void:
	_step = step
	_step_time = 0.0


## 空著的時候指尖就是 reach；快碰到東西時換成捏的手，手指張得比東西開一點，越近合得越攏。按下去整隻手掌貼著紙。
func _place_hand(delta: float) -> void:
	var weight := _hand.follows if _hand.follows != null else nearest()
	if weight == null:
		_hand.pose = CounterHand.Pose.PRESS if _palm else CounterHand.Pose.OPEN
		_hand.height = lerpf(_hand.height, 0.0 if _palm else 0.4, 1.0 - exp(-14.0 * delta))
	else:
		_hand.pose = CounterHand.Pose.PINCH
		var held := _step == Step.CARRY or _step == Step.LOWER or _step == Step.GRAB and _step_time > REACH_SECONDS or _step == Step.LET_GO and not _hasty and _step_time < PRESS_SECONDS
		_hand.spread = weight.spread + (-SQUEEZE if held else ROOM + (0.3 * weight.gap_to(reach) / GRAB_NEAR if _step == Step.FREE else 0.0))
		_hand.height = lerpf(_hand.height, 0.9 if _step == Step.CARRY else 0.3, 1.0 - exp(-14.0 * delta))
	if _hand.follows == null:
		_hand.goal = _hand.goal.lerp(reach, 1.0 - exp(-18.0 * delta))


func _move_hand(delta: float) -> void:
	super._move_hand(delta)
	_pace = lerpf(_pace, reach.distance_to(_was) / maxf(delta, 0.001), 1.0 - exp(-20.0 * delta))
	_was = reach
	if _step == Step.CARRY:
		var goal := (reach + _grip).clamp(REACH.position, REACH.end)
		holding.position = holding.position.lerp(goal, 1.0 - exp(-lerpf(20.0, 12.0, holding.heft) * delta))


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
	_hand.follows = weight
	_strip.move_child(weight, -1)
	_idle = 0.0
	weight.settle(0.0)
	_turn_to(Step.GRAB)


func put_down() -> void:
	_hasty = _pace > HASTY
	_from = holding.position
	_to = _from
	_corner = -1
	# 靠近紙角就順手擺正，不用對到剛剛好。
	for i in 4:
		if holding.position.distance_to(corner_at(i)) <= CurlingSlip.CORNER_REACH:
			_corner = i
			_to = _from.lerp(corner_at(i, SEAT), 0.75)
	holding.settle(signf(CurlingSlip.CORNERS[_corner].x) if _corner >= 0 else 0.0)
	holding.lift(false)
	_turn_to(Step.LOWER)


## 碰到桌面：紙角彈一下再平，茶晃出一圈水漬；手放得太快，輕的東西被紙推開一點。
func _land() -> void:
	var weight := holding
	holding = null
	weight.position = _to
	weight.land()
	if _corner >= 0:
		Sfx.play(&"foley_paper", -12.0)
		slip.knock(_corner, 1.0 if _hasty else 0.3)
		if _hasty:
			weight.shove(-CurlingSlip.CORNERS[_corner].sign() * SHOVE * (1.0 - weight.heft))
	if weight.wet:
		_stain(slip.to_local_flat(weight.position))
	_turn_to(Step.LET_GO)


func _stain(at: Vector2) -> void:
	if absf(at.x) > CurlingSlip.SIZE.x * 0.5 + 12.0 or absf(at.y) > CurlingSlip.SIZE.y * 0.5 + 12.0:
		return
	_sheet.rings.append(at)
	_sheet.queue_redraw()
	_develop()


## 四個角都平了、字上面沒有東西，停一下才算看清楚。
func _watch(delta: float) -> void:
	_idle += delta
	_read = _read + delta if readable() and _step == Step.FREE and not _palm else 0.0
	var hint := _idle > HINT_AFTER and _step == Step.FREE and not readable()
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
		var covers := weight.transform * weight.box
		if Rect2(slip.to_local_flat(covers.position), Vector2.ZERO).expand(slip.to_local_flat(covers.end)).intersects(MARK_CORE):
			return false
	return true


func _refresh_legend() -> void:
	_legend.template = RecorderLoop.text(_spec, "put" if _step == Step.CARRY else "pick") if pressing else ""


class _Sheet:
	extends Control
	var paper: Texture2D
	var mark: Texture2D
	var title := ""
	var rows: Array[Array] = []
	## 茶杯壓過的地方（紙的座標）：一圈水漬。
	var rings: Array[Vector2] = []
	const RING := 14.5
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
		for i in rings.size():
			_draw_ring((rings[i] + CurlingSlip.SIZE * 0.5) * 4.0, i * 53)

	## 水漬：一圈深淺不一的茶色，有一段幾乎斷掉，旁邊一兩滴。
	func _draw_ring(at: Vector2, seed: int) -> void:
		var reach := RING * 4.0
		for i in 72:
			var a := TAU * i / 72.0
			var wet := 0.35 + 0.65 * absf(sin(a * 1.5 + seed)) * (0.7 + 0.6 * LedgerBook.hash_of(seed + i / 5, 3.0))
			var out := reach + sin(a * 3.0 + seed) * 1.6
			var step := TAU / 72.0
			draw_line(at + Vector2.from_angle(a) * out, at + Vector2.from_angle(a + step) * out, Color(0.33, 0.17, 0.06, 0.34 * wet), 5.0 + 3.0 * wet)
			draw_line(at + Vector2.from_angle(a) * (out + 3.0), at + Vector2.from_angle(a + step) * (out + 3.0), Color(0.25, 0.11, 0.03, 0.4 * wet), 1.6)
		draw_circle(at, reach - 4.0, Color(0.4, 0.22, 0.08, 0.07))
		draw_circle(at + Vector2(reach + 15.0, -9.0), 3.6, Color(0.3, 0.15, 0.05, 0.34))
		draw_circle(at + Vector2(reach + 7.0, -21.0), 2.2, Color(0.3, 0.15, 0.05, 0.3))
