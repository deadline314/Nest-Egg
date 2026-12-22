class_name SoundLabReviewLog
extends RefCounted
## 聽音紀錄（NE-576）：每個位置聽過沒有、標成「可以」或「要再換」、一句備註。
## 存在使用者資料夾（所有工作資料夾共用一份，不進版控），所以更新專案或換工作資料夾都不會掉。
## 每筆記下當時那個聲音的指紋：之後聲音被換過，這一筆就變回「換過了，要再聽」，上次的標記與備註仍看得到。
## 讀不到或格式壞掉時記錄位置、把壞檔另存成 .broken，從空的開始，不讓實驗室打不開。

const DEFAULT_PATH := "user://sound_lab_review.json"
const VERSION := 1
const VERDICT_OK := "ok"
const VERDICT_REDO := "redo"

enum State { NEW, CHANGED, HEARD, OK, REDO }

var path: String
var _slots: Dictionary = {}


func _init(p_path := DEFAULT_PATH) -> void:
	path = p_path
	_load()


## 這個位置目前的狀態；signature 是現在這個聲音的指紋。
func state(slot_id: String, signature: String) -> State:
	var entry: Dictionary = _slots.get(slot_id, {})
	if entry.is_empty() or (str(entry.get("verdict", "")).is_empty() and not bool(entry.get("heard", false))):
		return State.NEW
	if str(entry.get("signature", "")) != signature:
		return State.CHANGED
	match str(entry.get("verdict", "")):
		VERDICT_OK:
			return State.OK
		VERDICT_REDO:
			return State.REDO
	return State.HEARD


func has_entry(slot_id: String) -> bool:
	return _slots.has(slot_id)


func verdict(slot_id: String) -> String:
	return str((_slots.get(slot_id, {}) as Dictionary).get("verdict", ""))


func note(slot_id: String) -> String:
	return str((_slots.get(slot_id, {}) as Dictionary).get("note", ""))


## 播過就算聽過；聲音換過之後第一次再聽，舊的標記清掉（備註留著當參考）。回傳有沒有改變。
func mark_heard(slot_id: String, signature: String) -> bool:
	var before := state(slot_id, signature)
	if before != State.NEW and before != State.CHANGED:
		return false
	var entry := _entry(slot_id)
	if before == State.CHANGED:
		entry["verdict"] = ""
	entry["heard"] = true
	entry["signature"] = signature
	return save()


## verdict：VERDICT_OK、VERDICT_REDO，或空字串（清掉標記）。
func set_verdict(slot_id: String, value: String, signature: String) -> bool:
	if value not in ["", VERDICT_OK, VERDICT_REDO]:
		push_error("音效實驗室：%s 的標記「%s」不是 ok、redo 或空字串" % [slot_id, value])
		return false
	var entry := _entry(slot_id)
	entry["verdict"] = value
	entry["heard"] = true
	entry["signature"] = signature
	entry["at"] = Time.get_datetime_string_from_system()
	return save()


func set_note(slot_id: String, text: String, signature: String) -> bool:
	if text == note(slot_id):
		return true
	var entry := _entry(slot_id)
	entry["note"] = text
	if not entry.has("signature"):
		entry["signature"] = signature
	return save()


func _entry(slot_id: String) -> Dictionary:
	if typeof(_slots.get(slot_id)) != TYPE_DICTIONARY:
		_slots[slot_id] = {}
	return _slots[slot_id]


## 先寫暫存檔再改名，寫到一半被中斷也不會弄丟整份紀錄。
func save() -> bool:
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_error("音效實驗室：聽音紀錄寫不進 %s（%s）" % [temp, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify({"version": VERSION, "slots": _slots}, "\t"))
	file.close()
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(path))
	if err != OK:
		push_error("音效實驗室：聽音紀錄 %s 更新失敗（%s）" % [path, error_string(err)])
	return err == OK


func _load() -> void:
	if not FileAccess.file_exists(path):
		return
	var json := JSON.new()
	var root: Variant = json.data if json.parse(FileAccess.get_file_as_string(path)) == OK else null
	if typeof(root) != TYPE_DICTIONARY or typeof((root as Dictionary).get("slots")) != TYPE_DICTIONARY:
		push_error("音效實驗室：聽音紀錄 %s 第 %d 行讀不懂，已另存成 .broken，從空的開始" % [path, json.get_error_line()])
		DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path + ".broken"))
		return
	for slot_id: Variant in root["slots"]:
		var entry: Variant = root["slots"][slot_id]
		if typeof(entry) == TYPE_DICTIONARY and str((entry as Dictionary).get("verdict", "")) in ["", VERDICT_OK, VERDICT_REDO]:
			_slots[str(slot_id)] = entry
		else:
			push_error("音效實驗室：聽音紀錄 %s 的「%s」格式不對，略過這一筆" % [path, slot_id])
