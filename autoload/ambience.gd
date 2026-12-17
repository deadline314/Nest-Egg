extends Node
## 環境音：依光影區段（EventBus.zone_changed）播放雨聲、風聲、機械嗡鳴等底噪，掛在 Ambience 匯流排。
## 資料 data/audio/ambience.json：profiles 以光影設定 id 為鍵，每個 profile 最多 MAX_LAYERS 層（sound 是音效庫的 id，volume_db 微調）；
## 沒寫的區段用 default。換區段時舊的淡出、新的淡入；音效庫沒有那個檔案時記錄一次並略過（該層無聲）。

## 一層環境音開始播放時送出（音效庫的 id）；實驗室用它記錄「這個區段實際響了哪些環境音」。
signal layer_started(sound: StringName)

const PATH := "res://data/audio/ambience.json"
const BUS := &"Ambience"
const MAX_LAYERS := 3
const TAG := "Ambience"

var enabled := true
var _layers: Array[CrossfadePlayer] = []
var _profiles: Dictionary = {}
var _default: Array = []
var _fade := 2.0
var _zone: StringName = &""
var _only_sound: StringName = &""
var _mix_owner: Node
## 天氣接手的環境音（BG-106，WeatherAudio）：依光影區段播放時略過它們，雨聲與風聲改跟著雨勢與遮蔽走。
var _weather_owned := PackedStringArray()
## 會動的場景部件的定點迴圈（BG-131）：部件在 _ready 時登記。
var prop_loops: PropLoops


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in MAX_LAYERS:
		var layer := CrossfadePlayer.new(BUS)
		add_child(layer)
		_layers.append(layer)
	prop_loops = PropLoops.new()
	prop_loops.name = "PropLoops"
	add_child(prop_loops)
	load_data()
	EventBus.zone_changed.connect(set_zone)


func load_data(fresh := false) -> void:
	_profiles = {}
	_default = []
	var root := AudioData.read_root(PATH, TAG, PackedStringArray(["profiles"]), fresh)
	if root.is_empty():
		return
	_profiles = root["profiles"]
	_default = root.get("default", []) if typeof(root.get("default", [])) == TYPE_ARRAY else []
	_fade = clampf(float(root.get("fade", 2.0)), 0.0, 10.0)


## 切到某個區段的環境音（空 id = 離開關卡，全部淡出）。
func set_zone(zone_id: StringName) -> void:
	if not AudioRelease.allows_playback(): return
	_zone = zone_id
	_apply_zone()


## 保留本區域的指定環境音。忽略遺失的音源，維持原本的環境音。
func restrict_layers(owner: Node, sound: StringName) -> void:
	if not Sfx.bank().has_files(sound):
		AudioData.report("ambience:" + String(sound), "[%s] 過場指定的環境音「%s」缺少音檔" % [TAG, sound])
		return
	_mix_owner = owner
	_only_sound = sound
	_apply_zone()


## 天氣接手這些環境音（空陣列＝交還）。過場指定只留某一個環境音時不受影響。
func set_weather_owned(sounds: PackedStringArray) -> void:
	if sounds == _weather_owned:
		return
	_weather_owned = sounds
	_apply_zone()


## 過場目前只留哪一個環境音（沒有限制時是空的）。
func restricted_sound() -> StringName:
	return _only_sound


func release_layers(owner: Node) -> void:
	if _mix_owner != owner:
		return
	_mix_owner = null
	_only_sound = &""
	# 連續過場可先接手同一層，避免切段時重啟市集音軌。
	_apply_zone.call_deferred()


func _apply_zone() -> void:
	if not enabled or not AudioRelease.allows_playback():
		return
	var wanted := layers_for(_zone) if _zone != &"" else []
	if not _weather_owned.is_empty() and _only_sound == &"":
		wanted = wanted.filter(func(entry: Dictionary) -> bool: return not _weather_owned.has(str(entry.get("sound", ""))))
	var fade_out := 0.0 if _only_sound != &"" else _fade
	for i in _layers.size():
		var layer := _layers[i]
		if i >= wanted.size():
			layer.stop(fade_out)
			continue
		var entry: Dictionary = wanted[i]
		var sound := StringName(str(entry.get("sound", "")))
		if _only_sound != &"" and sound != _only_sound:
			layer.stop(0.0)
			continue
		var stream := _stream_for(sound)
		if stream == null:
			layer.stop(fade_out)
			continue
		layer.play(stream, float(entry.get("volume_db", 0.0)) + Sfx.bank().volume_db(sound), _fade, fade_out, true)
		if _only_sound != &"":
			layer.stop_retiring_voices()
		layer_started.emit(sound)


## 這個區段要播的層（區段沒有登記時用 default）。
func layers_for(zone_id: StringName) -> Array:
	var raw: Variant = _profiles.get(String(zone_id), _default)
	var result: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return result
	for entry: Variant in raw:
		if typeof(entry) == TYPE_DICTIONARY and result.size() < MAX_LAYERS:
			result.append(entry)
	return result


func current_zone() -> StringName:
	return _zone


func playing_layers() -> int:
	var count := 0
	for layer in _layers:
		count += 1 if layer.is_playing() else 0
	return count


func layer_player(index: int) -> CrossfadePlayer:
	return _layers[index]


func stop_all(fade := 0.0) -> void:
	for layer in _layers:
		layer.stop(fade)
	if is_instance_valid(prop_loops):
		prop_loops.stop_all()


func _stream_for(sound: StringName) -> AudioStream:
	var variants := Sfx.bank().variants(sound)
	if variants.is_empty():
		AudioData.report("ambience:" + String(sound), "[%s] 環境音「%s」在音效庫沒有可用的檔案（%s），該層無聲" % [TAG, sound, PATH])
		return null
	return variants[0]


## 資料檢查：回傳錯誤訊息清單（空 = 沒問題）。
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	var all: Dictionary = _profiles.duplicate()
	all["default"] = _default
	for id: String in all.keys():
		var raw: Variant = all[id]
		if typeof(raw) != TYPE_ARRAY:
			errors.append("%s 的「%s」要是陣列" % [PATH, id])
			continue
		if (raw as Array).size() > MAX_LAYERS:
			errors.append("%s 的「%s」最多 %d 層（現在 %d）" % [PATH, id, MAX_LAYERS, (raw as Array).size()])
		for entry: Variant in raw:
			if typeof(entry) != TYPE_DICTIONARY or not (entry as Dictionary).has("sound"):
				errors.append("%s 的「%s」有項目缺少 sound" % [PATH, id])
			elif not Sfx.bank().has_files(StringName(str((entry as Dictionary)["sound"]))):
				errors.append("%s 的「%s」引用音效庫沒有檔案的環境音「%s」" % [PATH, id, (entry as Dictionary)["sound"]])
	return errors
