class_name WardListCounter
extends CounterScreen
## 第四章在安全臺的工作檯上看病房的寄放清單（NE-614）：字被擦掉了，用鉛筆的側面在紙上塗，寫過的地方留白浮出來。
## 筆有在動才會留下鉛筆灰，塗到哪裡看得到哪裡；沒有計時也沒有進度條，四格都讀得到就放下筆。
## 每一格寫什麼、擦得多乾淨在 data/owned_things/ch4_ward_list.json。

const LOOK := &"ch4_t_list_look"
const CHOICE := &"ch4_t_list_choice"
## 投進回收櫃要走過去投，這裡只決定：問完沒有接著說話就是「投」。
const CHOICES: Dictionary[StringName, StringName] = {CHOICE: &"sell", &"ch4_t_list_return": &"return", &"ch4_t_list_keep": &"keep"}

const BOARD_WIDE := 208.0
const BOARD_AT := Vector2(326, 72)
## 表格在夾板圖上的位置（0～1）：五條橫線、左右兩邊。
const RULES: Array[float] = [0.1472, 0.3268, 0.5087, 0.6843, 0.8724]
const SIDES := Vector2(0.108, 0.892)
## 字和鉛筆灰畫得比畫面細幾倍。
const FINE := 3.0
## 筆芯側面碰到紙的那一條：多長、多寬、斜幾度。
const LEAD := Vector2(19.0, 8.0)
const LEAD_TILT := 0.2
const STEP := 2.2
## 同一個地方被筆芯掃過一趟，一共留下多深。
const DEPTH := 1.5
## 一格一格數塗過了沒有；字的範圍裡塗了這麼多就讀得到。
const CELL_SIZE := 5.0
const READ_AT := 0.7
## 塗多快（每秒幾像素）聲音到頂；停下來或筆提起來就沒有聲音。
const RUB_FAST := 620.0
const RUB_DB := -3.0
const LIFTED := 0.16

## 每一格讀到了沒有。
var read_rows := PackedByteArray()
var _board: Node2D
var _paper := Rect2()
var _marks: _Marks
var _letters: SubViewport
var _cells: Dictionary[Vector2i, bool] = {}
## 每一格的字佔了哪些小格。
var _needs: Array[Array] = []
var _tip := Vector2.INF
var _travel := 0.0
var _rub := 0.0          ## 現在塗得多快：0 停著，1 最快
var _scratch: AudioStreamPlayer
var _idle := 0.0

signal _uncovered


static func scene_ids() -> PackedStringArray:
	return PackedStringArray([LOOK] + CHOICES.keys())


func _build_counter() -> void:
	var top := _art(ART + "factory_bench_top.webp")
	if top != null:
		var size := top.get_size()
		_sheet_of(top, Rect2(Vector2.ZERO, size), Rect2(0.0, COUNTER_TOP, VIEW.x, VIEW.y - COUNTER_TOP + 4.0))
		_sheet_of(top, Rect2(0.0, size.y - 12.0, size.x, 6.0), Rect2(0.0, VIEW.y + 3.0, VIEW.x, TALK_RAISE + 20.0))
	_scratch = _scratch_loop()
	add_child(_scratch)
	_board = Node2D.new()
	_board.position = BOARD_AT
	var art := _art(ART + "ward_list.png")
	var board := Vector2(BOARD_WIDE, BOARD_WIDE * 1.33)
	if art != null:
		board.y = BOARD_WIDE * art.get_height() / art.get_width()
		for step in 5:   # 夾板的影子往右下落，越遠越淡
			_add_board(art, Vector2(1.2, 1.5) * (step + 1), Color(0.01, 0.02, 0.03, 0.2))
		_add_board(art, Vector2.ZERO, DIM)
	_strip.add_child(_board)
	_paper = Rect2(board.x * (SIDES.x - 0.5), board.y * RULES[0], board.x * (SIDES.y - SIDES.x), board.y * (RULES[-1] - RULES[0]))
	_write_rows()
	_marks = _Marks.new()
	_add_viewport(_marks, SubViewport.CLEAR_MODE_ONCE, SubViewport.UPDATE_ALWAYS)
	var sheet := Polygon2D.new()
	sheet.polygon = PackedVector2Array([_paper.position, Vector2(_paper.end.x, _paper.position.y), _paper.end, Vector2(_paper.position.x, _paper.end.y)])
	sheet.uv = PackedVector2Array([Vector2.ZERO, Vector2(1, 0), Vector2.ONE, Vector2(0, 1)])
	sheet.texture = PlaceholderTexture2D.new()   # 沒有圖的話座標不會送進著色器
	var rubbing := ShaderMaterial.new()
	rubbing.shader = preload("res://game/minigames/counter/rubbing.gdshader")
	rubbing.set_shader_parameter(&"letters", _letters.get_texture())
	rubbing.set_shader_parameter(&"marks", (_marks.get_parent() as SubViewport).get_texture())
	rubbing.set_shader_parameter(&"size", _paper.size)
	sheet.material = rubbing
	_board.add_child(sheet)


func _scratch_loop() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = Sfx.BUS
	var variants := Sfx.bank().variants(&"pencil_rub")
	if variants.is_empty():
		AudioData.report("ward_list_rub", "[WardListCounter] 音效庫沒有「pencil_rub」，塗的時候沒有聲音")
		return player
	player.stream = variants[0]
	if &"loop" in player.stream:
		player.stream = player.stream.duplicate()
		player.stream.set(&"loop", true)
	return player


func _add_board(art: Texture2D, off: Vector2, tint: Color) -> void:
	var part := Sprite2D.new()
	part.texture = art
	part.centered = false
	part.scale = Vector2.ONE * BOARD_WIDE / art.get_width()
	part.position = off - Vector2(BOARD_WIDE * 0.5, 0.0)
	part.modulate = tint
	_board.add_child(part)


func _add_viewport(what: Node2D, clear: SubViewport.ClearMode, update: SubViewport.UpdateMode) -> SubViewport:
	var view := SubViewport.new()
	view.transparent_bg = false
	view.size = Vector2i((_paper.size * FINE).ceil())
	view.render_target_clear_mode = clear
	view.render_target_update_mode = update
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = view.size
	what.scale = Vector2.ONE * FINE
	if update == SubViewport.UPDATE_ONCE:
		view.add_child(black)
	else:
		black.free()   # 塗過的要留著，底色只在第一次清
	view.add_child(what)
	add_child(view)
	return view


## 每一格的字印成一張形狀圖，順便記下字佔了哪些地方。
func _write_rows() -> void:
	var writing := _Writing.new()
	for i in RULES.size() - 1:
		var row: Dictionary = _spec["rows"][i]
		var top := (RULES[i] - RULES[0]) / (RULES[-1] - RULES[0]) * _paper.size.y
		var bottom := (RULES[i + 1] - RULES[0]) / (RULES[-1] - RULES[0]) * _paper.size.y
		writing.rows.append({"lines": RecorderLoop.local(row["text"]).split("\n"), "box": Rect2(0.0, top, _paper.size.x, bottom - top), "ink": float(row["left"])})
	writing.measure()
	for whole: Rect2 in writing.boxes:
		var box := whole.grow_individual(0.0, -4.0, 6.0, -4.0)   # 字的上下緣沒塗滿也讀得出來；最後一個字要塗過頭才看得完整
		var cells: Array[Vector2i] = []
		for x in range(floori(box.position.x / CELL_SIZE), ceili(box.end.x / CELL_SIZE)):
			for y in range(floori(box.position.y / CELL_SIZE), ceili(box.end.y / CELL_SIZE)):
				cells.append(Vector2i(x, y))
		_needs.append(cells)
	read_rows.resize(_needs.size())
	read_rows.fill(0)
	_letters = _add_viewport(writing, SubViewport.CLEAR_MODE_ALWAYS, SubViewport.UPDATE_ONCE)


func _run() -> void:
	_hold_player(true)
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Sfx.play(&"foley_paper", -8.0)
	_hand.pose = CounterHand.Pose.SHADE
	_hand.height = LIFTED
	reach = BOARD_AT + Vector2(10, 60)
	_hand.goal = reach
	await _bend(1.0)
	await _hand.come(true)
	pressing = true
	_legend.template = RecorderLoop.text(_spec, "rub")
	await _uncovered
	pressing = false
	_legend.template = ""
	await _put_pencil_away()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _raise(TALK_RAISE)
	await Story.play_and_wait(LOOK, false)
	await _decide(CHOICE, CHOICES)
	await _raise(0.0)
	await _take_list()
	await _bend(0.0)
	_leave()


func _put_pencil_away() -> void:
	var up := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	up.tween_property(_hand, "height", 0.5, 0.35)
	up.tween_property(_hand, "goal", _hand.goal + Vector2(46, 34), 0.35)
	up.tween_property(_hint, "modulate:a", 0.0, 0.2)
	await up.finished
	await _hand.come(false)


## 夾板整片拿起來帶走。
func _take_list() -> void:
	_hand.pose = CounterHand.Pose.GRIP
	_hand.height = 0.1
	_hand.goal = BOARD_AT + Vector2(66, 262)
	await _hand.come(true)
	Sfx.play(&"foley_paper", -8.0)
	var away := Vector2(14, VIEW.y)
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_property(_board, "position", away, 0.55).as_relative()
	tween.tween_property(_hand, "goal", away, 0.55).as_relative()
	await tween.finished
	_hand.stay_out()


# ---------------------------------------------------------------------------
# 塗
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_hear_rubbing(delta)
	if not pressing or _blocked():
		return
	_move_hand(delta)
	var before := _hand.goal
	_hand.goal = before.lerp(reach, 1.0 - exp(-24.0 * delta))
	var down := _held_down()
	_hand.height = move_toward(_hand.height, 0.0 if down else LIFTED, delta * 1.8)
	# 上下塗的時候手指跟著伸縮，不是整隻手平移。
	var pull := clampf((before.y - _hand.goal.y) / maxf(delta, 0.001) * 0.006, -1.0, 1.0)
	_hand.flex = lerpf(_hand.flex, pull if down else 0.0, 1.0 - exp(-14.0 * delta))
	_idle += delta
	if down:
		rub_to(_hand.goal)
	else:
		_tip = Vector2.INF
	var hint := _idle > HINT_AFTER
	if hint and _hint.text == "":
		_hint.text = RecorderLoop.text(_spec, "hint")
	_hint.modulate.a = move_toward(_hint.modulate.a, 1.0 if hint else 0.0, delta * 3.0)


## 筆芯貼著紙移到這裡（畫面座標）；沒有移動就什麼都不會留下。
func rub_to(at: Vector2) -> void:
	var here := at - _board.position - _paper.position
	if not _tip.is_finite():
		_tip = here
		return
	var gone := _tip.distance_to(here)
	if gone < STEP:
		return
	# 橫著拉的時候同一點被整條筆芯掃過，直著拉只掃過筆芯的寬：各走一趟留下的灰要一樣深。
	var swept := lerpf(LEAD.y, LEAD.x, absf(_tip.direction_to(here).dot(Vector2.from_angle(LEAD_TILT))))
	for i in int(gone / STEP):
		_tip = _tip.move_toward(here, STEP)
		if Rect2(Vector2.ZERO, _paper.size).grow(LEAD.x * 0.4).has_point(_tip):
			_marks.lay(_tip, DEPTH * STEP / swept)
			_cover(_tip)
			_travel += STEP


## 筆芯磨紙的聲音跟著手的快慢：快就響一點、亮一點，慢就小聲而悶。
func _hear_rubbing(delta: float) -> void:
	var speed := clampf(_travel / maxf(delta, 0.001) / RUB_FAST, 0.0, 1.0)
	_travel = 0.0
	_rub = lerpf(_rub, speed, 1.0 - exp(-20.0 * delta))
	if _scratch.stream == null:
		return
	if _rub < 0.02:
		_scratch.stop()
		return
	_scratch.volume_db = RUB_DB + Sfx.bank().volume_db(&"pencil_rub") + linear_to_db(sqrt(_rub))
	_scratch.pitch_scale = lerpf(0.82, 1.16, _rub)
	if not _scratch.playing:
		_scratch.play(randf() * _scratch.stream.get_length())


func _cover(at: Vector2) -> void:
	var fresh := false
	var along := Vector2.from_angle(LEAD_TILT)
	for part: float in [-0.36, 0.0, 0.36]:
		for side: float in [-0.25, 0.25]:
			var spot := at + along * LEAD.x * part + along.orthogonal() * LEAD.y * side
			var cell := Vector2i((spot / CELL_SIZE).floor())
			if not _cells.has(cell):
				_cells[cell] = true
				fresh = true
	if not fresh:
		return
	_idle = 0.0
	for i in _needs.size():
		if read_rows[i] == 0 and _row_read(i):
			read_rows[i] = 1
	if not read_rows.has(0):
		_uncovered.emit()


## 從左到右每一小條都塗到了才算讀得完：只看整行塗了多少，最後一兩個字還是白的就收筆了。
func _row_read(row: int) -> bool:
	var left: Dictionary[int, int] = {}
	var tall: Dictionary[int, int] = {}
	for cell: Vector2i in _needs[row]:
		tall[cell.x] = tall.get(cell.x, 0) + 1
		left[cell.x] = left.get(cell.x, 0) + (0 if _cells.has(cell) else 1)
	return tall.keys().all(func(x: int) -> bool: return left[x] <= tall[x] * (1.0 - READ_AT))


## 塗上去的鉛筆灰：每一格只畫新的，舊的留在畫布上。
class _Marks:
	extends Node2D
	static var _brush: ImageTexture
	## 位置與深淺。
	var _fresh := PackedVector3Array()

	func lay(at: Vector2, depth: float) -> void:
		_fresh.append(Vector3(at.x, at.y, depth))

	## 每一格都重畫：畫布不清掉，上一格的筆畫留在指令裡會一直疊深。
	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if _brush == null:
			_brush = _make_brush()
		for at in _fresh:
			draw_set_transform(Vector2(at.x, at.y), LEAD_TILT)
			draw_texture_rect(_brush, Rect2(-LEAD * 0.5, LEAD), false, Color(1, 1, 1, at.z))
		_fresh.clear()

	## 筆芯側面留下的一條：靠筆尖那頭壓得重，邊緣淡掉，中間有幾條比較輕的紋。
	static func _make_brush() -> ImageTexture:
		var image := Image.create_empty(64, 26, false, Image.FORMAT_RGBA8)
		for x in 64:
			for y in 26:
				var u := x / 63.0 * 2.0 - 1.0
				var v := y / 25.0 * 2.0 - 1.0
				var edge := smoothstep(1.0, 0.55, absf(u)) * smoothstep(1.0, 0.3, absf(v))
				image.set_pixel(x, y, Color(1, 1, 1, edge * (0.8 - 0.2 * u) * (0.72 + 0.28 * sin(u * 17.0 + v * 2.0))))
		return ImageTexture.create_from_image(image)


## 寫過的字：凹痕有深有淺，擦得越乾淨斷得越多。
class _Writing:
	extends Node2D
	const PX := 19
	const LINE := 1.22
	var rows: Array[Dictionary] = []
	var boxes: Array[Rect2] = []
	var _sizes := PackedInt32Array()

	func measure() -> void:
		var font := Typography.font(LedgerBook.HAND_FONT_ROLE)
		for row in rows:
			var lines: PackedStringArray = row["lines"]
			var box: Rect2 = row["box"]
			var size := PX
			var widest := func(px: int) -> float: return Array(lines).map(func(line: String) -> float: return LedgerBook.hand_width(font, line, px)).max()
			while size > 7 and (widest.call(size) > box.size.x - 20.0 or size * LINE * lines.size() > box.size.y - 6.0):
				size -= 1
			_sizes.append(size)
			var tall := size * LINE * lines.size()
			boxes.append(Rect2(10.0, box.get_center().y - tall * 0.5, widest.call(size), tall))

	func _draw() -> void:
		var font := Typography.font(LedgerBook.HAND_FONT_ROLE)
		for i in rows.size():
			var lines: PackedStringArray = rows[i]["lines"]
			var ink: float = rows[i]["ink"]
			for n in lines.size():
				var at := boxes[i].position + Vector2(0.0, _sizes[i] * (LINE * n + 1.0))
				LedgerBook.handwrite(self, font, lines[n], at, _sizes[i], Color(ink, ink, ink), i * 71 + n * 13 + 5)
			# 橡皮擦過的地方凹痕被磨平一段一段
			for k in int((1.0 - ink) * 14.0):
				var across := LedgerBook.hash_of(k + i * 31, 3.0)
				var from := boxes[i].position + Vector2(boxes[i].size.x * across - 9.0, LedgerBook.hash_of(k + i * 31, 5.0) * boxes[i].size.y)
				draw_line(from, from + Vector2(20.0, -5.0), Color(0, 0, 0, 0.6), 1.6, true)
