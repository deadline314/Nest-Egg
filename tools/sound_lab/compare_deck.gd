class_name SoundLabCompareDeck
extends VBoxContainer
## 新舊對照台（NE-576）：把一個位置的幾個版本（舊的、現在、備選）排成幾列，同一時間只播一列，切換時立刻改播另一列。
## 每個版本是 {id, title, note, role, streams, volume_db, bus}；音量由呼叫端對齊好，這裡只負責播與顯示。
## 長的聲音（環境音、機械聲）切換時接著同一個時間點播，短的從頭播。

signal played(version_id: String)

## 超過這個長度的聲音，切換版本時從同一個時間點接下去。
const KEEP_POSITION_SECONDS := 2.0
## 波形最多解這麼長：環境音與音樂只看開頭。
const WAVE_SECONDS := 8.0
const REPEAT_COUNT := 6
const REPEAT_GAP := 0.28

var versions: Array[Dictionary] = []
var active_id := ""
var _lanes: Dictionary[String, SoundLabCompareLane] = {}
var _next_variant: Dictionary[String, int] = {}
var _player := AudioStreamPlayer.new()
var _repeat_left := 0
var _repeat_wait := 0.0
var _peak_cache: Dictionary[AudioStream, PackedFloat32Array] = {}


func _ready() -> void:
	add_theme_constant_override(&"separation", 6)
	add_child(_player, false, Node.INTERNAL_MODE_BACK)
	_player.finished.connect(_on_finished)
	set_process(false)


func _exit_tree() -> void:
	stop()


## 換成另一個位置的版本；preferred 是一開始選中的版本。
func set_versions(p_versions: Array[Dictionary], preferred := "now") -> void:
	stop()
	versions = p_versions.filter(func(v: Dictionary) -> bool: return not (v["streams"] as Array).is_empty())
	_lanes.clear()
	_next_variant.clear()
	_peak_cache.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var span := 0.25
	for version in versions:
		for stream: AudioStream in version["streams"]:
			span = maxf(span, minf(stream.get_length(), WAVE_SECONDS))
	for version in versions:
		var lane := SoundLabCompareLane.new()
		lane.title = version["title"]
		lane.note = version["note"]
		lane.role = version["role"]
		lane.span = span
		lane.tooltip_text = "播放「%s」\n%s" % [version["title"], version.get("tip", version["note"])]
		lane.variant_count = (version["streams"] as Array).size()
		lane.clicked.connect(play.bind(str(version["id"])))
		add_child(lane)
		_lanes[version["id"]] = lane
		_show_variant(version["id"], 0)
	select(preferred if _lanes.has(preferred) else (str(versions[0]["id"]) if not versions.is_empty() else ""))


func has_version(id: String) -> bool:
	return _lanes.has(id)


func version(id: String) -> Dictionary:
	for entry in versions:
		if entry["id"] == id:
			return entry
	return {}


func select(id: String) -> void:
	active_id = id
	for key in _lanes:
		_lanes[key].active = key == id
		_lanes[key].queue_redraw()


## 播某個版本（預設是選中的那個）；有好幾個變體時每按一次換下一個。回傳有沒有播出來。
func play(id := active_id) -> bool:
	_repeat_left = 0
	return _play(id, 0.0)


func _play(id: String, from: float) -> bool:
	var entry := version(id)
	if entry.is_empty() or not AudioRelease.allows_playback():
		return false
	_clear_playing()
	select(id)
	var streams: Array = entry["streams"]
	var index := int(_next_variant.get(id, 0)) % streams.size()
	_next_variant[id] = index + 1
	_show_variant(id, index)
	_player.stream = streams[index]
	_player.volume_db = float(entry["volume_db"])
	_player.bus = entry["bus"] if AudioServer.get_bus_index(entry["bus"]) >= 0 else &"SFX"
	_player.play(from)
	_lanes[id].playing = true
	set_process(true)
	played.emit(id)
	return true


## 空白鍵：在播就停，沒在播就播。
func toggle() -> void:
	if is_playing():
		stop()
	else:
		play()


## 換到上一個或下一個版本並立刻播。
func cycle(step: int) -> void:
	if versions.is_empty():
		return
	var ids := versions.map(func(v: Dictionary) -> String: return v["id"])
	var next: String = ids[posmod(ids.find(active_id) + step, ids.size())]
	var keep := _player.get_playback_position() if _player.playing and _player.stream.get_length() > KEEP_POSITION_SECONDS else 0.0
	_repeat_left = 0
	var streams: Array = version(next)["streams"]
	var length: float = (streams[int(_next_variant.get(next, 0)) % streams.size()] as AudioStream).get_length()
	_play(next, keep if keep < length else 0.0)


## 連續播幾次：聽變體輪播、會不會膩。
func play_repeat() -> void:
	if not play():
		return
	_repeat_left = REPEAT_COUNT - 1
	_repeat_wait = _repeat_interval()


## 槍聲、腳步這類短聲用固定間隔重疊；長的等它播完一段。
func _repeat_interval() -> float:
	return clampf(_player.stream.get_length() * 0.8, REPEAT_GAP, 1.5)


func stop() -> void:
	_repeat_left = 0
	_player.stop()
	_player.stream = null
	_clear_playing()


func is_playing() -> bool:
	return _player.playing


func playing_id() -> String:
	return active_id if _player.playing else ""


func _on_finished() -> void:
	if _repeat_left <= 0:
		_clear_playing()


func _clear_playing() -> void:
	set_process(_repeat_left > 0)
	for lane: SoundLabCompareLane in _lanes.values():
		if lane.playing:
			lane.playing = false
			lane.position_seconds = 0.0
			lane.queue_redraw()


func _process(delta: float) -> void:
	if _repeat_left > 0:
		_repeat_wait -= delta / maxf(Engine.time_scale, 0.01)
		if _repeat_wait <= 0.0:
			_repeat_left -= 1
			_play(active_id, 0.0)
			_repeat_wait = _repeat_interval()
	var lane: SoundLabCompareLane = _lanes.get(active_id)
	if lane != null and lane.playing:
		lane.position_seconds = _player.get_playback_position()
		lane.queue_redraw()


func _show_variant(id: String, index: int) -> void:
	var lane := _lanes[id]
	var stream: AudioStream = version(id)["streams"][index]
	lane.variant = index
	lane.length_seconds = stream.get_length()
	if not _peak_cache.has(stream):
		_peak_cache[stream] = wave_peaks(stream, SoundLabCompareLane.BINS, WAVE_SECONDS)
	lane.peaks = _peak_cache[stream]
	lane.queue_redraw()


## 把一段聲音解成 bins 個最大振幅（最多解 limit 秒），畫波形用；解不開回傳空陣列。
static func wave_peaks(stream: AudioStream, bins: int, limit: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var frames := int(minf(stream.get_length(), limit) * AudioServer.get_mix_rate())
	var playback := stream.instantiate_playback()
	if frames <= 0 or playback == null:
		return out
	out.resize(bins)
	playback.start(0.0)
	var done := 0
	while done < frames:
		var chunk := playback.mix_audio(1.0, mini(4096, frames - done))
		if chunk.is_empty():
			break
		for i in chunk.size():
			var bin := mini((done + i) * bins / frames, bins - 1)
			out[bin] = maxf(out[bin], absf(chunk[i].x))
		done += chunk.size()
	playback.stop()
	return out
