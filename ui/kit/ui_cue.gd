class_name UiCue
extends RefCounted
## 介面事件（NE-511）：共用元件在每個有意義的時刻呼叫 UiCue.fire(事件)，聲音與其他觀察者（測試、紀錄）都從這裡接。
## 事件表在 data/ui/ui_cues.json 與 design/22-living-scenes/UI_SYSTEM.md 的「介面事件」。
## 介面音效（BG-110，UiSound）有同名事件就由它播（介面匯流排、自己的發聲位與音量）；否則有同名的聲音事件（Sfx.has_event）就播它，
## 沒有就播表上的 fallback 既有音效，都沒有就安靜；未知的事件名記錄一次錯誤。

const PATH := "res://data/ui/ui_cues.json"

static var _table: Dictionary = {}
static var _last: Dictionary = {}
static var _reported: Dictionary = {}
static var _emitter: _Emitter


static func fire(cue: StringName, source: Node = null) -> void:
	var entry: Variant = _cues().get(String(cue))
	if not entry is Dictionary:
		if not _reported.has(cue):
			_reported[cue] = true
			push_error("[UiCue] %s 沒有介面事件「%s」" % [PATH, cue])
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(cue, -10.0)) < float((entry as Dictionary).get("min_interval", 0.0)):
		return
	_last[cue] = now
	_signal().emit(cue, source)
	if UiSound.has_event(cue):
		UiSound.play(cue)
		return
	var volume := float((entry as Dictionary).get("volume_db", 0.0))
	if Sfx.has_event(cue):
		Sfx.play_event(cue, {"volume_db": volume})
		return
	var fallback := StringName(str((entry as Dictionary).get("fallback", "")))
	if fallback != &"" and Sfx.has_sound(fallback):
		Sfx.play(fallback, volume, 0.0)


## 所有事件名（測試與規範表用）。
static func names() -> PackedStringArray:
	return PackedStringArray(_cues().keys())


## 事件被觸發時通知（Callable 收到 事件名、來源）。
static func connect_listener(listener: Callable) -> void:
	if not _signal().is_connected(listener):
		_signal().connect(listener)


static func disconnect_listener(listener: Callable) -> void:
	if _signal().is_connected(listener):
		_signal().disconnect(listener)


static func _signal() -> Signal:
	if _emitter == null:
		_emitter = _Emitter.new()
	return _emitter.cue


static func _cues() -> Dictionary:
	if _table.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary and (parsed as Dictionary).get("cues") is Dictionary:
			_table = (parsed as Dictionary)["cues"]
		else:
			push_error("[UiCue] %s：讀不到或缺少 cues 物件，介面事件全部安靜。" % PATH)
			_table = {"_empty": true}
	return _table


class _Emitter extends RefCounted:
	signal cue(name: StringName, source: Node)
