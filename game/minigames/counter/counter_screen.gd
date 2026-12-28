class_name CounterScreen
extends CanvasLayer
## 櫃台近看（NE-614）每一章共用的部分：凜彎下身、桌面升上來、手伸進來、左右滑、寫帳本、直起身。
## 當舖的桌面分三格——左邊帳本、中間看東西、右邊改裝的墊布與燈；每一章怎麼動手各寫一個子類別（slip_counter.gd、lunchbox_counter.gd）。
## 後面的地方照常在動，只有凜站定。

signal decided(choice: StringName)

enum Cell { LEDGER = -1, LOOK = 0, MODS = 1 }

const ART := "res://art/minigames/counter/"
const SHOP_ART := "res://art/minigames/appraisal/"
const VIEW := Vector2(640, 360)
const COUNTER_TOP := 66.0
const DIM := Color(0.86, 0.84, 0.84)
const LAMP_HEIGHT := 128.0
## 檯燈底座的中心在圖上的位置（0～1）。
const LAMP_BASE := Vector2(0.56, 0.9)
const BOOK := Vector2(320, 80)
## 夾在櫃台後緣的工作燈：夾子的開口在圖上的哪裡，下半截藏在桌緣後面。
const CLAMP := Vector2(465, 690)
const WORK_LAMP_AT := Vector2(550, 68)
const WORK_LAMP_SCALE := 0.17
## 看右邊那一格時抬頭一點，看得到整盞燈。
const LOOK_UP := 46.0
const BEND_SECONDS := 0.75
const SLIDE_SECONDS := 0.7
## 說話的時候桌面往上抬，字才不會被台詞框蓋住。
const TALK_RAISE := 104.0
const REACH := Rect2(24, 92, 592, 258)
const PAD_SPEED := 250.0
const HINT_AFTER := 5.0

## 寫一個字多久、一行最多多久；按住就寫快一點。
const LETTER_SECONDS := 0.34
const LINE_SECONDS := 7.0
const HURRY := 3.0
## 筆平常放在帳本的哪裡（帳本的座標）：右頁下面空著的地方。
const PEN_LIES := Vector2(470, 236)
const PEN_LEANS := 0.42

## 手在哪裡（畫面座標）；滑鼠、搖桿和方向鍵都是移動它。
var reach := Vector2(200, 250)
var pressing := false
var _spec: Dictionary
var _player: Player
var _view: Control
var _blur: ColorRect
var _strip: Node2D
var _book: _Book
var _shade: Control
## 不看帳本的時候，畫面下緣的暗底留多少（桌上有字要讀才需要）。
var _shade_rest := 0.0
var _hand: CounterHand
## 檯燈照亮桌面的哪裡。
var _lamp_at := Vector2(320, 150)
var _legend: KeyLegend
var _hint: Label
## 帳本寫了很多行時往上推多少，最後一行才看得到。
var _book_up := 0.0
var _mouse := Vector2.INF
var _clicked := false
var _choice := &""
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
## 選了哪一段就是哪個決定。
var _answers: Dictionary = {}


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
	_strip = Node2D.new()
	# 圖比畫面大好幾倍，縮小時細邊線才不會斷成一截一截。
	_strip.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_strip.position = Vector2(0, VIEW.y - COUNTER_TOP + 8.0)
	_view.add_child(_strip)
	_build_counter()
	_hand = CounterHand.new()
	_hand.goal = reach
	_hand.lamp = _lamp_at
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


## 這一章的桌面和東西。
func _build_counter() -> void:
	pass


## 這一章從頭到尾怎麼走。
func _run() -> void:
	_leave()


## 當舖的桌面：三格長桌、檯燈的光、帳本。
func _build_shop() -> void:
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


## 桌面圖的一塊鋪到畫面的哪裡。
func _sheet_of(art: Texture2D, from: Rect2, to: Rect2) -> void:
	var part := Sprite2D.new()
	part.texture = art
	part.region_enabled = true
	part.region_rect = from
	part.centered = false
	part.scale = to.size / from.size
	part.position = to.position
	part.modulate = DIM
	_strip.add_child(part)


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
	_lamp_at = base + Vector2(60, -20)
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


func _art(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	push_error("[CounterScreen] 讀不到 %s，這樣東西不畫" % path)
	return null


## 播完問題，等她選一個。answers：播了哪一段就是哪個決定。
func _decide(question: StringName, answers: Dictionary) -> void:
	_answers = answers
	Story.scene_finished.connect(_note_choice)
	await Story.play_and_wait(question, false)
	while _choice == &"" or Story.is_cinematic_active():
		await get_tree().process_frame
	Story.scene_finished.disconnect(_note_choice)


func _note_choice(scene: StringName) -> void:
	_choice = _answers.get(scene, _choice)


## 手跟著滑鼠、搖桿和方向鍵。
func _move_hand(delta: float) -> void:
	var mouse := _view.get_local_mouse_position()
	if _mouse.is_finite() and mouse.distance_to(_mouse) > 0.4:
		reach = mouse
	_mouse = mouse
	reach += Input.get_vector(&"ui_left", &"ui_right", &"ui_up", &"ui_down") * PAD_SPEED * delta
	reach = reach.clamp(REACH.position, REACH.end)


func _leave() -> void:
	_hold_player(false)
	decided.emit(_choice)
	queue_free()


func _hold_player(hold: bool) -> void:
	if is_instance_valid(_player):
		_player.set_avoidance_held(hold)
		_player.set_noncombat_room(hold)
		_player.cart_drive = 0.0 if hold else NAN   # 俯身看著的時候，旁邊的東西不跳提示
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
	tween.tween_property(_strip, "position", Vector2(-float(cell) * VIEW.x, LOOK_UP if cell == Cell.MODS else -_book_up if cell == Cell.LEDGER else 0.0), SLIDE_SECONDS)
	tween.tween_property(_shade, "modulate:a", 1.0 if cell == Cell.LEDGER else _shade_rest, SLIDE_SECONDS)
	await tween.finished


## 拿起筆，把最後一行寫完，再把筆放回去。
func _write_line() -> void:
	var seconds := minf(LINE_SECONDS, LETTER_SECONDS * _book.lines[-1].length())
	await _set_pen(_book.lines[-1])
	while _book.written < 1.0:
		if not _blocked():
			_book.written = minf(1.0, _book.written + get_process_delta_time() / seconds * (HURRY if _held_down() else 1.0))
		await get_tree().process_frame
	await _lift_pen()


## 從帳本上拿起筆，筆尖停在下一個字要寫的地方。
func _set_pen(text: String) -> void:
	if _hand.pen_on == null:
		_hand.lay_pen(_strip, _book.position + PEN_LIES, PEN_LEANS)
	_book.pen = PenInk.new()
	_book.add_child(_book.pen)
	await _book.pen.learn(text)
	await _hand.take_pen(_pen_at())
	_book.inked.connect(_follow_pen)
	Sfx.play(&"foley_paper", -14.0)


## 最後一筆提起來，停一下再把筆放回去。
func _lift_pen() -> void:
	_book.inked.disconnect(_follow_pen)
	_book.pen.queue_free()
	_book.pen = null
	var up := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	up.tween_property(_hand, "goal", Vector2(7, -15), 0.28).as_relative()
	up.tween_property(_hand, "height", 0.6, 0.28)
	await up.finished
	await _hand.leave_pen()


## 墨水先畫到哪裡，筆尖就在哪裡：手指伸縮帶著筆走，手腕慢慢往右跟。
func _follow_pen() -> void:
	_hand.reach_to(_pen_at())


## 筆尖寫到哪裡（畫面座標）。
func _pen_at() -> Vector2:
	return _strip.position + _book.position + _book.tip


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


func _blocked() -> bool:
	return get_tree().paused or GameplayLock.is_locked()


func _confirmed() -> bool:
	return not _blocked() and (_clicked or Input.is_action_just_pressed(&"ui_accept") or Input.is_action_just_pressed(&"interact"))


func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		_clicked = true


func _held_down() -> bool:
	return Input.is_action_pressed(&"ui_accept") or Input.is_action_pressed(&"interact") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func _exit_tree() -> void:
	Input.mouse_mode = _mouse_mode
	if is_instance_valid(_player):
		_player.set_avoidance_held(false)
		_player.set_noncombat_room(false)
		_player.cart_drive = NAN
	get_tree().set_group(Hud.GROUP, &"visible", true)


class _Book:
	extends Node2D
	signal inked
	var heading := ""
	var payer := ""
	var lines := PackedStringArray()
	var old := 0
	## 每一行是誰付的（空字串就空著）；最後一格寫到哪裡。
	var payers := PackedStringArray()
	var paid := 1.0:
		set(value):
			paid = value
			queue_redraw()
	## 從第幾行開始是凜的字。
	var hers := 99
	## 筆尖在哪裡；正在寫的字怎麼走筆。
	var tip := Vector2.ZERO
	var pen: PenInk
	## 最新那一行寫到哪裡。
	var written := 0.0:
		set(value):
			written = value
			queue_redraw()

	func _draw() -> void:
		tip = LedgerBook.draw(self, BOOK, 1.0, heading, lines, func(i: int) -> float: return 1.0 if i < old else written, payer, payers, paid, hers, pen)
		inked.emit()
