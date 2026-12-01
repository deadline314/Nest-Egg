class_name UiSound
extends RefCounted
## 介面音效（BG-110）：介面事件（游標移動、確認、返回、不能用、面板開關、分頁、通知、任務更新、拾取、存檔…）對到聲音。
## 資料：data/audio/ui_sounds.json（事件 → 音效庫 id、音量、音高範圍、發聲上限）；新增事件只改資料。
## 走自己的匯流排（設定裡的「介面」音量）與自己的發聲位，不和戰鬥聲音搶，也不會被戰鬥聲音擠掉。
## 事件或音效缺了只記錄一次警告（指出是哪一筆）並安靜略過：少一個聲音不能讓介面出錯。
## 舊的呼叫 Sfx.play(&"ui_…") 也會轉到這裡（見 Sfx.play）。

const PATH := "res://data/audio/ui_sounds.json"
const DEFAULT_VOICES := 8
const MAX_VOICES := 16

static var _data: Dictionary = {}
static var _loaded := false
static var _players: Array[AudioStreamPlayer] = []
static var _next := 0
static var _reported: Dictionary = {}


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var json: JSON = load(PATH) as JSON if ResourceLoader.exists(PATH) else null
	if json == null or typeof(json.data) != TYPE_DICTIONARY or typeof((json.data as Dictionary).get("events")) != TYPE_DICTIONARY:
		_warn("load", "[UiSound] 讀不了介面音效資料：%s（需要 events 字典），介面暫時不發聲" % PATH)
		_data = {"events": {}}
		return
	_data = json.data


static func reload() -> void:
	_loaded = false
	_data = {}
	_ensure_loaded()


static func event_ids() -> Array:
	_ensure_loaded()
	return (_data.get("events", {}) as Dictionary).keys()


static func has_event(event: StringName) -> bool:
	_ensure_loaded()
	return (_data.get("events", {}) as Dictionary).has(String(event))


## 這個音效 id 是不是介面音效（走介面匯流排）。
static func owns(sound_id: StringName) -> bool:
	return String(sound_id).begins_with("ui_")


## 播一個介面事件；volume_db 是呼叫端的增減。回傳是否真的發聲（被上限擋掉、缺資料都回傳 false）。
static func play(event: StringName, volume_db := 0.0) -> bool:
	_ensure_loaded()
	var def: Variant = (_data.get("events", {}) as Dictionary).get(String(event))
	if typeof(def) != TYPE_DICTIONARY:
		_warn("event:" + String(event), "[UiSound] %s 沒有介面事件「%s」，這次不發聲" % [PATH, event])
		return false
	var d := def as Dictionary
	if not Sfx.limit_allows("ui:" + String(event), d.get("limit"), Time.get_ticks_msec()):
		return false
	var pitch: Array = d.get("pitch", [1.0, 1.0])
	var ratio := randf_range(float(pitch[0]), float(pitch[1])) if pitch.size() == 2 else 1.0
	return play_sound(StringName(str(d.get("sound", ""))), volume_db + float(d.get("volume_db", 0.0)), ratio)


## 直接播一個介面音效（音效庫 id）；Sfx.play 遇到 ui_ 開頭的 id 也轉到這裡。
static func play_sound(sound_id: StringName, volume_db := 0.0, pitch := 1.0) -> bool:
	if not Sfx.enabled or not AudioRelease.allows_playback() or not Sfx.is_inside_tree():
		return false
	Sfx.sound_played.emit(sound_id)
	var bank := Sfx.bank()
	var preview: Variant = Sfx.preview_stream(sound_id)
	var stream: AudioStream = null
	if preview != null:
		stream = preview
		volume_db += Sfx.preview_volume_db(sound_id)
	elif bank.has_files(sound_id):
		var variants := bank.variants(sound_id)
		stream = variants[Sfx._pick_variant("ui:" + String(sound_id), variants.size())]
		volume_db += bank.volume_db(sound_id)
	if stream == null:
		_warn("sound:" + String(sound_id), "[UiSound] 音效庫沒有介面音效「%s」（%s），這次不發聲" % [sound_id, PATH])
		return false
	var player := _voice()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = maxf(0.1, pitch)
	player.play()
	return true


## 拿一個發聲位：先找沒在播的，都在播就搶最早開始的那一個（介面聲都很短，被切掉的是快結束的）。
static func _voice() -> AudioStreamPlayer:
	if _players.is_empty() or not is_instance_valid(_players[0]):
		_players.clear()
		var bus := StringName(str(_data.get("bus", "UI")))
		if AudioServer.get_bus_index(bus) < 0:
			_warn("bus", "[UiSound] 沒有匯流排「%s」（%s），改用 SFX" % [bus, PATH])
			bus = Sfx.BUS
		for i in clampi(int(_data.get("voices", DEFAULT_VOICES)), 1, MAX_VOICES):
			var player := AudioStreamPlayer.new()
			player.bus = bus
			Sfx.add_child(player)
			_players.append(player)
	for step in _players.size():
		var i := (_next + step) % _players.size()
		if not _players[i].playing:
			_next = (i + 1) % _players.size()
			return _players[i]
	var stolen := _players[_next]
	_next = (_next + 1) % _players.size()
	return stolen


## 停掉所有介面音效並放開串流（Sfx.stop_all 一起呼叫：結束程序前 AudioRelease.settle 會等混音端放掉它們）。
static func stop_all() -> void:
	for player in _players:
		if is_instance_valid(player):
			player.stop()
			player.stream = null


## 資料檢查：回傳錯誤訊息清單（空 = 沒問題）。
static func validate() -> PackedStringArray:
	_ensure_loaded()
	var errors := PackedStringArray()
	if AudioServer.get_bus_index(StringName(str(_data.get("bus", "UI")))) < 0:
		errors.append("%s 的 bus「%s」不存在" % [PATH, _data.get("bus", "UI")])
	for event: String in (_data.get("events", {}) as Dictionary).keys():
		var def: Variant = _data["events"][event]
		if typeof(def) != TYPE_DICTIONARY:
			errors.append("%s 的事件「%s」不是字典" % [PATH, event])
			continue
		var sound := StringName(str((def as Dictionary).get("sound", "")))
		if not owns(sound) or not Sfx.bank().has_files(sound):
			errors.append("%s 的事件「%s」引用的「%s」不是音效庫裡的介面音效（ui_ 開頭）" % [PATH, event, sound])
		var pitch: Variant = (def as Dictionary).get("pitch", [1.0, 1.0])
		if typeof(pitch) != TYPE_ARRAY or (pitch as Array).size() != 2 or float(pitch[0]) <= 0.0 or float(pitch[0]) > float(pitch[1]):
			errors.append("%s 的事件「%s」的 pitch 要是 [最小, 最大]，且大於 0" % [PATH, event])
		errors.append_array(Sfx._limit_errors((def as Dictionary).get("limit"), "%s 的事件「%s」" % [PATH, event]))
	return errors


static func _warn(key: String, message: String) -> void:
	if _reported.has(key):
		return
	_reported[key] = true
	push_warning(message)
