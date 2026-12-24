class_name HitSpace
extends RefCounted
## 命中聲在場景裡的位置（NE-600）：依離主角的距離選匯流排（近乾遠濕、遠的悶）與音量，連續命中後面幾下變小，
## 並讓命中聲接在自己的槍聲後面。殘響的樣子跟著光影區段走（和環境音同一個 EventBus.zone_changed）。
## 資料：data/audio/hit_space.json；讀不到時記錄一次，命中聲照原樣播。

const PATH := "res://data/audio/hit_space.json"
const TAG := "HitSpace"

static var _data: Dictionary = {}
static var _loaded := false
static var _space := ""
static var _last_hit_msec := -100000
static var _repeats := 0
static var _last_shot_msec := -100000


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_data = AudioData.read_root(PATH, TAG, PackedStringArray(["spaces", "zones"]), false)


## 自己開槍的那一刻（player.gd）。
static func shot_fired() -> void:
	_last_shot_msec = GameClock.msec()


static func reset() -> void:
	_last_hit_msec = -100000
	_last_shot_msec = -100000
	_repeats = 0


## 在 position 命中時的播放設定：{bus, volume_db, delay}，給 Sfx.play_event／play_named。after_own_shot＝玩家自己的子彈；bursts＝false 時不受連續命中影響（擊殺）。
static func at(position: Vector2, after_own_shot := false, bursts := true) -> Dictionary:
	_ensure_loaded()
	var now := GameClock.msec()
	var distance := _distance(position)
	var delay := 0.0
	if after_own_shot:
		delay = maxf(0.0, float(_data.get("after_shot", 0.0)) - float(now - _last_shot_msec) * 0.001)
	return {"bus": band_for(distance), "volume_db": distance_db(distance) + (_repeat_db(now) if bursts else 0.0), "delay": delay}


static func _distance(position: Vector2) -> float:
	var tree := Engine.get_main_loop() as SceneTree
	var listener := tree.get_first_node_in_group(&"player") as Node2D if tree != null else null
	return listener.global_position.distance_to(position) if listener != null else 0.0


## 這個距離走哪一條匯流排。
static func band_for(distance: float) -> StringName:
	_ensure_loaded()
	for band: Dictionary in _data.get("bands", []):
		if distance <= float(band.get("within", INF)):
			return StringName(str(band.get("bus", "")))
	return &""


static func distance_db(distance: float) -> float:
	_ensure_loaded()
	var def: Dictionary = _data.get("distance", {})
	var beyond := maxf(0.0, distance - float(def.get("quiet_from", 0.0)))
	return maxf(float(def.get("max_db", 0.0)), beyond * 0.01 * float(def.get("per_100px_db", 0.0)))


## 短時間內連續命中：每一下比前一下再小一點；同一瞬間的（霰彈、一刀掃到多人）算同一下。
static func _repeat_db(now: int) -> float:
	var def: Dictionary = _data.get("repeat", {})
	var gap := float(now - _last_hit_msec) * 0.001
	if gap >= float(def.get("same_moment", 0.0)):
		_repeats = _repeats + 1 if gap <= float(def.get("window", 0.0)) else 0
		_last_hit_msec = now
	return maxf(float(def.get("max_db", 0.0)), float(_repeats) * float(def.get("step_db", 0.0)))


static func space_for(zone_id: StringName) -> String:
	_ensure_loaded()
	return str((_data.get("zones", {}) as Dictionary).get(String(zone_id), _data.get("default", "")))


## 換區段：把每條命中匯流排的殘響調成那個空間的樣子。
static func apply_zone(zone_id: StringName) -> void:
	var name := space_for(zone_id)
	var space: Dictionary = (_data.get("spaces", {}) as Dictionary).get(name, {})
	if name == _space or space.is_empty():
		return
	_space = name
	for band: Dictionary in _data.get("bands", []):
		var reverb := reverb_of(StringName(str(band.get("bus", ""))))
		if reverb == null:
			continue
		reverb.room_size = float(space.get("room_size", 0.4))
		reverb.damping = float(space.get("damping", 0.6))
		reverb.hipass = float(space.get("hipass", 0.0))
		reverb.predelay_msec = float(space.get("predelay_msec", 20.0))
		reverb.predelay_feedback = 0.0
		reverb.dry = float(band.get("dry", 1.0))
		reverb.wet = float(space.get("wet", 0.1)) * float(band.get("wet", 1.0))


static func current_space() -> String:
	return _space


static func reverb_of(bus: StringName) -> AudioEffectReverb:
	var index := AudioServer.get_bus_index(bus)
	for i in (AudioServer.get_bus_effect_count(index) if index >= 0 else 0):
		var effect := AudioServer.get_bus_effect(index, i) as AudioEffectReverb
		if effect != null:
			return effect
	return null


## 資料檢查：回傳錯誤訊息清單（空 = 沒問題）。
static func validate() -> PackedStringArray:
	_ensure_loaded()
	var errors := PackedStringArray()
	var bands: Array = _data.get("bands", [])
	if bands.is_empty():
		errors.append("%s 沒有 bands" % PATH)
	for band: Dictionary in bands:
		if reverb_of(StringName(str(band.get("bus", "")))) == null:
			errors.append("%s 的匯流排「%s」不存在或沒有殘響（data/audio/mix.json）" % [PATH, band.get("bus", "")])
	var spaces: Dictionary = _data.get("spaces", {})
	var zones: Dictionary = _data.get("zones", {})
	if not spaces.has(str(_data.get("default", ""))):
		errors.append("%s 的 default「%s」不在 spaces 裡" % [PATH, _data.get("default", "")])
	for zone: String in zones.keys():
		if not spaces.has(str(zones[zone])):
			errors.append("%s 的區段「%s」指到不存在的空間「%s」" % [PATH, zone, zones[zone]])
	return errors
