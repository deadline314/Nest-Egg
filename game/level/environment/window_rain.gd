class_name WindowRain
extends Node2D
## 窗玻璃上的雨（BG-108，設計見 design/22-living-scenes/WEATHER.md 第 3.11 節）：蓋在窗玻璃上的一張四邊形。
## 從室內往外看的窗：窗外斜斜落下的雨絲、閃電時窗外亮起來、玻璃上的水珠與往下流的水痕；從外面看的窗只有玻璃上的水。
## 節點的位置是玻璃的左上角，size 是玻璃的大小。
##
## 掛法：
##   - 場景擺設：在 data/environment/rain_windows.json 依擺設 id 寫玻璃範圍（相對擺設大小的比例），PropNode 生成時自動掛上
##   - 過場舞台：舞台資料的 window_rain 圖層（畫在插畫裡的窗），由舞台自己的時鐘與閃電驅動
## 關卡裡所有的窗共用一份材質，雨（RainLayer）每影格把雨勢、風、時鐘寫進去，光影控制器寫閃電；乾的區域雨勢是 0，什麼都不畫。
## 從室內往外看的窗登記在 active()（固定上限），雨聲依主角離最近的窗多遠疊一層雨打窗的聲音。

const SHADER := preload("res://game/level/environment/window_rain.gdshader")
const DATA_PATH := "res://data/environment/rain_windows.json"
const MAX_ACTIVE := 32
## 減少動態時雨絲與水痕的速度倍率。
const REDUCED_MOTION := 0.35
## 窗邊多近聽得到雨打在窗上（像素，量到玻璃左右範圍的水平距離；上下超過 HEAR_HEIGHT 不算）：NEAR 以內滿、FAR 以外沒有。
const HEAR_NEAR := 96.0
const HEAR_FAR := 320.0
const HEAR_HEIGHT := 240.0

## 玻璃的大小（像素）。
@export var size := Vector2(32.0, 32.0)
## 從室內往外看（看得到窗外的雨與閃電、聽得到雨打窗）；false＝從外面看，只有玻璃上的水。
@export var inside := true
## 沒有玻璃（通風窗的葉片之間）：只有窗外的雨與閃電，沒有水珠與水痕。
@export var open := false
## 主角站在窗邊聽得到雨打窗（過場舞台上畫的窗不算，它們用舞台座標）。
var audible := true
## 窗戶擺設本身的貼圖與玻璃在貼圖上的範圍（0～1，左右翻轉時寬度是負的）：著色器讀畫好的玻璃，
## 閃電只把畫上的天空照亮、窗台上的盆栽與窗框留在雨的前面。過場舞台上畫的窗沒有，用白色代替。
var source: Texture2D
var source_uv := Rect2(0.0, 0.0, 1.0, 1.0)

static var _active: Array[WindowRain] = []
static var _overflow_reported := false
static var _level_material: ShaderMaterial
static var _table: Dictionary = {}
static var _table_loaded := false
static var _level_flash := 0.0
const FLASH_FLOOR := 0.001  # 低於這個亮度的閃光看不出來，當作 0


func _ready() -> void:
	if material == null:
		material = level_material()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _enter_tree() -> void:
	if not inside or not audible:
		return
	if _active.size() >= MAX_ACTIVE:
		if not _overflow_reported:
			_overflow_reported = true
			push_warning("[WindowRain] 同時超過 %d 扇窗，%s 聽不到雨打窗" % [MAX_ACTIVE, get_path()])
		return
	_active.append(self)


func _exit_tree() -> void:
	_active.erase(self)


## 每扇窗自己的值走實例參數（擺設會被染色，不能放在頂點顏色裡）。
func _draw() -> void:
	set_instance_shader_parameter(&"glass_size", size)
	set_instance_shader_parameter(&"inside", 1.0 if inside else 0.0)
	set_instance_shader_parameter(&"has_glass", 0.0 if open else 1.0)
	var uv := source_uv
	draw_polygon(
			PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)]),
			PackedColorArray([Color.WHITE]),
			PackedVector2Array([uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]),
			source if source != null else LevelBackground.white_texture())


## 目前在場景裡、從室內往外看的窗（唯讀）。
static func active() -> Array[WindowRain]:
	return _active


## 關卡裡所有窗共用的材質（第一次用到時建立）。
static func level_material() -> ShaderMaterial:
	if _level_material == null:
		_level_material = new_material()
	return _level_material


static func new_material() -> ShaderMaterial:
	var created := ShaderMaterial.new()
	created.shader = SHADER
	return created


## 把天氣寫進一份窗的材質：rain 是當下雨勢（0～1），wind 是當下的風，clock 是雨的時鐘。
static func set_weather(target: ShaderMaterial, rain: float, wind: float, clock: float, reduce_motion: bool) -> void:
	target.set_shader_parameter(&"rain", clampf(rain, 0.0, 1.0))
	target.set_shader_parameter(&"wind", wind)
	target.set_shader_parameter(&"clock", clock)
	target.set_shader_parameter(&"motion", REDUCED_MOTION if reduce_motion else 1.0)


## 關卡的閃電（天空的亮度 0～1）：只有變了才寫。
## 看不出來的殘光直接算 0，並用完全相等判斷有沒有變：用「約等於」的話，淡出停在 0.000001 時
## 歸零會被當成沒變而略過，離開下雨區域後窗上還留著一點閃光（快慢不同的機器上時有時無）。
static func set_level_flash(level: float) -> void:
	level = clampf(level, 0.0, 1.0) if is_finite(level) else 0.0
	if level < FLASH_FLOOR:
		level = 0.0
	if level == _level_flash:
		return
	_level_flash = level
	level_material().set_shader_parameter(&"flash", level)


static func level_flash() -> float:
	return _level_flash


## 離開關卡：窗上的雨與閃電歸零（下一個區域是乾的就不畫）。
static func reset_level() -> void:
	set_weather(level_material(), 0.0, 0.0, 0.0, false)
	set_level_flash(0.0)


## point 離最近一扇從室內往外看的窗有多近（1＝在窗邊，0＝聽不到）。
static func nearness(point: Vector2) -> float:
	var best := 0.0
	for window in _active:
		if not window.is_visible_in_tree():
			continue
		var top_left := window.global_position
		var span := window.size * window.global_scale.abs()
		if point.y < top_left.y - HEAR_HEIGHT or point.y > top_left.y + span.y + HEAR_HEIGHT:
			continue
		var gap := maxf(0.0, maxf(top_left.x - point.x, point.x - (top_left.x + span.x)))
		best = maxf(best, 1.0 - smoothstep(HEAR_NEAR, HEAR_FAR, gap))
	return best


## 場景擺設生成時呼叫：資料表裡有這個擺設就在玻璃上掛一層窗上的雨（跟著擺設的大小與左右翻轉）。
## texture 是擺設畫出來的貼圖（同一張圖鋪滿 prop_size）；沒給就不分玻璃與窗台上的東西。
static func attach_to_prop(prop: Node2D, prop_id: StringName, prop_size: Vector2, flipped: bool, texture: Texture2D = null) -> WindowRain:
	var entry: Variant = table().get(String(prop_id))
	if entry == null:
		return null
	var glass: Array = entry["glass"]
	var x0 := float(glass[0])
	var x1 := float(glass[2])
	var y0 := float(glass[1])
	var y1 := float(glass[3])
	var window := WindowRain.new()
	window.source = texture
	window.source_uv = Rect2(x1, y0, x0 - x1, y1 - y0) if flipped else Rect2(x0, y0, x1 - x0, y1 - y0)
	if flipped:
		var t := x0
		x0 = 1.0 - x1
		x1 = 1.0 - t
	window.name = "WindowRain"
	window.inside = bool(entry["inside"])
	window.open = bool(entry.get("open", false))
	window.position = Vector2(x0 * prop_size.x, y0 * prop_size.y)
	window.size = Vector2((x1 - x0) * prop_size.x, (y1 - y0) * prop_size.y)
	prop.add_child(window)
	return window


## 擺設 id → {"glass": [左, 上, 右, 下], "inside": true／false, "open": 沒有玻璃（可不寫）}（玻璃範圍是相對擺設大小的 0～1 比例）。
## 資料寫錯時記錄是哪一項並略過那個擺設（它的窗照舊不畫雨）。
static func table() -> Dictionary:
	if _table_loaded:
		return _table
	_table_loaded = true
	var raw: Variant = null
	if FileAccess.file_exists(DATA_PATH):
		raw = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	use_table(raw, DATA_PATH)
	return _table


## 換成另一份資料（測試用；壞資料走同一條路）。
static func use_table(raw: Variant, source := "data") -> void:
	_table_loaded = true
	_table.clear()
	if not raw is Dictionary or not (raw as Dictionary).get("props") is Dictionary:
		push_error("[WindowRain] %s 必須是 {\"props\": {擺設 id: {...}}}，所有的窗都不畫雨" % source)
		return
	var props: Dictionary = raw["props"]
	for id: Variant in props:
		var problem := _problem(props[id])
		if not problem.is_empty():
			push_error("[WindowRain] %s 的擺設 %s：%s，這扇窗不畫雨" % [source, id, problem])
			continue
		_table[str(id)] = props[id]


static func _problem(entry: Variant) -> String:
	if not entry is Dictionary:
		return "這一筆窗的資料不是物件，要寫成包含 glass 與 inside 兩個欄位的物件"
	var e: Dictionary = entry
	var glass: Variant = e.get("glass")
	if not glass is Array or (glass as Array).size() != 4:
		return "玻璃範圍 glass 要寫成四個數：左、上、右、下，現在寫的是 %s" % [glass]
	for value: Variant in glass:
		if not (value is float or value is int) or float(value) < 0.0 or float(value) > 1.0:
			return "玻璃範圍 glass 的每個數都要在 0 到 1 之間，現在寫的是 %s" % [glass]
	if float(glass[0]) >= float(glass[2]) or float(glass[1]) >= float(glass[3]):
		return "玻璃範圍 glass 的左邊要小於右邊、上邊要小於下邊，現在寫的是 %s" % [glass]
	if not e.get("inside") is bool:
		return "inside 要寫 true（從室內往外看）或 false（從外面看），現在寫的是 %s" % [e.get("inside")]
	if not e.get("open", false) is bool:
		return "open 要寫 true（沒有玻璃的通風窗）或不寫，現在寫的是 %s" % [e.get("open")]
	return ""
