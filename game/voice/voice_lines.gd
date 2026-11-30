class_name VoiceLines
extends RefCounted
## 每一句台詞的配音資訊（design/23-dialogue-voice/DESIGN.md §3、§5）：音檔名與語氣。
## 清單由 tools/story/vo_script.py 產生（data/voice/lines/<章>.json），用「場景＋台詞」對回去，三種語言的台詞都對得到同一句；
## 清單裡沒有的句子（剛改字、還沒重產）沒有音檔名，語氣從標點推。
## 真人語音：audio/vo/<語言>/<章>/<音檔名>.ogg（.wav、.mp3 也可以），目前語言沒有就找中文；有就播檔，沒有用電子音。

const LINES_DIR := "res://data/voice/lines"
const EXTENSIONS: PackedStringArray = ["ogg", "wav", "mp3"]
const VO_FALLBACK_LANGUAGE := "zh"

## 真人語音的根目錄（測試可以換成 user://）。
static var vo_root := "res://audio/vo"
## 章 -> 場景 -> { 台詞: [音檔名, 語氣] }
static var _chapters: Dictionary = {}
## "語言/章/音檔名" -> AudioStream 或 null（找過沒有）。
static var _streams: Dictionary = {}


## 這一句的配音資訊：{audio, tone}；清單裡沒有時回傳空字典。
static func entry(chapter: String, scene_id: String, text: String) -> Dictionary:
	if chapter.is_empty() or scene_id.is_empty():
		return {}
	var scenes := _chapter(chapter)
	var lines: Variant = scenes.get(scene_id)
	if not lines is Dictionary:
		return {}
	var hit: Variant = (lines as Dictionary).get(text)
	if not hit is Array:
		return {}
	return {"audio": str(hit[0]), "tone": hit[1]}


## 這一句的語氣：清單裡有就用清單的（標記或推定），沒有從標點與說話風格推。
static func tone_of(line: Dictionary, style := "") -> VoiceTone:
	var tone: Variant = line.get("tone")
	if tone is Dictionary:
		var t := VoiceTone.from_dict(tone, "%s/%s" % [line.get("chapter", ""), line.get("vo", "")])
		if style == "whisper" and t.volume == "normal":
			t.volume = "whisper"
		return t
	return VoiceTone.infer(str(line.get("text", "")), style)


## 真人語音；沒有就回傳 null。
static func vo_stream(chapter: String, audio: String, language := "") -> AudioStream:
	if chapter.is_empty() or audio.is_empty():
		return null
	var wanted := language if not language.is_empty() else Story.language
	for lang in [wanted, VO_FALLBACK_LANGUAGE]:
		var stream := _find_stream(lang, chapter, audio)
		if stream != null:
			return stream
		if lang == VO_FALLBACK_LANGUAGE:
			break
	return null


static func _find_stream(lang: String, chapter: String, audio: String) -> AudioStream:
	var key := "%s/%s/%s" % [lang, chapter, audio]
	if _streams.has(key):
		return _streams[key]
	var found: AudioStream = null
	for ext in EXTENSIONS:
		var path := "%s/%s/%s/%s.%s" % [vo_root, lang, chapter, audio, ext]
		if vo_root.begins_with("res://"):
			if not ResourceLoader.exists(path):
				continue
			found = load(path) as AudioStream
		elif FileAccess.file_exists(path):
			found = _load_file(path, ext) if _looks_like(path, ext) else null
		else:
			continue
		if found == null:
			push_error("[Voice] 真人語音 %s 讀不到或格式不對，這一句改用電子音" % path)
		break
	_streams[key] = found
	return found


## 先看檔頭像不像這種格式（壞檔不交給解碼器，避免引擎層的錯誤）。
static func _looks_like(path: String, ext: String) -> bool:
	var head := FileAccess.get_file_as_bytes(path).slice(0, 4)
	if head.size() < 4:
		return false
	match ext:
		"ogg": return head.get_string_from_ascii() == "OggS"
		"wav": return head.get_string_from_ascii() == "RIFF"
		"mp3": return head.slice(0, 3).get_string_from_ascii() == "ID3" or (head[0] == 0xFF and (head[1] & 0xE0) == 0xE0)
	return false


static func _load_file(path: String, ext: String) -> AudioStream:
	match ext:
		"ogg": return AudioStreamOggVorbis.load_from_file(path)
		"wav": return AudioStreamWAV.load_from_file(path)
		"mp3": return AudioStreamMP3.load_from_file(path)
	return null


static func _chapter(chapter: String) -> Dictionary:
	if _chapters.has(chapter):
		return _chapters[chapter]
	var result := {}
	var path := "%s/%s.json" % [LINES_DIR, chapter]
	if ResourceLoader.exists(path):
		var json := load(path) as JSON
		var data: Variant = json.data if json != null else null
		if data is Dictionary and (data as Dictionary).get("scenes") is Dictionary:
			result = _index(data["scenes"])
		else:
			push_error("[Voice] 配音清單 %s 讀不懂（要有 scenes），這一章用推定的語氣、沒有音檔名" % path)
	_chapters[chapter] = result
	return result


## 清單的每一句：[音檔名, 中文, 日文, 英文, 語氣]；三種語言的台詞都指到同一筆。
static func _index(scenes: Dictionary) -> Dictionary:
	var result := {}
	for scene_id: Variant in scenes:
		var table := {}
		var rows: Variant = scenes[scene_id]
		if not rows is Array:
			continue
		for row: Variant in rows:
			if not row is Array or (row as Array).size() < 5:
				continue
			var hit := [str(row[0]), row[4]]
			for k in range(1, 4):
				var text := str(row[k])
				if not text.is_empty() and not table.has(text):
					table[text] = hit
		result[str(scene_id)] = table
	return result


static func reset() -> void:
	_chapters.clear()
	_streams.clear()
	vo_root = "res://audio/vo"
