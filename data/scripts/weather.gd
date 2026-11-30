class_name Weather
extends RefCounted
## 每區的天氣（BG-101，設計見 design/22-living-scenes/WEATHER.md 第 3.1 節）。
## 資料：DATA_PATH，{"presets": {預設名: {欄位: 數值}}, "areas": {區域 id: {"preset": 預設名, 欄位: 覆蓋值}}}。
## 欄位（FIELDS）：
##   rain       雨勢 0~1（0＝不下、0.3＝小雨、0.55＝中雨＝原本的樣子、1＝暴雨）
##   swing      雨勢以一兩分鐘的週期在 ±這麼多之間起伏
##   wind       基準風（負＝往左吹），決定雨絲傾斜
##   gust       陣風：最強時風比基準多出這個比例
##   lightning  遠閃（只亮天空與遠景）每分鐘平均幾次；實際頻率再乘上色彩腳本時段的 lightning 倍率（白天、清晨是 0）
##   near       近閃（照亮場景）每分鐘平均幾次，只給第六章屋頂；預設都是 0，要用的區域在 areas 裡單獨寫
##   haze       雨霧：雨讓遠景與地面霧變濃的程度（BG-105；乘上當下雨勢，霧最多濃到光影設定的 1.5 倍）
##   wet        地面濕度：走道反光線、燈的倒影、倒映的強度（BG-105；雨停了也可以是濕的）
## 時段不在這裡存，一律讀色彩腳本（ColorScript.time_for）。
## 表上沒有的區域回傳空字典：呼叫端維持原本的樣子。資料寫錯時記錄是哪一區哪一項，該項退回中雨的值。

const DATA_PATH := "res://data/environment/weather.json"
## 每個欄位的 [下限, 上限]。
const FIELDS := {"rain": [0.0, 1.0], "swing": [0.0, 0.25], "wind": [-1.0, 1.0], "gust": [0.0, 1.0], "lightning": [0.0, 4.0], "near": [0.0, 2.0], "haze": [0.0, 1.0], "wet": [0.0, 1.0]}
## 退回用的安全值（中雨，和天氣資料出現以前的雨一樣）。
const FALLBACK := {"rain": 0.55, "swing": 0.12, "wind": 0.16, "gust": 0.55, "lightning": 0.0, "near": 0.0, "haze": 0.5, "wet": 0.85}

static var _presets: Dictionary = {}
static var _areas: Dictionary = {}
static var _loaded := false


## 區域的天氣（每個欄位都有值）；表上沒有的區域回傳空字典。
static func settings_for(area_id: StringName) -> Dictionary:
	_load()
	return _areas.get(String(area_id), {})


static func area_ids() -> PackedStringArray:
	_load()
	return PackedStringArray(_areas.keys())


static func preset(name: String) -> Dictionary:
	_load()
	return _presets.get(name, {})


## 這一區遠閃每分鐘幾次（已乘上時段倍率）；表上沒有的區域是 0（光影設定的閃電頻率不再讀取，BG-102）。
static func lightning_rate(area_id: StringName) -> float:
	return _rate(area_id, "lightning")


## 這一區近閃每分鐘幾次（已乘上時段倍率）；只有資料單獨寫了 near 的區域大於 0。
static func near_lightning_rate(area_id: StringName) -> float:
	return _rate(area_id, "near")


static func _rate(area_id: StringName, key: String) -> float:
	var weather := settings_for(area_id)
	if weather.is_empty():
		return 0.0
	var time := ColorScript.time_preset(ColorScript.time_for(area_id))
	return float(weather.get(key, 0.0)) * float(time.get("lightning", 1.0))


static func reload() -> void:
	_loaded = false
	_load()


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var raw: Variant = null
	if FileAccess.file_exists(DATA_PATH):
		raw = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	else:
		push_error("[Weather] 找不到天氣資料 %s，所有區域維持原本的雨" % DATA_PATH)
	use_data(raw, DATA_PATH)


## 換成另一份資料（測試用；壞資料也走同一條路）。
static func use_data(raw: Variant, source := "data") -> void:
	_loaded = true
	_presets.clear()
	_areas.clear()
	if not raw is Dictionary or not (raw as Dictionary).get("presets") is Dictionary or not (raw as Dictionary).get("areas") is Dictionary:
		if raw != null:
			push_error("[Weather] %s 必須是 {\"presets\": {...}, \"areas\": {...}}，所有區域維持原本的雨" % source)
		return
	var presets: Dictionary = raw["presets"]
	for name: Variant in presets:
		_presets[str(name)] = _resolve(FALLBACK, presets[name], "%s 的預設 %s" % [source, name])
	var areas: Dictionary = raw["areas"]
	for area: Variant in areas:
		var entry: Variant = areas[area]
		var where := "%s 的區域 %s" % [source, area]
		if not entry is Dictionary:
			push_error("[Weather] %s 不是物件，改用中雨" % where)
			_areas[str(area)] = FALLBACK.duplicate()
			continue
		var base: Dictionary = FALLBACK
		var preset_name: Variant = (entry as Dictionary).get("preset", "")
		if _presets.has(str(preset_name)):
			base = _presets[str(preset_name)]
		else:
			push_error("[Weather] %s 的 preset「%s」不存在，改用中雨" % [where, preset_name])
		_areas[str(area)] = _resolve(base, entry, where)


## base 的複本再套上 overrides 裡寫到的欄位；不認得或超出範圍的欄位記錄並保留 base 的值。
static func _resolve(base: Dictionary, overrides: Variant, where: String) -> Dictionary:
	var result := base.duplicate()
	if not overrides is Dictionary:
		push_error("[Weather] %s 不是物件，改用中雨" % where)
		return result
	for key: Variant in overrides:
		if key == "preset":
			continue
		var value: Variant = overrides[key]
		if not FIELDS.has(key):
			push_error("[Weather] %s 的欄位 %s 不認得，略過" % [where, key])
			continue
		var limits: Array = FIELDS[key]
		if not (value is float or value is int) or not is_finite(float(value)) or float(value) < limits[0] or float(value) > limits[1]:
			push_error("[Weather] %s 的 %s 要是 %s~%s 的數字（%s），改用 %s" % [where, key, limits[0], limits[1], value, result[key]])
			continue
		result[key] = float(value)
	return result
