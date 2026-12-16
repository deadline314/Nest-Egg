class_name PropBrushSounds
extends RefCounted
## 會晃的擺設被玩家穿過時的碰觸聲（BG-125）。資料 data/audio/prop_brush.json：擺設 id → 材質 → 聲音事件，
## 以及穿過速度對應的音量。資料壞掉時記錄一次錯誤並不出聲，擺設照常會晃。

const PATH := "res://data/audio/prop_brush.json"

static var _root: Dictionary = {}
static var _loaded := false
## 擺設 id → 聲音事件（空＝不出聲），每種擺設只解析一次。
static var _events: Dictionary = {}


static func _ensure_loaded(fresh := false) -> void:
	if _loaded and not fresh:
		return
	_loaded = true
	_events.clear()
	_root = AudioData.read_root(PATH, "PropBrushSounds", PackedStringArray(["kinds", "props"]), fresh)


static func reload_data() -> void:
	_ensure_loaded(true)


## 擺設的材質：props 寫明的優先，再依 keywords 由上往下找（名稱片段要從底線後開始，street 不會被當成 tree），
## 都不符用 default。
static func kind_for(prop_id: StringName) -> String:
	_ensure_loaded()
	var id := String(prop_id)
	var props: Dictionary = _root.get("props", {})
	if props.has(id):
		return str(props[id])
	var padded := "_" + id
	var keywords: Variant = _root.get("keywords", [])
	for pair: Variant in (keywords as Array if typeof(keywords) == TYPE_ARRAY else []):
		if typeof(pair) == TYPE_ARRAY and (pair as Array).size() == 2 and padded.contains("_" + str(pair[0])):
			return str(pair[1])
	return str(_root.get("default", "none"))


## 擺設被碰到時要播的聲音事件；空字串＝不出聲。
static func event_for(prop_id: StringName) -> StringName:
	_ensure_loaded()
	if not _events.has(prop_id):
		var kinds: Dictionary = _root.get("kinds", {})
		var kind := kind_for(prop_id)
		if not kinds.has(kind):
			AudioData.report("brush:" + kind, "[PropBrushSounds] %s 沒有材質「%s」（擺設 %s），這件不出聲" % [PATH, kind, prop_id])
		_events[prop_id] = StringName(str(kinds.get(kind, "")))
	return _events[prop_id]


## 穿過的力道（滿推力的比例）對應的音量；太輕回傳 NAN（不出聲）。
static func volume_for(strength: float) -> float:
	_ensure_loaded()
	var low := float(_root.get("min_strength", 0.15))
	var s := absf(strength)
	if not is_finite(s) or s < low:
		return NAN
	var t := clampf((s - low) / maxf(1.0 - low, 0.01), 0.0, 1.0)
	return lerpf(float(_root.get("quiet_db", -14.0)), float(_root.get("loud_db", -6.0)), t)


## 同一件擺設兩次碰觸聲之間至少隔幾毫秒。
static func cooldown_ms() -> int:
	_ensure_loaded()
	return int(float(_root.get("cooldown", 0.8)) * 1000.0)


## 資料檢查：回傳錯誤訊息清單（空＝沒問題）。has_event 判斷聲音事件存不存在。
static func validate(has_event: Callable) -> PackedStringArray:
	_ensure_loaded(true)
	var errors := PackedStringArray()
	if _root.is_empty():
		return PackedStringArray(["%s 讀不到或缺少 kinds／props" % PATH])
	var kinds: Dictionary = _root["kinds"]
	for kind: String in kinds:
		var event := str(kinds[kind])
		if not event.is_empty() and not has_event.call(StringName(event)):
			errors.append("%s 的材質「%s」引用不存在的聲音事件「%s」" % [PATH, kind, event])
	var named: Array = [["default", _root.get("default")]]
	for id: String in _root["props"]:
		named.append(["props.%s" % id, _root["props"][id]])
	var keywords: Variant = _root.get("keywords", [])
	if typeof(keywords) != TYPE_ARRAY:
		errors.append("%s 的 keywords 要是 [[名稱片段, 材質], …]" % PATH)
		keywords = []
	for n in (keywords as Array).size():
		var pair: Variant = keywords[n]
		if typeof(pair) != TYPE_ARRAY or (pair as Array).size() != 2 or str(pair[0]).is_empty():
			errors.append("%s 的 keywords 第 %d 項要是 [名稱片段, 材質]" % [PATH, n + 1])
			continue
		named.append(["keywords 第 %d 項（%s）" % [n + 1, pair[0]], pair[1]])
	for entry: Array in named:
		if not kinds.has(str(entry[1])):
			errors.append("%s 的 %s 寫了不存在的材質「%s」" % [PATH, entry[0], entry[1]])
	var low := float(_root.get("min_strength", -1.0))
	if low < 0.0 or low >= 1.0:
		errors.append("%s 的 min_strength 要在 0～1 之間（不含 1）" % PATH)
	if float(_root.get("quiet_db", 1.0)) > float(_root.get("loud_db", 0.0)) or float(_root.get("loud_db", 1.0)) > 0.0:
		errors.append("%s 的 quiet_db 要不大於 loud_db，且 loud_db 不大於 0" % PATH)
	if float(_root.get("cooldown", -1.0)) < 0.0:
		errors.append("%s 的 cooldown 要是不小於 0 的秒數" % PATH)
	return errors
