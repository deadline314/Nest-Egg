class_name SongBookCounter
extends CounterScreen
## 第六章在錄音室的燈下翻點歌簿（NE-614）：按住一直翻、放開停在那一頁，按得越久翻得越快。
## 手捏著頁角把紙帶過去：食指在紙後面、拇指在紙前面，放手以後紙自己倒下去，手回來捏下一張。最後一頁夾著一張單子。
## 每一頁寫什麼在 data/owned_things/ch6_song_request.json。

const LOOK := &"ch6_t_request_look"
const ASK := &"ch6_t_request_ask"
const CHOICE := &"ch6_t_request_choice"
## 蘇的線已經斷了：歌排不進去，改問這一段。
const CHOICE_CUT := &"ch6_t_request_choice_cut"
const BACK := &"ch6_t_request_back"
const CHOICES: Dictionary[StringName, StringName] = {&"ch6_t_request_return": &"return", BACK: &"return", &"ch6_t_request_keep": &"keep"}

const BOOK_AT := Vector2(58, 92)
## 翻一頁要多久：剛開始、按久了。
const CYCLE := Vector2(0.95, 0.135)
const WIND_UP := 2.0
## 翻到這麼快以後，一頁只剩拇指撥過去的一聲；比這慢時捏起、翻過去、落下各有聲音。
const RIFFLE := 0.6
## 其中手帶著紙走的那一段佔多少。
const CARRY := 0.58
## 帶到哪裡才放手：慢的時候帶過書背，快的時候只撥一下。
const RELEASE := Vector2(0.46, 0.17)
const FALL := Vector2(0.5, 0.26)
## 手回來的時候先繞到書的下面，手指才會從紙的後面進去。
const UNDER := Vector2(9, 26)
const SLIP_AT := Vector2(332, 206)
const SLIP_TILT := 0.045
const SLIP_SCALE := 0.86
## 拿起來看的位置與大小。
const SLIP_UP := Vector2(262, 196)
const SLIP_NEAR := 1.12
const SLIP_CORNER := Vector2(0.37, 0.43)

enum Step { WAIT, CARRY, BACK }

var cut_off := false
var pages: SongBookPages
var _over: Node2D
var _slip: _Slip
var _step := Step.WAIT
var _beat := 0.0
var _speed := 0.0
var _from := Vector2.ZERO

signal _at_the_end


static func scene_ids() -> PackedStringArray:
	return PackedStringArray([LOOK, ASK, CHOICE, CHOICE_CUT] + CHOICES.keys())


func _build_counter() -> void:
	var top := _art(ART + "booth_desk_top.webp")
	if top != null:
		var size := top.get_size()
		_sheet_of(top, Rect2(Vector2.ZERO, size), Rect2(0.0, COUNTER_TOP, VIEW.x, VIEW.y - COUNTER_TOP + 4.0))
		_sheet_of(top, Rect2(0.0, size.y - 14.0, size.x, 8.0), Rect2(0.0, VIEW.y + 3.0, VIEW.x, TALK_RAISE + 20.0))
	_add_pool(BOOK_AT + Vector2(150, 100), Vector2(560, 380), 0.13)   # 檯燈照到簿子這裡
	var book := Node2D.new()
	book.position = BOOK_AT
	var art := _art(ART + "request_open.webp")
	if art != null:
		book.draw.connect(_draw_book.bind(book, art))
	_strip.add_child(book)
	pages = SongBookPages.new()
	pages.position = BOOK_AT
	pages.setup(_spec)
	_slip = _Slip.new()
	_slip.picture = pages.slip_picture(_spec)
	_slip.scale = Vector2.ONE * SLIP_SCALE
	_slip.position = SLIP_AT
	_slip.rotation = SLIP_TILT
	_strip.add_child(_slip)
	_strip.add_child(pages)


## 簿子一塊一塊畫，離燈遠的那邊暗；影子往右下落。
func _draw_book(on: Node2D, art: Texture2D) -> void:
	var size := art.get_size() * SongBookPages.SHRINK
	for step in 6:
		on.draw_texture_rect(art, Rect2(Vector2(1.3, 1.6) * (step + 1), size), false, Color(0.02, 0.01, 0.01, 0.2))
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	for y in SongBookPages.DOWN + 1:
		for x in SongBookPages.ACROSS + 1:
			var at := Vector2(x / float(SongBookPages.ACROSS), y / float(SongBookPages.DOWN))
			uvs.append(at)
			points.append(at * size)
			colors.append(SongBookPages.light_at(BOOK_AT + points[-1]))
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), SongBookPages._grid(0, SongBookPages.ACROSS), points, colors, uvs, PackedInt32Array(), PackedFloat32Array(), art.get_rid())


func _ready() -> void:
	super()
	# 捏著的那一張畫在手的上面，拇指再疊上去。
	_over = Node2D.new()
	_over.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_over.draw.connect(_draw_held)
	_view.add_child(_over)
	_view.move_child(_over, _hand.get_index() + 1)
	var thumb := Node2D.new()
	thumb.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_view.add_child(thumb)
	_view.move_child(thumb, _over.get_index() + 1)
	_hand.thumb_on(thumb)


func _draw_held() -> void:
	if pages.held >= 0.0 and pages.top < pages.leaves:
		_over.draw_set_transform(BOOK_AT)
		pages.draw_leaf(_over, pages.top, pages.held)


func _run() -> void:
	_hold_player(true)
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Sfx.play(&"book_heavy_open")
	_hand.pose = CounterHand.Pose.FLIP
	_hand.goal = _rest() + UNDER
	_hand.spread = 1.0
	await _bend(1.0)
	await _hand.come(true)
	await _slide_under()
	pressing = true
	_legend.template = RecorderLoop.text(_spec, "flip")
	await _at_the_end
	pressing = false
	_legend.template = ""
	await get_tree().create_timer(0.5).timeout
	await _lift_slip()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _raise(TALK_RAISE)
	await Story.play_and_wait(LOOK, false)
	await Story.play_and_wait(ASK, false)
	await _decide(CHOICE_CUT if cut_off else CHOICE, CHOICES)
	await _raise(0.0)
	if _choice == &"return":
		await _put_slip_back()
	else:
		await _take_slip()
	await _bend(0.0)
	_leave()


# ---------------------------------------------------------------------------
# 翻
# ---------------------------------------------------------------------------

## 下一張平放在右邊時，手捏著的那一點。
func _rest() -> Vector2:
	return BOOK_AT + pages.grip_at(0.0)


func _slide_under() -> void:
	pages.held = 0.0
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	tween.tween_property(_hand, "goal", _rest(), 0.28)
	tween.tween_property(_hand, "spread", 0.0, 0.28)
	tween.tween_property(_hand, "height", 0.08, 0.28)
	await tween.finished


func _process(delta: float) -> void:
	_over.position = _strip.position
	_over.queue_redraw()
	var fell := pages.advance(delta, lerpf(FALL.x, FALL.y, _speed))
	if fell and _speed < RIFFLE:
		Sfx.play(&"book_page_land", 0.0, 0.08)
	_slip.visible = pages.page_under() >= pages.leaves
	if _slip.held:
		_hand.goal = _over.position + _slip.corner()
	if not pressing or _blocked():
		return
	turn_on(delta, _held_down())


## 往下走一格；down 是有沒有按住。
func turn_on(delta: float, down: bool) -> void:
	_speed = move_toward(_speed, 1.0 if down else 0.0, delta / (WIND_UP if down else 0.3))
	pages.rush = _speed
	var cycle := lerpf(CYCLE.x, CYCLE.y, _speed)
	match _step:
		Step.WAIT:
			if down:
				_step = Step.CARRY
				_beat = 0.0
				if _speed < RIFFLE:
					Sfx.play(&"book_page_lift", 0.0, 0.06)
		Step.CARRY:
			_beat += delta / (cycle * CARRY)
			var far := lerpf(RELEASE.x, RELEASE.y, _speed)
			pages.held = far * pow(minf(_beat, 1.0), 1.5)
			_hand.height = 0.08 + 0.3 * pages.held
			_hand.goal = BOOK_AT + pages.grip_at(pages.held)
			if _beat >= 1.0:
				pages.let_go()
				if _speed < RIFFLE:
					Sfx.play(&"book_page_turn", 0.0, 0.05, 0, lerpf(1.0, 1.2, _speed / RIFFLE))
				else:
					Sfx.play(&"book_page_flick", 0.0, 0.08, 0, lerpf(0.95, 1.15, _speed))
				_from = _hand.goal
				_beat = 0.0
				_step = Step.BACK
		Step.BACK:
			if pages.top >= pages.leaves:
				_hand.spread = 1.0
				_hand.goal = _hand.goal.lerp(_rest() + UNDER, 1.0 - exp(-9.0 * delta))
				if pages.flying.is_empty():
					_at_the_end.emit()
				return
			_beat += delta / (cycle * (1.0 - CARRY))
			_hand_back(minf(_beat, 1.0))
			if _beat >= 1.0:
				_step = Step.WAIT


## 慢的時候繞到書的下緣外面再從紙後面進去；快的時候手指一直在紙角那裡撥。
func _hand_back(t: float) -> void:
	var dip := UNDER * (1.0 - smoothstep(0.35, 0.8, _speed))
	var inside := smoothstep(0.7, 1.0, t)
	pages.held = 0.0 if t > 0.7 or dip.y < 8.0 else -1.0
	_hand.goal = _from.lerp(_rest() + dip, smoothstep(0.0, 0.7, t)).lerp(_rest(), inside)
	_hand.spread = 1.0 - inside if dip.y >= 8.0 else 0.4 * (1.0 - t)
	_hand.height = lerpf(0.3, 0.08, t)


# ---------------------------------------------------------------------------
# 夾在最後面的單子
# ---------------------------------------------------------------------------

## 捏著單子的右下角拿起來看。
func _lift_slip() -> void:
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	tween.tween_property(_hand, "goal", _slip.corner() + Vector2(5, 16), 0.4)
	await tween.finished
	_slip.reparent(_over, false)
	tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	tween.tween_property(_hand, "goal", _slip.corner(), 0.25)
	tween.tween_property(_hand, "spread", 0.0, 0.25)
	await tween.finished
	_slip.held = true
	Sfx.play(&"slip_take")
	await _move_slip(SLIP_UP, -0.02, SLIP_NEAR, 1.0, 0.6)


func _move_slip(to: Vector2, tilt: float, size: float, up: float, seconds: float) -> void:
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_slip, "position", to, seconds)
	tween.tween_property(_slip, "rotation", tilt, seconds)
	tween.tween_property(_slip, "scale", Vector2.ONE * size, seconds)
	tween.tween_property(_slip, "up", up, seconds)
	tween.tween_property(_hand, "height", 0.1 + 0.5 * up, seconds)
	await tween.finished


func _put_slip_back() -> void:
	await _move_slip(SLIP_AT, SLIP_TILT, SLIP_SCALE, 0.0, 0.6)
	Sfx.play(&"slip_tuck")
	_slip.held = false
	_hand.spread = 1.0
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_property(_hand, "goal", _hand.goal + Vector2(12, 26), 0.25)
	await tween.finished
	await _hand.come(false)


func _take_slip() -> void:
	Sfx.play(&"slip_take", -2.0)
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_property(_slip, "position", Vector2(60, VIEW.y), 0.6).as_relative()
	await tween.finished
	_slip.held = false
	_hand.stay_out()


## 一張單子：離桌面越高影子越遠越淡。
class _Slip:
	extends Node2D
	var picture: Texture2D
	var held := false
	var up := 0.0:
		set(value):
			up = value
			queue_redraw()

	func size() -> Vector2:
		return Vector2(505, 633) * SongBookPages.SHRINK

	## 手捏著的地方。
	func corner() -> Vector2:
		return position + (size() * SLIP_CORNER * scale).rotated(rotation)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_TRANSFORM_CHANGED:
			set_notify_transform(true)
			queue_redraw()

	func _draw() -> void:
		var whole := Rect2(-size() * 0.5, size())
		for step in 4:
			var off := Vector2(0.7, 1.0).lerp(Vector2(4.0, 5.0), up) * (step + 1)
			draw_texture_rect(picture, Rect2(whole.position + off, whole.size), false, Color(0.04, 0.02, 0.01, lerpf(0.16, 0.08, up)))
		draw_texture_rect(picture, whole, false, SongBookPages.light_at(position).lerp(SongBookPages.NEAR, 0.35 * up))
