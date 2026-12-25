class_name BossCells
extends Control
## 頭目血條下面的小圖示（NE-672）：剩幾次就有幾個，畫成那個頭目自己的東西。長相與離開的樣子在 data/ui/boss_cells.json，新頭目只加圖和資料。

const DATA_PATH := "res://data/ui/boss_cells.json"
const ART_SCALE := 6.0
enum Frame { WHOLE, LEAVING, LEFT_OVER }
## 多一個時落下來定位的時間與高度；用到一半的那一個最暗剩幾成。
const ARRIVE_TIME := 0.16
const ARRIVE_DROP := 4.0
const DIMMEST := 0.3
## 閃的時候每一下亮幾成；和椅子上那盞燈一起亮、一起滅（ThornChair）。
const BLINK_ON := 0.7
## 找不到圖時退回的小方塊。
const PLAIN := Vector2(13.0, 4.0)

static var _looks: Dictionary = {}

var left := 0.0
var _total := 0
var _look: Dictionary = {}
var _art: Texture2D
var _look_id := ""
var _cell := PLAIN
## 每一個剛變動之後還剩幾秒：正在離開，或正在落定。
var _moving := PackedFloat32Array()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_process(false)


static func looks() -> Dictionary:
	if _looks.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			_looks = parsed
		else:
			push_error("[BossCells] %s 不是 JSON 物件，頭目的小圖示改畫小方塊" % DATA_PATH)
			_looks = {"_doc": ""}
	return _looks


## 剩 value 個，最多 total 個；value 可以有小數（fades 的那種會跟著變暗）。第一次出現不演。
func show_cells(value: float, total: int, look_id: String) -> void:
	var fresh := not visible or total != _total or look_id != _look_id
	if look_id != _look_id or _look.is_empty():
		_use(look_id)
	if fresh:
		_total = total
		_moving.resize(total)
		_moving.fill(0.0)
		custom_minimum_size = Vector2(total * _cell.x + (total - 1) * _gap(), _cell.y)
		size = custom_minimum_size
	else:
		for i in total:
			var had := left > i
			var has := value > i
			if had != has:
				_moving[i] = ARRIVE_TIME if has else _leave_time()
	left = value
	visible = true
	set_process(_is_moving())
	queue_redraw()


func _use(look_id: String) -> void:
	_look_id = look_id
	_art = null
	_cell = PLAIN
	_look = {"gap": 3.0}
	var row: Variant = looks().get(look_id)
	if row is Dictionary:
		_art = RigLibrary.optional_texture(str(row.get("art", "")))
	if _art == null:
		push_error("[BossCells] %s 沒有可用的「%s」（要有 art，而且圖要存在），改畫小方塊" % [DATA_PATH, look_id])
		return
	_look = row
	_cell = Vector2(_art.get_width() / 3.0, _art.get_height()) / ART_SCALE


func _gap() -> float:
	return float(_look.get("gap", 3.0))


func _leave() -> Dictionary:
	var leave: Variant = _look.get("leave")
	return leave if leave is Dictionary else {}


func _leave_time() -> float:
	return maxf(0.05, float(_leave().get("time", 0.4)))


func _is_moving() -> bool:
	for seconds in _moving:
		if seconds > 0.0:
			return true
	return false


func _process(delta: float) -> void:
	for i in _moving.size():
		_moving[i] = maxf(0.0, _moving[i] - delta)
	set_process(_is_moving())
	queue_redraw()


func _draw() -> void:
	for i in _total:
		var at := Vector2(i * (_cell.x + _gap()), 0.0)
		var amount := clampf(left - i, 0.0, 1.0)
		if _art == null:
			draw_rect(Rect2(at, _cell), Color(UiStyle.color(&"ink"), 0.14))
			draw_rect(Rect2(at, Vector2(_cell.x * amount, _cell.y)), UiStyle.color(&"ink"))
		elif amount > 0.0:
			_draw_whole(at, amount, _moving[i] / ARRIVE_TIME)
		else:
			_frame(Frame.LEFT_OVER, at)
			if _moving[i] > 0.0:
				_draw_leaving(at, 1.0 - _moving[i] / _leave_time())


func _draw_whole(at: Vector2, amount: float, arriving: float) -> void:
	var shown := 1.0 - arriving
	if _look.get("fades", false):
		_frame(Frame.LEFT_OVER, at)
		shown *= lerpf(DIMMEST, 1.0, amount)
	var drop := 0.0 if Settings.get_reduce_ui_motion() else ARRIVE_DROP * arriving
	_frame(Frame.WHOLE, at - Vector2(0.0, drop), shown)


## done：離開的那一片走到幾成。
func _draw_leaving(at: Vector2, done: float) -> void:
	var leave := _leave()
	var shown := 1.0 - done * done
	var blink := int(leave.get("blink", 0))
	if blink > 0:
		if Settings.get_reduce_flashes():
			shown = 1.0 - done
		else:
			shown = 1.0 if fposmod(done * blink, 1.0) < BLINK_ON else 0.0
	if Settings.get_reduce_ui_motion():
		_frame(Frame.LEAVING, at, shown)
		return
	var move: Variant = leave.get("move")
	var way := Vector2(float(move[0]), float(move[1])) if move is Array and (move as Array).size() == 2 else Vector2.ZERO
	var eased := 1.0 - (1.0 - done) * (1.0 - done)
	_frame(Frame.LEAVING, at + way * eased, shown, deg_to_rad(float(leave.get("turn", 0.0))) * eased)


func _frame(which: Frame, at: Vector2, alpha := 1.0, turn := 0.0) -> void:
	var source := Vector2(_art.get_width() / 3.0, _art.get_height())
	draw_set_transform(at + _cell * 0.5, turn)
	draw_texture_rect_region(_art, Rect2(-_cell * 0.5, _cell), Rect2(Vector2(source.x * which, 0.0), source), Color(1.0, 1.0, 1.0, alpha))
	draw_set_transform(Vector2.ZERO)
