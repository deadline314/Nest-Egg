class_name CounterScreen
extends CanvasLayer
## 當舖櫃台近看（NE-614）：凜彎下身看桌面。一條桌面分三格——左邊帳本、中間看東西、右邊改裝的墊布與燈——同一個鏡頭左右滑。
## 第二章：折了三年的單子一鬆手就捲回去，拿桌上的茶杯、印章、鈴壓住紙角；字整個露出來才開口，決定完在帳本上寫一行。
## 後面的店照常在動，只有凜站定。沒有失敗：放錯再拿起來就好。文字與位置在 data/owned_things/ch2_slip.json。

signal decided(choice: StringName)

enum Cell { LEDGER = -1, LOOK = 0, MODS = 1 }

const ART := "res://art/minigames/counter/"
const SHOP_ART := "res://art/minigames/appraisal/"
const VIEW := Vector2(640, 360)
const COUNTER_TOP := 66.0
const SLIP_AT := Vector2(334, 226)
const SLIP_TILT := 0.022
const DIM := Color(0.86, 0.84, 0.84)
const LAMP_HEIGHT := 128.0
## 檯燈底座的中心在圖上的位置（0～1）。
const LAMP_BASE := Vector2(0.56, 0.9)
const BOOK := Vector2(320, 80)
## 夾在櫃台後緣的工作燈：夾子的開口在圖上的哪裡，下半截藏在桌緣後面。
const CLAMP := Vector2(465, 690)
const WORK_LAMP_AT := Vector2(460, 68)
const WORK_LAMP_SCALE := 0.17
## 看右邊那一格時抬頭一點，看得到整盞燈。
const LOOK_UP := 46.0
const BEND_SECONDS := 0.75
const SLIDE_SECONDS := 0.7
## 說話的時候桌面往上抬，字才不會被台詞框蓋住。
const TALK_RAISE := 104.0
const REACH := Rect2(24, 92, 592, 258)
const PAD_SPEED := 250.0
const GRAB_NEAR := 44.0
## 壓在角上時往紙裡面收多少，看得出是壓著紙。
const SEAT := 9.0
const READ_SECONDS := 0.9
const HINT_AFTER := 5.0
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
## 手在哪裡（畫面座標）；滑鼠、搖桿和方向鍵都是移動它。
var reach := Vector2(200, 250)
var holding: CounterWeight
var pressing := false
var _spec: Dictionary
var _player: Player
var _view: Control
var _blur: ColorRect
var _strip: Node2D
var _book: _Book
var _shade: Control
var _hand: CounterHand
## 手掌正按在紙上（按住確認鍵）：放開紙又會捲起來。
var _palm := false
var _legend: KeyLegend
var _hint: Label
var _mouse := Vector2.INF
var _clicked := false
var _grip := Vector2.ZERO
var _read := 0.0
var _idle := 0.0
var _choice := &""
var _mouse_mode := Input.MOUSE_MODE_VISIBLE

signal _flattened


static func scene_ids() -> PackedStringArray:
	return PackedStringArray([LOOK, CHOICE] + CHOICES.keys())


func configure(spec: Dictionary, player: Player) -> void:
	_spec = spec
	_player = player


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = UiLayers.COUNTER
	add_to_group(UiLayers.COVER_GROUP)
	_mouse_mode = Input.mouse_mode
	_view = Control.new()
	_view.theme = UiKit.theme()
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.fill_parent(_view)
	add_child(_view)
	_blur = ColorRect.new()
	_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.fill_parent(_blur)
	var glass := ShaderMaterial.new()
	glass.shader = preload("res://game/minigames/counter/counter_blur.gdshader")
	glass.set_shader_parameter(&"amount", 0.0)
	_blur.material = glass
	_view.add_child(_blur)
	_build_counter()
	_hand = CounterHand.new()
	_hand.goal = reach
	_view.add_child(_hand)
	_shade = Control.new()
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.modulate.a = 0.0
	_shade.draw.connect(func() -> void: LedgerBook.shade(_shade, 1.0))
	_view.add_child(_shade)
	_legend = KeyLegend.new()
	_legend.position = Vector2(24, 336)
	_view.add_child(_legend)
	_hint = UiKit.styled("", &"body")
	_hint.position = Vector2(448, 306)
	_hint.size = Vector2(176, 24)
	_hint.modulate.a = 0.0
	_view.add_child(_hint)
	_run()


func _build_counter() -> void:
	_strip = Node2D.new()
	_strip.position = Vector2(0, VIEW.y - COUNTER_TOP + 8.0)
	_view.add_child(_strip)
	var top := Sprite2D.new()
	top.texture = _art(ART + "counter_long.webp")
	top.centered = false
	top.position = Vector2(-VIEW.x, COUNTER_TOP)
	if top.texture != null:
		top.scale = Vector2(VIEW.x * 3.0, VIEW.y - COUNTER_TOP + 4.0) / top.texture.get_size()
	top.modulate = DIM
	_add_work_lamp()   # 先放，夾子的下半截才會在桌緣後面
	_strip.add_child(top)
	_extend(top)
	_add_pool(Vector2(320, 190), Vector2(620, 360), 0.05)
	_add_pool(Vector2(VIEW.x + 390, 176), Vector2(460, 270), 0.1)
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
	_book = _Book.new()
	_book.position.x = -VIEW.x
	_strip.add_child(_book)


## 桌面往上抬的時候，下緣還要有木頭：拿左格沒有墊子的那一段倒過來接。
func _extend(top: Sprite2D) -> void:
	if top.texture == null:
		return
	var size := top.texture.get_size()
	for cell in 3:
		var more := Sprite2D.new()
		more.texture = top.texture
		more.region_enabled = true
		more.region_rect = Rect2(0, size.y * 0.55, size.x / 3.0, size.y * 0.45)
		more.flip_v = true
		more.flip_h = cell == 1
		more.centered = false
		more.scale = top.scale
		more.modulate = DIM
		more.position = Vector2(VIEW.x * (cell - 1), COUNTER_TOP + size.y * top.scale.y)
		_strip.add_child(more)


func _add_pool(at: Vector2, size: Vector2, strength: float) -> void:
	var pool := Sprite2D.new()
	pool.texture = LightKit.soft_texture()
	pool.scale = size / pool.texture.get_size()
	pool.position = at
	pool.material = LightKit.additive_emissive_material()
	pool.modulate = Color(1.0, 0.78, 0.46, strength)
	_strip.add_child(pool)


func _add_lamp(base: Vector2) -> void:
	var lamp := Sprite2D.new()
	lamp.texture = _art(SHOP_ART + "lamp.png")
	if lamp.texture == null:
		return
	lamp.centered = false
	lamp.scale = Vector2.ONE * LAMP_HEIGHT / lamp.texture.get_height()
	lamp.position = base - LAMP_BASE * lamp.texture.get_size() * lamp.scale
	_strip.add_child(lamp)


func _add_work_lamp() -> void:
	var lamp := Sprite2D.new()
	lamp.texture = _art(ART + "work_lamp_on.png")
	lamp.centered = false
	lamp.offset = -CLAMP
	lamp.scale = Vector2.ONE * WORK_LAMP_SCALE
	lamp.position = Vector2(VIEW.x, 0) + WORK_LAMP_AT
	lamp.modulate = DIM
	_strip.add_child(lamp)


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


func _art(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	push_error("[CounterScreen] 讀不到 %s，這樣東西不畫" % path)
	return null


# ---------------------------------------------------------------------------
# 一段一段走：彎身、壓平、念、決定、寫帳本、直起身
# ---------------------------------------------------------------------------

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
	Story.scene_finished.connect(_note_choice)
	await Story.play_and_wait(CHOICE, false)
	while _choice == &"" or Story.is_cinematic_active():
		await get_tree().process_frame
	Story.scene_finished.disconnect(_note_choice)
	await _raise(0.0)
	await _take_slip()
	await _write_down()
	await _browse()
	await _bend(0.0)
	_leave()


func _leave() -> void:
	_hold_player(false)
	decided.emit(_choice)
	queue_free()


func _note_choice(scene: StringName) -> void:
	_choice = CHOICES.get(scene, _choice)


func _hold_player(hold: bool) -> void:
	if is_instance_valid(_player):
		_player.set_avoidance_held(hold)
		_player.set_noncombat_room(hold)
	if is_inside_tree():
		get_tree().set_group(Hud.GROUP, &"visible", not hold)


func _bend(down: float) -> void:
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_blur.material, "shader_parameter/amount", down, BEND_SECONDS)
	tween.tween_property(_strip, "position:y", 0.0 if down > 0.5 else VIEW.y - COUNTER_TOP + 8.0, BEND_SECONDS)
	await tween.finished


func _raise(by: float) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_strip, "position:y", -by, 0.5)
	await tween.finished


## 鏡頭滑到哪一格。
func slide_to(cell: int) -> void:
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_strip, "position", Vector2(-float(cell) * VIEW.x, LOOK_UP if cell == Cell.MODS else 0.0), SLIDE_SECONDS)
	tween.tween_property(_shade, "modulate:a", 1.0 if cell == Cell.LEDGER else 0.0, SLIDE_SECONDS)
	await tween.finished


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


## 寫完以後可以左右看看，再闔上帳本。
func _browse() -> void:
	var cell: int = Cell.LEDGER
	_legend.template = RecorderLoop.text(_spec, "browse")
	await get_tree().process_frame
	while not _confirmed():
		var turn := int(Input.is_action_just_pressed(&"ui_right")) - int(Input.is_action_just_pressed(&"ui_left"))
		if turn != 0 and not _blocked() and clampi(cell + turn, Cell.LEDGER, Cell.MODS) != cell:
			cell += turn
			Sfx.play(&"felt_slide", -18.0)
			await slide_to(cell)
		_clicked = false
		await get_tree().process_frame
	_legend.template = ""


# ---------------------------------------------------------------------------
# 手：拿起來、放下去
# ---------------------------------------------------------------------------

func _blocked() -> bool:
	return get_tree().paused or GameplayLock.is_locked()


func _confirmed() -> bool:
	return not _blocked() and (_clicked or Input.is_action_just_pressed(&"ui_accept") or Input.is_action_just_pressed(&"interact"))


func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		_clicked = true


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


func _held_down() -> bool:
	return Input.is_action_pressed(&"ui_accept") or Input.is_action_pressed(&"interact") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func _move_hand(delta: float) -> void:
	var mouse := _view.get_local_mouse_position()
	if _mouse.is_finite() and mouse.distance_to(_mouse) > 0.4:
		reach = mouse
	_mouse = mouse
	reach += Input.get_vector(&"ui_left", &"ui_right", &"ui_up", &"ui_down") * PAD_SPEED * delta
	reach = reach.clamp(REACH.position, REACH.end)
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


func _exit_tree() -> void:
	Input.mouse_mode = _mouse_mode
	if is_instance_valid(_player):
		_player.set_avoidance_held(false)
		_player.set_noncombat_room(false)
	get_tree().set_group(Hud.GROUP, &"visible", true)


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


class _Book:
	extends Node2D
	var heading := ""
	var payer := ""
	var lines := PackedStringArray()
	var old := 0
	## 筆尖在哪裡。
	var tip := Vector2.ZERO
	## 最新那一行寫到哪裡。
	var written := 0.0:
		set(value):
			written = value
			queue_redraw()

	func _draw() -> void:
		tip = LedgerBook.draw(self, BOOK, 1.0, heading, lines, func(i: int) -> float: return 1.0 if i < old else written, payer)
