class_name HealthPulse
extends Control
## 會跳的血量（NE-592）：一顆心和一條往左走的心電圖。顏色、波高、快慢、雜訊都由同一個比例 h 連續算出來
## （h=1 滿血、h=0 剩最後一格；style()），沒有分段。數字在 data/ui/health_pulse.json。
## 取樣點放在固定大小的環狀陣列；換算好的點連著存兩份，每格只取一段再平移，血量改變或受傷震動時才整條重算。畫面邊緣的紅也用這裡的 h 與心跳（edge_alpha()）。

const PATH := "res://data/ui/health_pulse.json"
const DEFAULTS := {
	"hue": [2.0, 146.0], "hue_curve": 0.9, "saturation": [0.86, 0.36], "saturation_from": 0.25, "height": [0.34, 1.0],
	"bpm": [150.0, 66.0], "noise": [0.11, 0.0], "noise_until": 0.85, "uneven": [0.45, 0.0], "uneven_until": 0.8,
	"follow": 7.0, "sweep_seconds": 2.4, "hit_shake": 0.45, "hit_fade": 6.0, "rest_alpha": 0.6,
	"edge_from": 0.36, "edge_color": "#be120e", "edge_alpha": 0.05, "edge_beat": 0.022, "edge_depth": 0.1,
	"beat": [[0.3, 0.035, 0.13], [0.41, 0.016, -0.14], [0.45, 0.018, 1.0], [0.495, 0.018, -0.34], [0.7, 0.055, 0.24]],
}
## 整塊的大小、心的中心與大小、線的起點與基準線、心跳往上最高幾像素。
const EXTENT := Vector2(162.0, 34.0)
const HEART := Vector2(7.0, 21.0)
const HEART_SCALE := 0.36
const LINE_X := 20.0
const BASELINE := 24.0
const PEAK := 22.0
const SAMPLES := 284
const SPACING := (EXTENT.x - LINE_X) / (SAMPLES - 1)
const NOISE_STEP := 4
## 一格最多補幾個取樣點（卡頓之後不必補完整段）。
const MAX_CATCH_UP := 24
## 一下心跳裡最高的那一點在哪（心跟著它縮放）。
const THUMP_AT := 0.45
const THUMP_WIDTH := 0.09

static var _data: Dictionary = {}

## 目前畫出來的比例（已平滑）。
var h := 1.0

var _target := -1.0
var _samples := PackedFloat32Array()
var _next := 0
var _phase := 0.0
var _beat_scale := 1.0
var _due := 0.0
var _hit := 0.0
var _filled_h := -1.0
var _wobble := 0.0
var _wobble_target := 0.0
var _noise := RandomNumberGenerator.new()
## 換算好的點，長度是取樣數的兩倍：從 _next 起連續取一段就是由舊到新的整條線。
var _points := PackedVector2Array()
## _points 與 _colors 是照哪個比例算的；_shaken 表示上一格有震動的位移。
var _scaled_h := -1.0
var _shaken := false
var _colors := PackedColorArray()
var _heart := PackedVector2Array()


func _init() -> void:
	_samples.resize(SAMPLES)
	_points.resize(SAMPLES * 2)
	_colors.resize(SAMPLES)
	for i in 32:
		var a := TAU * i / 32.0
		_heart.append(Vector2(16.0 * pow(sin(a), 3.0), -(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a))) * HEART_SCALE)
	size = EXTENT


# ---------------------------------------------------------------------------
# 樣式：全部只看 h
# ---------------------------------------------------------------------------

## 血量換成比例：滿血 1、剩一格 0。上限只有一格時，活著就是滿血。
static func fraction(current: int, maximum: int) -> float:
	if maximum <= 1:
		return 1.0 if current > 0 else 0.0
	return clampf(float(current - 1) / float(maximum - 1), 0.0, 1.0)


static func color_at(at: float) -> Color:
	return Color.from_hsv(_blend("hue", pow(at, _number("hue_curve"))) / 360.0, _blend("saturation", smoothstep(_number("saturation_from"), 1.0, at)), 1.0)


static func height_at(at: float) -> float:
	return _blend("height", at)


static func bpm_at(at: float) -> float:
	return maxf(1.0, _blend("bpm", at))


static func noise_at(at: float) -> float:
	return _blend("noise", smoothstep(0.0, _number("noise_until"), at))


static func uneven_at(at: float) -> float:
	return _blend("uneven", smoothstep(0.0, _number("uneven_until"), at))


## 畫面邊緣要多紅（0～1，不含心跳起伏）。
static func edge_at(at: float) -> float:
	return 1.0 - smoothstep(0.0, _number("edge_from"), at)


static func rest_alpha() -> float:
	return _number("rest_alpha")


## 一下心跳在 phase（0～1）時的高度。
static func beat_at(phase: float) -> float:
	var out := 0.0
	for wave: Array in _style()["beat"]:
		out += float(wave[2]) * exp(-pow((phase - float(wave[0])) / float(wave[1]), 2.0))
	return out


# ---------------------------------------------------------------------------
# 狀態
# ---------------------------------------------------------------------------

func set_health(current: int, maximum: int) -> void:
	var next := fraction(current, maximum)
	if _target < 0.0:
		h = next
	elif next < _target and not _still() and not Settings.get_reduce_flashes():
		_hit = 1.0
	_target = next
	if _filled_h < 0.0:
		_refill()


## 每格一次；看不見時只追上血量，不取樣也不重畫。
func advance(delta: float, alpha: float) -> void:
	h += (maxf(_target, 0.0) - h) * (1.0 - exp(-_number("follow") * delta))
	_hit *= exp(-_number("hit_fade") * delta)
	var faded := modulate.a != alpha
	visible = alpha > 0.01 and _target >= 0.0
	modulate.a = alpha
	if not visible:
		return
	if _still():
		if absf(h - _filled_h) > 0.004:
			_refill()
		elif faded:
			queue_redraw()
		return
	_due += delta * SAMPLES / _number("sweep_seconds")
	var count := mini(int(_due), MAX_CATCH_UP)
	_due -= int(_due)
	for i in count:
		_sample()
	if count > 0 or _hit > 0.01:  # 線沒有往前走就不重畫
		queue_redraw()


## 這一刻心跳的起伏（0～1）：心的縮放與畫面邊緣的紅一起用。
func thump() -> float:
	return 0.0 if _still() else exp(-pow((_phase - THUMP_AT) / THUMP_WIDTH, 2.0))


## 畫面邊緣的紅現在的不透明度；「減少閃光」時固定不起伏。
func edge_alpha() -> float:
	var beat := 0.0 if Settings.get_reduce_flashes() else thump()
	return edge_at(h) * (_number("edge_alpha") + _number("edge_beat") * beat)


## 邊緣的紅用的一張小圖：最外圈最濃，往內 edge_depth 就完全透明。只算一次。
static func edge_texture() -> ImageTexture:
	const PX := Vector2i(160, 90)
	var image := Image.create(PX.x, PX.y, false, Image.FORMAT_RGBA8)
	var depth := _number("edge_depth")
	for y in PX.y:
		for x in PX.x:
			var across := maxf(0.0, 1.0 - minf(x, PX.x - 1 - x) / (PX.x * depth))
			var down := maxf(0.0, 1.0 - minf(y, PX.y - 1 - y) / (PX.y * depth))
			image.set_pixel(x, y, Color(1, 1, 1, pow(minf(1.0, Vector2(across, down).length()), 2.4)))
	return ImageTexture.create_from_image(image)


static func edge_color() -> Color:
	return Color.html(str(_style()["edge_color"]))


static func _still() -> bool:
	return Settings.get_reduce_ui_motion()


func _sample() -> void:
	_phase += bpm_at(h) / 60.0 * _beat_scale * _number("sweep_seconds") / SAMPLES
	if _phase >= 1.0:
		_phase = fmod(_phase, 1.0)
		_beat_scale = 1.0 + _noise.randf_range(-1.0, 1.0) * uneven_at(h)
	# 雜訊隔幾點換一個目標、中間連過去：看起來是一條抖動的線，不是毛邊。
	if _next % NOISE_STEP == 0:
		_wobble_target = _noise.randfn() * noise_at(h)
	_wobble = lerpf(_wobble, _wobble_target, 0.45)
	_samples[_next] = beat_at(_phase) + _wobble
	var y := -_samples[_next] * PEAK * height_at(h)
	_points[_next] = Vector2(_next * SPACING, y)
	_points[_next + SAMPLES] = Vector2((_next + SAMPLES) * SPACING, y)
	_next = (_next + 1) % SAMPLES


## 整條一次補滿：第一次出現時不會是空的；「減少介面動態」時血量變了才重算，線本身不走。
func _refill() -> void:
	_noise.seed = 3
	_phase = 0.0
	_beat_scale = 1.0
	_filled_h = h
	for i in SAMPLES:
		_sample()
	queue_redraw()


# ---------------------------------------------------------------------------
# 畫
# ---------------------------------------------------------------------------

func _draw() -> void:
	var tint := color_at(h)
	var shake := _hit * _number("hit_shake") * PEAK
	if _shaken or shake > 0.1 or absf(h - _scaled_h) > 0.0005:
		_rescale(tint, shake)
	draw_set_transform(Vector2(LINE_X - _next * SPACING, BASELINE))
	draw_polyline_colors(_points.slice(_next, _next + SAMPLES), _colors, 1.5)
	draw_circle(_points[_next + SAMPLES - 1], 1.8, UiStyle.color(&"ink"))
	draw_set_transform(HEART, 0.0, Vector2.ONE * (1.0 + 0.22 * thump()))
	draw_colored_polygon(_heart, tint)
	draw_set_transform(Vector2.ZERO)


## 整條重算（血量正在變、或受傷正在震）。
func _rescale(tint: Color, shake: float) -> void:
	_scaled_h = h
	_shaken = shake > 0.1
	var height := PEAK * height_at(h)
	var time := Time.get_ticks_msec() * 0.06
	for i in SAMPLES:
		var along := float(i) / (SAMPLES - 1)
		var at := (_next + i) % SAMPLES
		var y := -_samples[at] * height
		if _shaken:
			y -= sin(i * 0.45 + time) * shake * (0.35 + 0.65 * along)
		_points[at] = Vector2(at * SPACING, y)
		_points[at + SAMPLES] = Vector2((at + SAMPLES) * SPACING, y)
		_colors[i] = Color(tint, minf(1.0, 0.15 + along * 1.1))


# ---------------------------------------------------------------------------
# 資料
# ---------------------------------------------------------------------------

static func _number(key: String) -> float:
	return _style()[key]


static func _blend(key: String, at: float) -> float:
	var ends: Array = _style()[key]
	return lerpf(ends[0], ends[1], clampf(at, 0.0, 1.0))


static func _style() -> Dictionary:
	if _data.is_empty():
		var json := load(PATH) as JSON if ResourceLoader.exists(PATH) else null
		if json == null or not json.data is Dictionary:
			push_error("[HealthPulse] %s：讀不到或不是 JSON 物件，使用內建預設。" % PATH)
		_data = validated(json.data if json != null and json.data is Dictionary else {}, PATH)
	return _data


## 逐欄檢查：缺的用預設，型別或範圍不對就記錄位置並用預設。
static func validated(source: Dictionary, origin: String) -> Dictionary:
	var out := DEFAULTS.duplicate(true)
	for key: String in out:
		if not source.has(key):
			continue
		if _fits(key, source[key]):
			out[key] = source[key]
		else:
			push_error("[HealthPulse] %s %s：型別或範圍不對，使用預設 %s。" % [origin, key, DEFAULTS[key]])
	return out


static func _fits(key: String, value: Variant) -> bool:
	match key:
		"edge_color":
			return value is String and Color.html_is_valid(value)
		"beat":
			return value is Array and not value.is_empty() and value.all(func(wave: Variant) -> bool:
				return wave is Array and wave.size() == 3 and wave.all(_is_number) and float(wave[1]) > 0.0)
	if DEFAULTS[key] is Array:
		return value is Array and value.size() == 2 and value.all(func(end: Variant) -> bool: return _is_number(end) and float(end) >= 0.0)
	return _is_number(value) and float(value) > 0.0


static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)
