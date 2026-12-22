class_name SoundLabOldSounds
extends RefCounted
## 換掉之前的聲音（NE-576）：tools/sound_lab/compare/replaced/ 的 index.json 與舊檔，由 tools/audio/replaced_sounds.py 維護。
## 只給實驗室對照，遊戲與匯出都不用。match_db 是讓舊檔和新檔一樣大聲要加的分貝，新舊切換時才不會因為音量不同而聽錯。

const DIR := "res://tools/sound_lab/compare/replaced/"

var dir: String
var _index: Dictionary = {}
var _streams: Dictionary = {}


func _init(p_dir := DIR) -> void:
	dir = p_dir
	var path := dir + "index.json"
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) == TYPE_DICTIONARY and typeof((parsed as Dictionary).get("sounds")) == TYPE_DICTIONARY:
		_index = parsed["sounds"]
	else:
		push_error("音效實驗室：%s 格式不對（要有 sounds 字典），新舊對照先停用" % path)


func has(sound_id: String) -> bool:
	return _index.has(sound_id)


## 舊音當時用的素材編號。
func assets(sound_id: String) -> Array:
	return (_index.get(sound_id, {}) as Dictionary).get("assets", [])


func match_db(sound_id: String) -> float:
	return float((_index.get(sound_id, {}) as Dictionary).get("match_db", 0.0))


## 舊檔（第一次用到才讀）；讀不到的檔記錄路徑並略過。
func streams(sound_id: String) -> Array[AudioStream]:
	if not _streams.has(sound_id):
		var loaded: Array[AudioStream] = []
		for file: Variant in (_index.get(sound_id, {}) as Dictionary).get("files", []):
			var stream := AudioStreamOggVorbis.load_from_file(dir + str(file)) if FileAccess.file_exists(dir + str(file)) else null
			if stream != null:
				loaded.append(stream)
			else:
				push_error("音效實驗室：讀不到「%s」的舊檔 %s%s" % [sound_id, dir, file])
		_streams[sound_id] = loaded
	return _streams[sound_id]
