class_name VoiceProfile
extends RefCounted
## 一個講者的說話聲設定（design/23-dialogue-voice/DESIGN.md §2）：資料在 data/voice/voices.json，一個講者 id 一筆。
## 沒有那一筆的講者依 id 算穩定的預設值（同一個 id 每次一樣、不同 id 幾乎不會一樣）；
## 不唸出來的講者（標籤、紙本、終端畫面）沒有聲音。資料錯時記錄錯誤（檔案、講者、欄位）並用預設值。

const PATH := "res://data/voice/voices.json"
## 不會被唸出來的講者（和 tools/story/voice_pattern_scan.py 的 UNVOICED 同一份）。
const UNVOICED: PackedStringArray = ["label", "panel", "note", "terminal", "factory_terminal"]
const ENDINGS: PackedStringArray = ["fall", "rise", "flat"]
const CHANNELS: PackedStringArray = ["", "radio"]
## 數值欄位的 [最小, 最大, 預設]。
const RANGES := {
	"f0": [70.0, 400.0, 160.0],
	"range": [0.0, 12.0, 4.0],
	"jitter": [0.0, 2.0, 0.3],
	"formant": [0.8, 1.5, 1.05],
	"breath": [0.0, 1.0, 0.15],
	"bright": [0.0, 1.0, 0.5],
	"rate": [0.5, 2.0, 1.0],
	"syllable": [0.05, 0.25, 0.1],
	"machine": [0.0, 1.0, 0.08],
	"volume_db": [-12.0, 6.0, 0.0],
}
## 沒有設定時挑的六種類型：[基頻, 共振峰, 氣聲, 速度]。
const ARCHETYPES := [
	[105.0, 0.95, 0.22, 0.95],  # 成年男低
	[132.0, 1.0, 0.15, 1.05],  # 成年男中
	[212.0, 1.15, 0.13, 1.0],  # 成年女
	[186.0, 1.09, 0.28, 0.85],  # 年長女
	[122.0, 0.97, 0.3, 0.85],  # 年長男
	[150.0, 1.1, 0.12, 1.15],  # 少年
]
const MACHINE := {"f0": 180.0, "range": 1.0, "jitter": 0.05, "formant": 1.1, "breath": 0.03, "bright": 0.65, "machine": 0.7, "ending": "flat"}

var id := ""
var f0 := 160.0
var range_st := 4.0
var jitter := 0.3
var formant := 1.05
var breath := 0.15
var bright := 0.5
var rate := 1.0
var syllable := 0.1
var machine := 0.08
var volume_db := 0.0
var ending := "fall"
## "radio"：這個人永遠在耳機裡。
var channel := ""
## 是設定檔裡的一筆（false＝依 id 算的預設）。
var authored := false

static var _table: Dictionary = {}
static var _loaded := false
static var _cache: Dictionary[String, VoiceProfile] = {}
## 資料檢查的結果（載入時順便記下，測試讀它）。
static var load_errors: PackedStringArray = []


## 這個講者的設定；不唸出來的講者回傳 null。
static func for_speaker(speaker_id: String, formal := false) -> VoiceProfile:
	if speaker_id.is_empty() or UNVOICED.has(speaker_id):
		return null
	var key := speaker_id + ("|formal" if formal else "")
	if _cache.has(key):
		return _cache[key]
	_ensure_loaded()
	var profile: VoiceProfile
	if _table.has(speaker_id):
		profile = from_dict(speaker_id, _table[speaker_id], PATH)
		profile.authored = true
	else:
		profile = fallback(speaker_id, formal)
	_cache[key] = profile
	return profile


static func is_voiced(speaker_id: String) -> bool:
	return not speaker_id.is_empty() and not UNVOICED.has(speaker_id)


## 依 id 算的穩定預設值。formal（系統、廣播、看板）用機器類型。
static func fallback(speaker_id: String, formal := false) -> VoiceProfile:
	var p := VoiceProfile.new()
	p.id = speaker_id
	var h := hash_of(speaker_id)
	if formal:
		p._apply(MACHINE, "", false)
		p.f0 *= 0.9 + 0.2 * float(h % 101) / 100.0
		return p
	var kind: Array = ARCHETYPES[h % ARCHETYPES.size()]
	var wobble := (float((h >> 8) % 1001) / 1000.0 - 0.5) * 0.12
	p.f0 = float(kind[0]) * (1.0 + wobble)
	p.formant = float(kind[1]) * (1.0 + wobble * 0.5)
	p.breath = float(kind[2])
	p.rate = float(kind[3])
	p.range_st = 3.5 + float((h >> 4) % 4)
	p.jitter = 0.25 + float((h >> 12) % 4) * 0.08
	p.bright = 0.4 + float((h >> 16) % 5) * 0.05
	p.ending = ["fall", "fall", "rise", "flat"][(h >> 20) % 4]
	return p


## FNV-1a（和語言、版本無關的穩定雜湊）。
static func hash_of(text: String) -> int:
	var h := 2166136261
	for b in text.to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0x7fffffff
	return h


static func from_dict(speaker_id: String, data: Variant, where: String) -> VoiceProfile:
	var p := VoiceProfile.new()
	p.id = speaker_id
	if not data is Dictionary:
		_report("%s 的講者「%s」不是物件，改用預設值" % [where, speaker_id])
		return fallback(speaker_id)
	p._apply(data, where, true)
	return p


func _apply(data: Dictionary, where: String, strict: bool) -> void:
	for key: Variant in data:
		var name := str(key)
		if RANGES.has(name):
			var bounds: Array = RANGES[name]
			var value: Variant = data[key]
			if not (value is float or value is int) or not is_finite(float(value)):
				if strict:
					_report("%s 的講者「%s」欄位「%s」不是數字，用預設值 %s" % [where, id, name, bounds[2]])
				continue
			var v := float(value)
			if strict and (v < float(bounds[0]) or v > float(bounds[1])):
				_report("%s 的講者「%s」欄位「%s」=%s 超出 %s～%s，已夾到範圍內" % [where, id, name, v, bounds[0], bounds[1]])
			_set_number(name, clampf(v, float(bounds[0]), float(bounds[1])))
		elif name == "ending":
			if ENDINGS.has(str(data[key])):
				ending = str(data[key])
			elif strict:
				_report("%s 的講者「%s」句尾 ending「%s」不認得（fall／rise／flat），用 fall" % [where, id, data[key]])
		elif name == "channel":
			if CHANNELS.has(str(data[key])):
				channel = str(data[key])
			elif strict:
				_report("%s 的講者「%s」channel「%s」不認得（radio），已忽略" % [where, id, data[key]])
		elif strict:
			_report("%s 的講者「%s」有不認得的欄位「%s」" % [where, id, name])


func _set_number(name: String, v: float) -> void:
	match name:
		"f0": f0 = v
		"range": range_st = v
		"jitter": jitter = v
		"formant": formant = v
		"breath": breath = v
		"bright": bright = v
		"rate": rate = v
		"syllable": syllable = v
		"machine": machine = v
		"volume_db": volume_db = v


## 合成快取用的鍵：所有影響聲音的欄位。
func synth_key() -> String:
	return "%.1f|%.3f|%.2f|%.2f|%.3f|%.2f|%.2f" % [f0, formant, breath, bright, syllable, machine, range_st]


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_table = {}
	if not FileAccess.file_exists(PATH):
		_report("找不到說話聲設定 %s，每個講者改用依名字算的預設值" % PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary or not (parsed as Dictionary).get("voices") is Dictionary:
		_report("說話聲設定 %s 讀不懂（要有 voices 物件），每個講者改用預設值" % PATH)
		return
	_table = parsed["voices"]


static func _report(message: String) -> void:
	load_errors.append(message)
	push_error("[Voice] " + message)


## 測試用：換一份資料（null＝重新讀檔）。
static func reset(table: Variant = null) -> void:
	_cache.clear()
	load_errors.clear()
	if table is Dictionary:
		_table = table
		_loaded = true
	else:
		_table = {}
		_loaded = false
