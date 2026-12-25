extends Node
## 錄影時把每一個響起來的音效記下來（tools/screenshot.tscn 加 --sound-log）：第幾格、音效名稱、音量、音高、匯流排、檔案。
## 錄好的無聲影片可以照這份紀錄把聲音疊回去，也可以把其中一種換成別的版本來比較，不用每個版本重錄一次。
## 每行：SOUND <格> <音效> <分貝> <音高> <匯流排> <檔案>；介面音效走自己的發聲位，只有前兩欄。

var _seen: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Sfx.sound_played.connect(func(id: StringName) -> void: _write.call_deferred(id, Engine.get_frames_drawn()))


func _write(id: StringName, frame: int) -> void:
	if UiSound.owns(id):
		print("SOUND %d %s" % [frame, id])
		return
	for i in Sfx._players.size():
		var key := "%d:%d" % [i, Sfx._voice_end_msec[i]]
		if Sfx._voice_sound[i] != id or _seen.has(key) or not Sfx._players[i].playing:
			continue
		_seen[key] = true
		var voice: AudioStreamPlayer = Sfx._players[i]
		print("SOUND %d %s %.2f %.3f %s %s" % [frame, id, voice.volume_db, voice.pitch_scale, voice.bus, voice.stream.resource_path])
